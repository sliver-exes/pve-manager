import 'package:flutter_test/flutter_test.dart';
import 'package:pve_manager/data/models/node_log_entry.dart';

LogSeverity severityOf(String text) =>
    NodeLogEntry(lineNumber: 1, text: text).severity;

void main() {
  test('error keywords are flagged as errors', () {
    expect(
      severityOf('Dec 25 10:00:00 pve sshd[1]: Failed password for root'),
      LogSeverity.error,
    );
    expect(
      severityOf('pvedaemon[2]: authentication failure; rhost=10.0.0.1'),
      LogSeverity.error,
    );
    expect(
      severityOf('kernel: EXT4-fs ERROR (device sda1)'),
      LogSeverity.error,
    );
  });

  test('warnings are flagged as warnings', () {
    expect(
      severityOf('pve-firewall[3]: WARNING: rule skipped'),
      LogSeverity.warning,
    );
  });

  test('an error word wins over a warning word', () {
    expect(severityOf('warning: job failed'), LogSeverity.error);
  });

  test('plain lines and partial words stay normal', () {
    expect(
      severityOf('pvestatd[4]: status update time (0.2 seconds)'),
      LogSeverity.normal,
    );
    expect(
      severityOf('systemd[1]: Started terror-monitor.service'),
      LogSeverity.normal,
    );
    expect(severityOf(''), LogSeverity.normal);
  });
}
