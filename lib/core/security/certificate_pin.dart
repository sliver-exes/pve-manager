import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// Pin value for a server that ignored certificate errors before pinning
/// existed: the next certificate it presents is trusted and pinned.
const adoptNextCertificate = '';

enum CertificateVerdict { accept, adopt, reject }

/// Upper-case, colon-separated SHA-256 of a DER encoded certificate.
String certificateFingerprint(Uint8List der) {
  return sha256
      .convert(der)
      .bytes
      .map((b) => b.toRadixString(16).padLeft(2, '0'))
      .join(':')
      .toUpperCase();
}

/// What to do with a certificate the system does not trust. [pin] is null
/// until the user has accepted a certificate.
CertificateVerdict judgeCertificate({
  required bool ignoreErrors,
  required String? pin,
  required String fingerprint,
}) {
  if (!ignoreErrors || pin == null) {
    return CertificateVerdict.reject;
  }
  if (pin == adoptNextCertificate) {
    return CertificateVerdict.adopt;
  }
  return pin == fingerprint
      ? CertificateVerdict.accept
      : CertificateVerdict.reject;
}

/// The pin to save when a server is edited. It survives only while the same
/// address keeps ignoring certificate errors.
String? pinAfterEdit({
  required String? pin,
  required bool wasIgnoring,
  required bool ignoring,
  required String oldOrigin,
  required String newOrigin,
}) {
  if (!ignoring || !wasIgnoring || oldOrigin != newOrigin) {
    return null;
  }
  return pin;
}
