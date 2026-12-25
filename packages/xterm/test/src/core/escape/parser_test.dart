import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:test/test.dart';
import 'package:xterm/xterm.dart';

@GenerateNiceMocks([MockSpec<EscapeHandler>()])
import 'parser_test.mocks.dart';

void main() {
  group('EscapeParser', () {
    test('can parse window manipulation', () {
      final parser = EscapeParser(MockEscapeHandler());
      parser.write('\x1b[8;24;80t');
      verify(parser.handler.resize(80, 24));
    });

    test('unterminated oversized OSC does not stall later output', () {
      final parser = EscapeParser(MockEscapeHandler());
      parser.write('\x1b]0;${'a' * 9000}');
      parser.write('\x1b[8;24;80t');
      verify(parser.handler.resize(80, 24));
    });

    test('ESC inside OSC keeps the following byte', () {
      final parser = EscapeParser(MockEscapeHandler());
      parser.write('\x1b]0;ti\x1b[8;24;80t');
      verify(parser.handler.resize(80, 24));
    });
  });
}
