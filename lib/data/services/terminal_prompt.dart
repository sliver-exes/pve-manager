import 'dart:math' as math;

/// Typed into the session once, when the first shell prompt appears. Session
/// only: it sets TERM, a green user@host prompt and colour aliases in this one
/// bash process and writes nothing to the server. Other shells ignore it.
/// The last history entry (this line) is deleted again. Nothing is cleared:
/// the screen shows the login/MOTD text and the new prompt, because the app
/// hides the echo of this line (see [PromptSetupSuppressor]).
const _ubuntuPromptBody =
    r'''[ -n "$BASH_VERSION" ] && { export TERM=xterm-256color; PS1='\[\e[01;32m\]\u@\h\[\e[00m\]:\[\e[01;34m\]\w\[\e[00m\]\$ '; alias ls='ls --color=auto'; alias grep='grep --color=auto'; eval "$(dircolors -b 2>/dev/null)"; history -d -1 2>/dev/null; }''';

const ubuntuPromptLine = _ubuntuPromptBody;

/// The bytes to type: [ubuntuPromptLine] and Enter. With [rows] and [cols]
/// (serial consoles) an `stty` is merged into the same line, so there is one
/// history entry.
String ubuntuPromptCommand({int? rows, int? cols}) {
  if (rows != null && cols != null && rows > 0 && cols > 0) {
    return '$_ubuntuPromptBody; stty rows $rows cols $cols 2>/dev/null\r';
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
/// buffered. When the new prompt shows up (a prompt-shaped last line after a
/// line break) only that line is released, with its colour bytes, and the echo
/// and the blank line are dropped. [flush] (timeout) and the size cap release
/// everything unchanged, so real output is never lost.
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
    if (_buffer.length > maxBytes) {
      return flush();
    }
    final raw = _buffer.toString();
    final lastBreak = math.max(raw.lastIndexOf('\n'), raw.lastIndexOf('\r'));
    if (lastBreak < 0) {
      return null;
    }
    final line = raw.substring(lastBreak + 1);
    // The new prompt only counts after the echo's line feed. A redraw of the
    // OLD prompt (the shell repaints it on a resize, e.g. when the soft
    // keyboard opens) is also prompt-shaped and has no line feed before it;
    // taking it for the new prompt ended the suppression too early and the
    // echo that followed was drawn in full.
    final sawEchoEnd = raw.substring(0, lastBreak + 1).contains('\n');
    if (sawEchoEnd && line.isNotEmpty && endsWithShellPrompt(line)) {
      _active = false;
      _buffer.clear();
      return line;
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
