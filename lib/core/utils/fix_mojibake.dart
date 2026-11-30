import 'dart:convert';

/// Repairs text whose UTF-8 bytes were read as Latin-1 (for example "â" before
/// a log line where an arrow or dash was meant). Returns [text] unchanged when
/// it is not a clean Latin-1 view of valid UTF-8.
String fixMojibake(String text) {
  var high = false;
  for (final unit in text.codeUnits) {
    if (unit > 0xFF) {
      return text;
    }
    if (unit >= 0x80) {
      high = true;
    }
  }
  if (!high) {
    return text;
  }
  try {
    return utf8.decode(latin1.encode(text));
  } on FormatException {
    return text;
  }
}
