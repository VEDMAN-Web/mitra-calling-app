import 'package:flutter_test/flutter_test.dart';
import 'package:mitra_partner_app/core/crash/crash_reporter.dart';

void main() {
  test('redact removes tokens, emails, numbers and secrets', () {
    final out = CrashReporter.redact(
      'GET failed Authorization: Bearer abc.def-123 for a@b.com '
      'phone +91 98765 43210 password=hunter2 otp: 1234',
    );
    expect(out, isNot(contains('abc.def')));
    expect(out, isNot(contains('a@b.com')));
    expect(out, isNot(contains('98765')));
    expect(out, isNot(contains('hunter2')));
    expect(out, isNot(contains('1234')));
  });

  test('plain messages are untouched', () {
    expect(CrashReporter.redact('Bad state: no element'), 'Bad state: no element');
  });

  test('disabled reporter is a safe no-op', () {
    final r = CrashReporter.instance;
    expect(r.isEnabled, isFalse);
    r.log('x');
    r.setScreen('home');
    r.recordNonFatal(StateError('x'), StackTrace.current);
  });
}
