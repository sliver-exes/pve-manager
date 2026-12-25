import 'package:pve_manager/core/utils/fix_mojibake.dart';
import 'package:pve_manager/core/utils/formatters.dart';

enum LogSeverity { normal, warning, error }

final RegExp _errorWords = RegExp(
  r'\b(err|errors?|fail(ed|ure|ures)?|fatal|crit(ical)?|panic)\b',
  caseSensitive: false,
);
final RegExp _warningWords = RegExp(
  r'\bwarn(ing|ings)?\b',
  caseSensitive: false,
);

class NodeLogEntry {
  const NodeLogEntry({required this.lineNumber, required this.text});

  factory NodeLogEntry.fromJson(Map<String, dynamic> json) {
    return NodeLogEntry(
      lineNumber: asInt(json['n']),
      text: fixMojibake(json['t']?.toString() ?? ''),
    );
  }

  /// One rendered line of `/nodes/{node}/journal`. The journal has no line
  /// numbers, so [lineNumber] is the position in the page.
  factory NodeLogEntry.fromJournalLine(String line, int position) {
    return NodeLogEntry(lineNumber: position, text: fixMojibake(line));
  }

  final int lineNumber;
  final String text;

  LogSeverity get severity {
    if (_errorWords.hasMatch(text)) {
      return LogSeverity.error;
    }
    if (_warningWords.hasMatch(text)) {
      return LogSeverity.warning;
    }
    return LogSeverity.normal;
  }
}
