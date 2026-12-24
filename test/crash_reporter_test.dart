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
    r.setKey('is_online', true);
    r.setUserId('partner_123');
    r.setUserId(null);
    r.recordNonFatal(StateError('x'), StackTrace.current, reason: 'test');
  });

  test('recordNonFatal and handleZoneError redact sensitive text before forwarding', () {
    final recorded = <(String message, bool fatal, String? reason)>[];
    final r = CrashReporter.instance;
    r.errorObserver = (error, stack, {required bool fatal, String? reason}) {
      recorded.add((error.toString(), fatal, reason));
    };
    addTearDown(() => r.errorObserver = null);

    r.recordNonFatal(
      StateError('Failed for user a@b.com Bearer secret.jwt.tok'),
      StackTrace.current,
      reason: 'api_error',
    );
    r.handleZoneError(
      StateError('Uncaught phone +91 9876543210'),
      StackTrace.empty,
    );

    expect(recorded, hasLength(2));
    expect(recorded[0].$1, contains('[email]'));
    expect(recorded[0].$1, contains('Bearer [token]'));
    expect(recorded[0].$2, isFalse);
    expect(recorded[0].$3, 'api_error');

    expect(recorded[1].$1, contains('[number]'));
    expect(recorded[1].$2, isTrue);
    expect(recorded[1].$3, 'uncaught');
  });
}
