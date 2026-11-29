import 'package:flutter_test/flutter_test.dart';
import 'package:pve_manager/data/services/terminal_prompt.dart';

void main() {
  UbuntuPromptInjector make() =>
      UbuntuPromptInjector(enabled: true, serial: true);

  test('getty login, then prompt injects once', () {
    final i = make();
    expect(i.onOutput('Ubuntu 24.04\r\nubuntu login: '), isNull);
    expect(i.onOutput('ubuntu\r\nPassword: '), isNull);
    expect(i.onOutput('\r\nLast login: Mon\r\nroot@vm:~# ', rows: 24, cols: 80),
        contains('stty rows 24 cols 80'));
    expect(i.onOutput('ls\r\nroot@vm:~# '), isNull);
  });

  test('exit then login again injects again', () {
    final i = make();
    expect(i.onOutput('root@vm:~# '), isNotNull);
    expect(i.onOutput('exit\r\nlogout\r\n'), isNull);
    expect(i.onOutput('pve login: '), isNull);
    expect(i.onOutput('root\r\nPassword: \r\nroot@vm:~# '), isNotNull);
    expect(i.onOutput('root@vm:~# '), isNull);
  });

  test('ordinary prompts without a login prompt never re-fire', () {
    final i = make();
    expect(i.onOutput('root@vm:~# '), isNotNull);
    for (var n = 0; n < 3; n++) {
      expect(i.onOutput('echo hi\r\nhi\r\nroot@vm:~# '), isNull);
    }
    expect(i.onOutput('echo "x login: "\r\nx login: \r\nroot@vm:~# '), isNull);
  });
}
