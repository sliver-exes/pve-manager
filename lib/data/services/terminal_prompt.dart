/// Sent once to node and LXC shells after the termproxy "OK" reply. Session
/// only: it sets TERM, a green user@host prompt and colour aliases in this one
/// bash process and writes nothing to the server. Other shells just run
/// `clear`. The last history entry (this line) is deleted again.
const ubuntuPromptLine =
    r'''[ -n "$BASH_VERSION" ] && { export TERM=xterm-256color; PS1='\[\e[01;32m\]\u@\h\[\e[00m\]:\[\e[01;34m\]\w\[\e[00m\]\$ '; alias ls='ls --color=auto'; alias grep='grep --color=auto'; eval "$(dircolors -b 2>/dev/null)"; history -d $((HISTCMD-1)) 2>/dev/null; }; clear''';

/// The bytes to type into the session, or null when nothing should be sent.
/// Only node shells and LXC shells get it, never a QEMU serial console.
String? ubuntuPromptInput({
  required bool enabled,
  required bool isNode,
  required String? guestType,
  required String? serialPort,
}) {
  if (!enabled || serialPort != null) {
    return null;
  }
  if (isNode || guestType == 'lxc') {
    return '$ubuntuPromptLine\r';
  }
  return null;
}
