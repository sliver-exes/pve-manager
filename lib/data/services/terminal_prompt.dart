/// Typed into the session once, when the first shell prompt appears. Session
/// only: it sets TERM, a green user@host prompt and colour aliases in this one
/// bash process and writes nothing to the server. Other shells ignore it.
/// The last history entry (this line) is deleted again. Nothing is cleared:
/// the screen shows the login/MOTD text and the new prompt, because the app
/// hides the echo of this line (see [PromptSetupSuppressor]).
const _ubuntuPromptBody =
    r'''[ -n "$BASH_VERSION" ] && { export TERM=xterm-256color; PS1='\[\e[01;32m\]\u@\h\[\e[00m\]:\[\e[01;34m\]\w\[\e[00m\]\$ '; alias ls='ls --color=auto'; alias grep='grep --color=auto'; eval "$(dircolors -b 2>/dev/null)"; history -d -1 2>/dev/null; }''';

/// Invisible end marker: an OSC the emulator ignores. The setup line prints it
/// last, after the prompt variables are set and before the new prompt is drawn.
/// [PromptSetupSuppressor] hides everything up to and including it (the echo of
/// the setup line), so it never has to guess where the echo ends.
const promptReadyMarker = '\x1b]777;pvem-ready\x07';
const _promptReadyPrintf = r"printf '\033]777;pvem-ready\007'";

const ubuntuPromptLine = '$_ubuntuPromptBody; $_promptReadyPrintf';

/// The bytes to type: [ubuntuPromptLine] and Enter. With [rows] and [cols]
/// (serial consoles) an `stty` is merged into the same line, so there is one
/// history entry.
String ubuntuPromptCommand({int? rows, int? cols}) {
  if (rows != null && cols != null && rows > 0 && cols > 0) {
    return '$_ubuntuPromptBody; stty rows $rows cols $cols 2>/dev/null; '
        '$_promptReadyPrintf\r';
  }
  return '$ubuntuPromptLine\r';
}

final _ansiSequence = RegExp(
  r'\x1B\][^\x07\x1B]*(?:\x07|\x1B\\)' // OSC, e.g. window title
  r'|\x1B\[[0-?]*[ -/]*[@-~]' // CSI, e.g. colours, bracketed paste
  r'|\x1B[@-Z\\-_]', // two-byte escapes
);

final _shellPrompt = RegExp(
  r'^[A-Za-z0-9._-]+@[A-Za-z0-9._-]+:[^\n]*[#$] ?$|^root@[^:]+:.*# ?$',
);

String stripAnsi(String text) => text.replaceAll(_ansiSequence, '');

/// True when the last line of [text] (ANSI stripped) is a Debian/Ubuntu-style
/// shell prompt such as `root@node1:~# ` or `user@vm:~$ `. Login, password and
/// banner lines never match, because they have no `user@host:path#` shape.
bool endsWithShellPrompt(String text) {
  final plain = stripAnsi(text);
  final lastBreak = plain.lastIndexOf(RegExp(r'[\r\n]'));
  return _shellPrompt.hasMatch(plain.substring(lastBreak + 1));
}

final _gettyLogin = RegExp(r'(?:^|\s)login: ?$');

/// True when the last line of [text] (ANSI stripped) is a getty login prompt
/// such as `ubuntu login: `. Used to re-arm the injector after a logout.
bool endsWithLoginPrompt(String text) {
  final plain = stripAnsi(text);
  final lastBreak = plain.lastIndexOf(RegExp(r'[\r\n]'));
  return _gettyLogin.hasMatch(plain.substring(lastBreak + 1));
}

/// Watches session output for a shell prompt and answers with the line to
/// type, once per login: after it fired, a getty `login:` prompt (logout/exit
/// on a serial or LXC console) re-arms it for the next login's first prompt.
/// Feed every output chunk to [onOutput].
class UbuntuPromptInjector {
  UbuntuPromptInjector({required this.enabled, required this.serial});

  final bool enabled;

  /// Serial consoles also get `stty rows/cols` (an automatic "Fit size").
  final bool serial;

  static const _tailLimit = 1024;

  var _tail = '';
  var _done = false;

  bool get done => _done;

  /// Stops watching (for example after the 20 s cap).
  void cancel() => _done = true;

  /// Returns the text to send when [chunk] completes a shell prompt, otherwise
  /// null. Returns non-null at most once per login.
  String? onOutput(String chunk, {int? rows, int? cols}) {
    if (!enabled) {
      return null;
    }
    _tail += chunk;
    if (_tail.length > _tailLimit) {
      _tail = _tail.substring(_tail.length - _tailLimit);
    }
    if (_done) {
      if (endsWithLoginPrompt(_tail)) {
        // A new login follows: wait for its first shell prompt.
        _done = false;
        _tail = '';
      }
      return null;
    }
    if (!endsWithShellPrompt(_tail)) {
      return null;
    }
    _done = true;
    _tail = '';
    return serial
        ? ubuntuPromptCommand(rows: rows, cols: cols)
        : ubuntuPromptCommand();
  }
}

/// Hides the echo of the setup line. While active, all server output is
/// buffered until the [promptReadyMarker] arrives (the setup line prints it
/// itself); everything through the marker is dropped and only the output after
/// it (the new prompt) is released. The marker may be split across chunks.
/// [flush] (timeout) and the size cap release everything unchanged, so real
/// output is never lost.
class PromptSetupSuppressor {
  PromptSetupSuppressor({this.maxBytes = 65536});

  final int maxBytes;
  final StringBuffer _buffer = StringBuffer();
  bool _active = false;

  bool get active => _active;

  void begin() {
    _buffer.clear();
    _active = true;
  }

  /// Text to draw now, or null while still buffering. When not active the
  /// chunk passes straight through.
  String? feed(String chunk) {
    if (!_active) {
      return chunk;
    }
    _buffer.write(chunk);
    final raw = _buffer.toString();
    final at = raw.indexOf(promptReadyMarker);
    if (at >= 0) {
      _active = false;
      _buffer.clear();
      return raw.substring(at + promptReadyMarker.length);
    }
    if (raw.length > maxBytes) {
      return flush();
    }
    return null;
  }

  /// Stops suppressing and returns everything buffered, unchanged.
  String flush() {
    final all = _buffer.toString();
    _buffer.clear();
    _active = false;
    return all;
  }
}
