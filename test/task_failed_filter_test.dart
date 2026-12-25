import 'package:flutter_test/flutter_test.dart';
import 'package:pve_manager/data/models/node_task.dart';

NodeTask task(String status, {int endTime = 2}) => NodeTask.fromJson({
  'upid': 'UPID:pve:0001:0001:65000000:qmstart:101:root@pam:',
  'type': 'qmstart',
  'user': 'root@pam',
  'status': status,
  'starttime': 1,
  'endtime': endTime,
});

void main() {
  test('only finished tasks with an error count as failed', () {
    expect(task('OK').isFailed, isFalse);
    expect(task('WARNINGS: 2').isFailed, isFalse);
    expect(task('running', endTime: 0).isFailed, isFalse);
    expect(task('', endTime: 0).isFailed, isFalse);
    expect(task('command failed: exit code 1').isFailed, isTrue);
    expect(task('unexpected status').isFailed, isTrue);
  });
}
