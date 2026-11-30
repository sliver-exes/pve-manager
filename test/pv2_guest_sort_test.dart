import 'package:flutter_test/flutter_test.dart';
import 'package:pve_manager/data/models/pve_resource.dart';
import 'package:pve_manager/view/dashboard/widgets/guest_panel.dart';

PveResource g(int vmid, String name, {double cpu = 0, int mem = 0, int up = 0, String tags = ''}) =>
    PveResource.fromJson({
      'type': 'qemu',
      'vmid': vmid,
      'name': name,
      'node': 'n1',
      'status': 'running',
      'cpu': cpu,
      'mem': mem,
      'uptime': up,
      'tags': tags,
    });

void main() {
  final all = [
    g(1, 'beta', cpu: 0.5, mem: 10, up: 100, tags: 'web;prod'),
    g(2, 'Alpha', cpu: 0.9, mem: 5, up: 50, tags: 'db'),
    g(3, 'gamma', cpu: 0.1, mem: 20, up: 900, tags: 'prod'),
  ];

  test('tags parse from the semicolon string and survive the cache', () {
    expect(all[0].tags, ['prod', 'web']);
    final back = PveResource.fromCacheJson(all[0].toCacheJson());
    expect(back.tags, ['prod', 'web']);
    expect(back.uptime, 100);
  });

  test('filter by tag', () {
    expect(filterGuests(all, tags: ['prod']).map((e) => e.vmid), [1, 3]);
    expect(filterGuests(all, tags: ['none']), isEmpty);
  });

  test('sort by name, cpu, memory, uptime', () {
    List<int?> ids(GuestSort s) => sortGuests(all, s).map((e) => e.vmid).toList();
    expect(ids(GuestSort.name), [2, 1, 3]);
    expect(ids(GuestSort.cpu), [2, 1, 3]);
    expect(ids(GuestSort.memory), [3, 1, 2]);
    expect(ids(GuestSort.uptime), [3, 1, 2]);
  });
}
