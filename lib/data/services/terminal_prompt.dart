/// Typed into the session once, when the first shell prompt appears. Session
/// only: it sets TERM, a green user@host prompt and colour aliases in this one
/// bash process and writes nothing to the server. Other shells just run
/// `clear`. The last history entry (this line) is deleted again.
const _ubuntuPromptBody =
    r'''[ -n "$BASH_VERSION" ] && { export TERM=xterm-256color; PS1='\[\e[01;32m\]\u@\h\[\e[00m\]:\[\e[01;34m\]\w\[\e[00m\]\$ '; alias ls='ls --color=auto'; alias grep='grep --color=auto'; eval "$(dircolors -b 2>/dev/null)"; history -d -1 2>/dev/null; }''';

const ubuntuPromptLine = '$_ubuntuPromptBody; clear';

/// The bytes to type: [ubuntuPromptLine] and Enter. With [rows] and [cols]
/// (serial consoles) an `stty` is merged into the same line before `clear`,
/// so there is one history entry and one clear.
String ubuntuPromptCommand({int? rows, int? cols}) {
  if (rows != null && cols != null && rows > 0 && cols > 0) {
    return '$_ubuntuPromptBody; stty rows $rows cols $cols 2>/dev/null; '
        'clear\r';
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

/// Watches session output for the first shell prompt and answers with the
/// line to type, once. Feed every output chunk to [onOutput].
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
  /// null. Returns non-null at most once.
  String? onOutput(String chunk, {int? rows, int? cols}) {
    if (_done || !enabled) {
      return null;
    }
    _tail += chunk;
    if (_tail.length > _tailLimit) {
      _tail = _tail.substring(_tail.length - _tailLimit);
    }
    if (!endsWithShellPrompt(_tail)) {
      return null;
    }
    _done = true;
    return serial
        ? ubuntuPromptCommand(rows: rows, cols: cols)
        : ubuntuPromptCommand();
  }
}
