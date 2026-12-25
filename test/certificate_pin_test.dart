import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pve_manager/core/security/certificate_pin.dart';
import 'package:pve_manager/data/models/proxmox_auth_mode.dart';
import 'package:pve_manager/data/models/pve_server_config.dart';

PveServerConfig _server({
  String origin = 'https://pve.example:8006',
  ProxmoxAuthMode authMode = ProxmoxAuthMode.password,
  String? certSha256,
}) {
  return PveServerConfig(
    name: 'pve',
    origin: origin,
    username: 'root',
    password: 'secret',
    realm: 'pam',
    ignoreCertificateErrors: true,
    authMode: authMode,
    certSha256: certSha256,
  );
}

class _FakeCertificate implements X509Certificate {
  _FakeCertificate(this.der);

  @override
  final Uint8List der;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('fingerprint is the colon separated upper-case SHA-256', () {
    expect(
      certificateFingerprint(Uint8List.fromList(utf8.encode('abc'))),
      'BA:78:16:BF:8F:01:CF:EA:41:41:40:DE:5D:AE:22:23:'
      'B0:03:61:A3:96:17:7A:9C:B4:10:FF:61:F2:00:15:AD',
    );
  });

  group('judgeCertificate', () {
    test('rejects everything when errors are not ignored', () {
      expect(
        judgeCertificate(ignoreErrors: false, pin: 'AA', fingerprint: 'AA'),
        CertificateVerdict.reject,
      );
    });

    test('rejects a first certificate until the user accepts it', () {
      expect(
        judgeCertificate(ignoreErrors: true, pin: null, fingerprint: 'AA'),
        CertificateVerdict.reject,
      );
    });

    test('adopts the next certificate of a pre-pinning server', () {
      expect(
        judgeCertificate(
          ignoreErrors: true,
          pin: adoptNextCertificate,
          fingerprint: 'AA',
        ),
        CertificateVerdict.adopt,
      );
    });

    test('accepts only the pinned certificate', () {
      expect(
        judgeCertificate(ignoreErrors: true, pin: 'AA', fingerprint: 'AA'),
        CertificateVerdict.accept,
      );
      expect(
        judgeCertificate(ignoreErrors: true, pin: 'AA', fingerprint: 'BB'),
        CertificateVerdict.reject,
      );
    });
  });

  group('pinAfterEdit', () {
    String? edit({
      bool wasIgnoring = true,
      bool ignoring = true,
      String newOrigin = 'https://a:8006',
    }) => pinAfterEdit(
      pin: 'AA',
      wasIgnoring: wasIgnoring,
      ignoring: ignoring,
      oldOrigin: 'https://a:8006',
      newOrigin: newOrigin,
    );

    test('keeps the pin while nothing relevant changes', () {
      expect(edit(), 'AA');
    });

    test('drops it when the switch goes off or the address changes', () {
      expect(edit(ignoring: false), isNull);
      expect(edit(newOrigin: 'https://b:8006'), isNull);
    });

    test('a switch turned on later starts without a pin', () {
      expect(edit(wasIgnoring: false), isNull);
    });
  });

  group('PveServerConfig', () {
    test('round trips the pin through the database map', () {
      final restored = PveServerConfig.fromMap(
        _server(certSha256: 'AA:BB').toDatabaseMap(),
      );
      expect(restored.certSha256, 'AA:BB');
    });

    test('a row without the column has no pin', () {
      final restored = PveServerConfig.fromMap({
        'name': 'old',
        'origin': 'https://pve.example:8006',
        'username': 'root',
        'realm': 'pam',
      });
      expect(restored.certSha256, isNull);
    });

    test('the client starts with the stored pin', () {
      final client = _server(certSha256: 'AA:BB').createClient();
      addTearDown(client.close);
      expect(client.certificatePin, 'AA:BB');
    });

    test('flags a password sent over plain http only', () {
      expect(
        _server(origin: 'http://pve.example:8006').sendsPasswordOverHttp,
        isTrue,
      );
      expect(_server().sendsPasswordOverHttp, isFalse);
      expect(
        _server(
          origin: 'http://pve.example:8006',
          authMode: ProxmoxAuthMode.apiToken,
        ).sendsPasswordOverHttp,
        isFalse,
      );
    });
  });

  group('ProxmoxClient.acceptCertificate', () {
    final cert = _FakeCertificate(Uint8List.fromList(utf8.encode('abc')));
    final fingerprint = certificateFingerprint(cert.der);

    test('offers to trust an unpinned certificate when errors are ignored', () {
      final client = _server().createClient();
      addTearDown(client.close);
      expect(client.acceptCertificate(cert), isFalse);
      expect(client.rejectedFingerprint, fingerprint);
    });

    test('never offers to trust one when errors are not ignored', () {
      final client = _server()
          .copyWith(ignoreCertificateErrors: false)
          .createClient();
      addTearDown(client.close);
      expect(client.acceptCertificate(cert), isFalse);
      expect(client.rejectedFingerprint, isNull);
    });

    test('pins the next certificate of a pre-pinning server', () {
      final client = _server(certSha256: adoptNextCertificate).createClient();
      addTearDown(client.close);
      expect(client.acceptCertificate(cert), isTrue);
      expect(client.adoptedFingerprint, fingerprint);
      expect(client.certificatePin, fingerprint);
    });

    test('adopts a pin only for the server host', () {
      final client = _server(certSha256: adoptNextCertificate).createClient();
      addTearDown(client.close);
      expect(client.acceptCertificate(cert, host: 'evil.example'), isFalse);
      expect(client.adoptedFingerprint, isNull);
      expect(client.certificatePin, adoptNextCertificate);
      expect(client.acceptCertificate(cert, host: 'PVE.example'), isTrue);
      expect(client.adoptedFingerprint, fingerprint);
    });
  });
}
