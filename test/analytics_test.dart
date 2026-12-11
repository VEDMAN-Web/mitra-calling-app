import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mitra_partner_app/core/analytics/analytics_route_observer.dart';
import 'package:mitra_partner_app/core/analytics/analytics_service.dart';

void main() {
  test('slug makes stable snake_case names', () {
    expect(AnalyticsService.slug('Start registration →'), 'start_registration');
    expect(AnalyticsService.slug('/chat-details'), 'chat_details');
    expect(AnalyticsService.slug('ChatMessageSent'), 'chat_message_sent');
    expect(AnalyticsService.slug('→'), 'unknown');
  });

  test('sanitize drops sensitive keys and caps values', () {
    final out = AnalyticsService.sanitize({
      'phone_number': '123',
      'otp': '1111',
      'email': 'a@b.c',
      'message_text': 'hi',
      'button_name': 'verify',
      'ok': 'x' * 300,
      'flag': true,
      'none': null,
    });
    expect(out.keys.toSet(), {'button_name', 'ok', 'flag'});
    expect((out['ok']! as String).length, 100);
    expect(out['flag'], 1);
  });

  test('disabled service never throws', () {
    final a = AnalyticsService.instance;
    expect(a.isEnabled, isFalse);
    a.logEvent('x');
    a.logButtonClick('y');
    a.logScreenView('home');
    expect(a.currentScreen, 'home');
  });

  test('route observer tracks named page routes only', () {
    final observer = AnalyticsRouteObserver();
    final page = MaterialPageRoute<void>(
      settings: const RouteSettings(name: '/otp'),
      builder: (_) => const SizedBox(),
    );
    observer.didPush(page, null);
    expect(AnalyticsService.instance.currentScreen, 'otp');
    observer.didPush(
      _Popup(const RouteSettings(name: 'dlg')),
      page,
    );
    expect(AnalyticsService.instance.currentScreen, 'otp');
  });
}

class _Popup extends PopupRoute<void> {
  _Popup(RouteSettings settings) : super(settings: settings);
  @override
  Color? get barrierColor => null;
  @override
  bool get barrierDismissible => true;
  @override
  String? get barrierLabel => null;
  @override
  Duration get transitionDuration => Duration.zero;
  @override
  Widget buildPage(BuildContext c, Animation<double> a, Animation<double> s) =>
      const SizedBox();
}
