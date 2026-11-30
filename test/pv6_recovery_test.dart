import 'package:flutter_test/flutter_test.dart';
import 'package:pve_manager/view/home/home_screen.dart';

void main() {
  test('recovery mode adds the prefix once', () {
    expect(twoFactorResponse(' 123456 ', recovery: false), '123456');
    expect(twoFactorResponse('abcd-efgh', recovery: true), 'recovery:abcd-efgh');
    expect(
      twoFactorResponse('recovery:abcd-efgh', recovery: true),
      'recovery:abcd-efgh',
    );
  });
}
