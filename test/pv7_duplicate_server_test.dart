import 'package:flutter_test/flutter_test.dart';
import 'package:pve_manager/data/models/pve_server_config.dart';

PveServerConfig s(String origin, String user, {int? id, String realm = 'pam'}) =>
    PveServerConfig(
      id: id,
      name: 'n',
      origin: origin,
      username: user,
      password: '',
      realm: realm,
      ignoreCertificateErrors: false,
    );

void main() {
  final saved = [s('https://pve.lan:8006', 'root', id: 1)];

  test('same origin and user is a duplicate, case and slash insensitive', () {
    expect(findDuplicateServer(saved, s('https://PVE.lan:8006/', 'Root'))?.id, 1);
  });

  test('different user, realm or port is not', () {
    expect(findDuplicateServer(saved, s('https://pve.lan:8006', 'bob')), isNull);
    expect(findDuplicateServer(saved, s('https://pve.lan:8006', 'root', realm: 'pve')), isNull);
    expect(findDuplicateServer(saved, s('https://pve.lan:8007', 'root')), isNull);
  });

  test('editing a server does not collide with itself', () {
    expect(findDuplicateServer(saved, s('https://pve.lan:8006', 'root', id: 1)), isNull);
  });
}
