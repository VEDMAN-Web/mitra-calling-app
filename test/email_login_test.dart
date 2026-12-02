import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mitra_user_app/core/network/api_exception.dart';
import 'package:mitra_user_app/core/network/api_response.dart';
import 'package:mitra_user_app/core/network/api_service.dart';
import 'package:mitra_user_app/core/network/token_manager.dart';
import 'package:mitra_user_app/core/router/app_router.dart';
import 'package:mitra_user_app/data/models/email_otp_models.dart';
import 'package:mitra_user_app/data/repositories/auth_repository.dart';
import 'package:mitra_user_app/features/email_login/bloc/email_login_bloc.dart';
import 'package:mitra_user_app/features/email_login/view/email_login_screen.dart';
import 'package:mitra_user_app/features/email_otp/bloc/email_otp_bloc.dart';
import 'package:mitra_user_app/features/email_otp/view/email_otp_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The three email OTP endpoints. [otp] is the code that works.
class _Api extends Fake implements ApiService {
  final List<(String, Object?)> posts = [];
  final String otp = '123456';
  ApiException? error;
  Completer<void>? gate;
  bool isNewUser = true;

  @override
  Future<ApiResponse<dynamic>> post(
    String path, {
    Object? data,
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
  }) async {
    posts.add((path, data));
    await gate?.future;
    final e = error;
    if (e != null) throw e;
    final body = data! as Map;
    switch (path) {
      case '/api/auth/email/otp/request':
        return ApiResponse(
          statusCode: 200,
          data: {
            'message': 'OTP generated',
            'email': body['email'],
            'expiresInMinutes': 5,
          },
        );
      case '/api/auth/email/otp/resend':
        return ApiResponse(
          statusCode: 200,
          data: {
            'message': 'OTP resent',
            'email': body['email'],
            'expiresInMinutes': 5,
          },
        );
      case '/api/auth/email/otp/verify':
        if (body['otp'] != otp) {
          throw const ApiException(
            'Invalid or expired OTP',
            type: ApiErrorType.client,
            statusCode: 400,
          );
        }
        return ApiResponse(
          statusCode: 200,
          data: {
            'token': 'jwt-email',
            'user': {
              '_id': 'u-email',
              'name': 'User probe',
              'email': body['email'],
              'isGuest': false,
              'isVipUnlock': true,
              'favorites': <String>[],
            },
            'isNewUser': isNewUser,
          },
        );
    }
    throw StateError('unexpected POST $path');
  }
}

Future<void> _settle() async {
  for (var i = 0; i < 4; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  late _Api api;
  late TokenManager tokens;
  late AuthRepository auth;

  Future<void> setUpAuth() async {
    SharedPreferences.setMockInitialValues({});
    tokens = TokenManager(await SharedPreferences.getInstance());
    api = _Api();
    auth = AuthRepository(apiService: api, tokenManager: tokens);
  }

  group('AuthRepository email OTP', () {
    setUp(setUpAuth);

    test(
      'request / resend: POST {email} to the documented endpoints',
      () async {
        final sent = await auth.requestEmailOtp('a@b.co');
        expect(api.posts.last.$1, '/api/auth/email/otp/request');
        expect(api.posts.last.$2, {'email': 'a@b.co'});
        expect(sent.expiresInMinutes, 5);
        await auth.resendEmailOtp('a@b.co');
        expect(api.posts.last.$1, '/api/auth/email/otp/resend');
        expect(api.posts.last.$2, {'email': 'a@b.co'});
        expect(tokens.hasToken, isFalse, reason: 'no login before verify');
      },
    );

    test(
      'verify: POST {email, otp}; saves the session like Quick Login',
      () async {
        final login = await auth.verifyEmailOtp('a@b.co', '123456');
        expect(api.posts.last.$1, '/api/auth/email/otp/verify');
        expect(api.posts.last.$2, {'email': 'a@b.co', 'otp': '123456'});
        expect(login.isNewUser, isTrue);
        expect(login.user.isVipUnlock, isTrue);
        expect(tokens.token, 'jwt-email');
        expect(tokens.userId, 'u-email');
        expect(tokens.isGuest, isFalse);
        // A restart (new TokenManager on the same storage) is still logged in.
        expect(
          TokenManager(await SharedPreferences.getInstance()).hasToken,
          isTrue,
        );
      },
    );

    test('wrong / expired OTP: the server message, nothing saved', () async {
      await expectLater(
        auth.verifyEmailOtp('a@b.co', '000000'),
        throwsA(
          isA<ApiException>().having(
            (e) => e.message,
            'message',
            'Invalid or expired OTP',
          ),
        ),
      );
      expect(tokens.hasToken, isFalse);
    });

    test('a verify answer without a token is an error', () {
      expect(
        () => EmailLoginResponse.fromJson({'user': {}}),
        throwsA(isA<ApiException>()),
      );
      expect(
        EmailOtpSent.fromJson({'message': 'x', 'expiresInMinutes': '7'})
            .expiresInMinutes,
        7,
      );
    });
  });

  group('EmailLoginBloc', () {
    setUp(setUpAuth);

    EmailLoginBloc bloc({bool agreed = true}) =>
        EmailLoginBloc(authRepository: auth, agreed: agreed);

    test('validation: empty and invalid addresses', () {
      expect(EmailLoginBloc.validate(''), 'Please enter your email address');
      expect(EmailLoginBloc.validate('   '), 'Please enter your email address');
      for (final bad in [
        'plain',
        'a@b',
        '@b.com',
        'a@.com',
        'a b@c.com',
        'a@b.c',
        'a@@b.com',
      ]) {
        expect(
          EmailLoginBloc.validate(bad),
          'Enter a valid email address',
          reason: bad,
        );
      }
      for (final good in [
        'a@b.co',
        ' someone@gmail.com ',
        'x.y+z@a-b.example.org',
      ]) {
        expect(EmailLoginBloc.validate(good), isNull, reason: good);
      }
    });

    test('invalid email: message shown, no API call', () async {
      final b = bloc()
        ..add(const EmailChanged('nope'))
        ..add(const SendOtpPressed());
      await _settle();
      expect(b.state.validationError, 'Enter a valid email address');
      expect(api.posts, isEmpty);
      // Typing clears the message.
      b.add(const EmailChanged('nope@x.com'));
      await _settle();
      expect(b.state.validationError, isNull);
      await b.close();
    });

    test('empty email: required message', () async {
      final b = bloc()..add(const SendOtpPressed());
      await _settle();
      expect(b.state.validationError, 'Please enter your email address');
      expect(api.posts, isEmpty);
      await b.close();
    });

    test('valid email: loading, one request, then sent', () async {
      api.gate = Completer<void>();
      final b = bloc();
      final states = <EmailLoginStatus>[];
      final sub = b.stream.listen((s) => states.add(s.status));
      b
        ..add(const EmailChanged(' me@mail.com '))
        ..add(const SendOtpPressed())
        ..add(const SendOtpPressed()); // double tap
      await _settle();
      expect(b.state.isSending, isTrue);
      api.gate!.complete();
      await _settle();
      expect(states, [
        EmailLoginStatus.initial, // the typed address
        EmailLoginStatus.sending,
        EmailLoginStatus.sent,
      ]);
      expect(api.posts, hasLength(1));
      expect(api.posts.single.$2, {'email': 'me@mail.com'}, reason: 'trimmed');
      expect(b.state.expiresInMinutes, 5);
      await sub.cancel();
      await b.close();
    });

    test('terms not agreed: the dialog first, then the request', () async {
      final b = bloc(agreed: false)
        ..add(const EmailChanged('me@mail.com'))
        ..add(const SendOtpPressed());
      await _settle();
      expect(b.state.status, EmailLoginStatus.needsAgreement);
      expect(api.posts, isEmpty);
      b.add(const EmailTermsDeclined());
      await _settle();
      expect(b.state.status, EmailLoginStatus.initial);
      expect(api.posts, isEmpty);
      b
        ..add(const SendOtpPressed())
        ..add(const EmailTermsAccepted());
      await _settle();
      expect(b.state.status, EmailLoginStatus.sent);
      expect(api.posts, hasLength(1));
      await b.close();
    });

    test('API 400 and network errors: message shown, stays here', () async {
      final b = bloc()..add(const EmailChanged('me@mail.com'));
      api.error = const ApiException(
        'A valid email is required',
        type: ApiErrorType.client,
        statusCode: 400,
      );
      b.add(const SendOtpPressed());
      await _settle();
      expect(b.state.status, EmailLoginStatus.failure);
      expect(b.state.errorMessage, 'A valid email is required');
      api.error = const ApiException(
        'No internet connection.',
        type: ApiErrorType.noConnection,
      );
      b.add(const SendOtpPressed());
      await _settle();
      expect(b.state.errorMessage, 'No internet connection.');
      // And it works once the network is back.
      api.error = null;
      b.add(const SendOtpPressed());
      await _settle();
      expect(b.state.status, EmailLoginStatus.sent);
      await b.close();
    });
  });

  group('EmailOtpBloc', () {
    setUp(setUpAuth);

    EmailOtpBloc bloc() =>
        EmailOtpBloc(authRepository: auth, email: 'me@mail.com');

    test('Verify needs all 6 digits; digits only', () async {
      final b = bloc()..add(const OtpChanged('12345'));
      await _settle();
      expect(b.state.canVerify, isFalse);
      b.add(const VerifyPressed());
      await _settle();
      expect(b.state.errorMessage, 'Enter all 6 digits');
      expect(api.posts, isEmpty);
      b.add(const OtpChanged('12a-4 5x6'));
      await _settle();
      expect(b.state.code, '12456');
      b.add(const OtpChanged('1234567890'));
      await _settle();
      expect(b.state.code, '123456');
      expect(b.state.canVerify, isTrue);
      await b.close();
    });

    test('correct OTP: verifying, then success and a saved session', () async {
      api.gate = Completer<void>();
      final b = bloc()..add(const OtpChanged('123456'));
      b
        ..add(const VerifyPressed())
        ..add(const VerifyPressed()); // double tap
      await _settle();
      expect(b.state.isVerifying, isTrue);
      api.gate!.complete();
      await _settle();
      expect(b.state.status, EmailOtpStatus.success);
      expect(api.posts.where((p) => p.$1.endsWith('/verify')), hasLength(1));
      expect(tokens.token, 'jwt-email');
      await b.close();
    });

    test(
      'incorrect / expired OTP: message shown, can edit and retry',
      () async {
        final b = bloc()..add(const OtpChanged('000000'));
        b.add(const VerifyPressed());
        await _settle();
        expect(b.state.status, EmailOtpStatus.failure);
        expect(b.state.errorMessage, 'Invalid or expired OTP');
        expect(tokens.hasToken, isFalse);
        // Editing clears the message; the right code then works.
        b.add(const OtpChanged('12345'));
        await _settle();
        expect(b.state.errorMessage, isNull);
        b.add(const OtpChanged('123456'));
        b.add(const VerifyPressed());
        await _settle();
        expect(b.state.status, EmailOtpStatus.success);
        await b.close();
      },
    );

    test('network error on verify is shown', () async {
      api.error = const ApiException(
        'No internet connection.',
        type: ApiErrorType.noConnection,
      );
      final b = bloc()..add(const OtpChanged('123456'));
      b.add(const VerifyPressed());
      await _settle();
      expect(b.state.errorMessage, 'No internet connection.');
      expect(b.state.status, EmailOtpStatus.failure);
      await b.close();
    });

    test('resend: new code requested, boxes reset, notice raised', () async {
      final b = bloc()..add(const OtpChanged('123'));
      b.add(const ResendPressed());
      await _settle();
      expect(api.posts.last.$1, '/api/auth/email/otp/resend');
      expect(api.posts.last.$2, {'email': 'me@mail.com'});
      expect(b.state.code, isEmpty);
      expect(b.state.resetNotice, 1);
      expect(b.state.resendNotice, 1);
      expect(b.state.resendError, isNull);
      await b.close();
    });

    test('resend failure: message, typed digits stay', () async {
      final b = bloc()..add(const OtpChanged('123'));
      await _settle();
      api.error = const ApiException(
        'A valid email is required',
        type: ApiErrorType.client,
        statusCode: 400,
      );
      b.add(const ResendPressed());
      await _settle();
      expect(b.state.resendError, 'A valid email is required');
      expect(b.state.resendNotice, 1);
      expect(b.state.code, '123');
      await b.close();
    });

    test('no resend while a verify runs, and the other way round', () async {
      api.gate = Completer<void>();
      final b = bloc()..add(const OtpChanged('123456'));
      b.add(const VerifyPressed());
      await _settle();
      b.add(const ResendPressed());
      await _settle();
      expect(api.posts.where((p) => p.$1.endsWith('/resend')), isEmpty);
      api.gate!.complete();
      await _settle();
      await b.close();
    });
  });

  group('Screens', () {
    late Widget app;

    Future<void> openApp(WidgetTester tester, {required Widget home}) async {
      tester.view.devicePixelRatio = 3;
      tester.view.physicalSize = const Size(1230, 2520);
      addTearDown(tester.view.reset);
      await tester.runAsync(setUpAuth);
      app = RepositoryProvider<AuthRepository>.value(
        value: auth,
        child: MaterialApp(
          home: home,
          onGenerateRoute: (settings) {
            if (settings.name == AppRoutes.home) {
              return MaterialPageRoute<void>(
                settings: settings,
                builder: (_) => const Scaffold(body: Text('HOME SCREEN')),
              );
            }
            return AppRouter.onGenerateRoute(settings);
          },
        ),
      );
      await tester.pumpWidget(app);
      await tester.pump();
    }

    Future<void> enterEmail(WidgetTester tester, String text) async {
      await tester.enterText(find.byKey(const ValueKey('email-field')), text);
      await tester.pump();
    }

    Future<void> tapSend(WidgetTester tester) async {
      await tester.tap(find.byKey(const ValueKey('send-otp')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
    }

    Future<void> typeCode(WidgetTester tester, String code) async {
      for (var i = 0; i < code.length; i++) {
        await tester.enterText(find.byKey(ValueKey('otp-box-$i')), code[i]);
        await tester.pump();
      }
    }

    testWidgets('invalid / empty email: validation message, no API call', (
      tester,
    ) async {
      await openApp(tester, home: const EmailLoginScreen(agreed: true));
      await tapSend(tester);
      expect(find.text('Please enter your email address'), findsOneWidget);
      await enterEmail(tester, 'not-an-email');
      await tapSend(tester);
      expect(find.text('Enter a valid email address'), findsOneWidget);
      expect(api.posts, isEmpty);
      expect(find.byKey(const ValueKey('verify-otp')), findsNothing);
    });

    testWidgets('valid email: OTP screen opens only after the API succeeds', (
      tester,
    ) async {
      await openApp(tester, home: const EmailLoginScreen(agreed: true));
      api.gate = Completer<void>();
      await enterEmail(tester, 'me@mail.com');
      await tapSend(tester);
      // Request running: still on the email screen.
      expect(api.posts, hasLength(1));
      expect(find.byKey(const ValueKey('verify-otp')), findsNothing);
      api.gate!.complete();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byKey(const ValueKey('verify-otp')), findsOneWidget);
      expect(
        find.text('Enter the 6-digit code sent to me@mail.com'),
        findsOneWidget,
      );
    });

    testWidgets('API error on Send OTP: message shown, stays on the screen', (
      tester,
    ) async {
      await openApp(tester, home: const EmailLoginScreen(agreed: true));
      api.error = const ApiException(
        'A valid email is required',
        type: ApiErrorType.client,
        statusCode: 400,
      );
      await enterEmail(tester, 'me@mail.com');
      await tapSend(tester);
      expect(find.text('A valid email is required'), findsOneWidget);
      expect(find.byKey(const ValueKey('verify-otp')), findsNothing);
    });

    testWidgets('terms not agreed on Login: the agreement dialog comes first', (
      tester,
    ) async {
      await openApp(tester, home: const EmailLoginScreen());
      await enterEmail(tester, 'me@mail.com');
      await tapSend(tester);
      expect(find.text('Agree and continue'), findsOneWidget);
      expect(api.posts, isEmpty);
      await tester.tap(find.text('Agree and continue'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(api.posts, hasLength(1));
    });

    testWidgets('OTP boxes: focus moves on, backspace goes back, digits only', (
      tester,
    ) async {
      await openApp(
        tester,
        home: const EmailOtpScreen(
          args: EmailOtpArgs(email: 'me@mail.com', expiresInMinutes: 5),
        ),
      );
      FocusNode node(int i) => tester
          .widget<TextField>(find.byKey(ValueKey('otp-box-$i')))
          .focusNode!;
      expect(node(0).hasFocus, isTrue);
      await tester.enterText(find.byKey(const ValueKey('otp-box-0')), '1');
      await tester.pump();
      expect(node(1).hasFocus, isTrue, reason: 'moved to the next box');
      // Letters are refused.
      await tester.enterText(find.byKey(const ValueKey('otp-box-1')), 'a');
      await tester.pump();
      expect(
        tester
            .widget<TextField>(find.byKey(const ValueKey('otp-box-1')))
            .controller!
            .text,
        isEmpty,
      );
      await tester.enterText(find.byKey(const ValueKey('otp-box-1')), '2');
      await tester.pump();
      expect(node(2).hasFocus, isTrue);
      // Backspace in the (empty) box 2 goes back and clears box 1.
      await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
      await tester.pump();
      expect(node(1).hasFocus, isTrue);
      expect(
        tester
            .widget<TextField>(find.byKey(const ValueKey('otp-box-1')))
            .controller!
            .text,
        isEmpty,
      );
      // Editing a previous digit by tapping its box.
      await tester.enterText(find.byKey(const ValueKey('otp-box-0')), '9');
      await tester.pump();
      expect(
        tester
            .widget<TextField>(find.byKey(const ValueKey('otp-box-0')))
            .controller!
            .text,
        '9',
      );
    });

    testWidgets('a pasted 6-digit code fills every box', (tester) async {
      await openApp(
        tester,
        home: const EmailOtpScreen(
          args: EmailOtpArgs(email: 'me@mail.com', expiresInMinutes: 5),
        ),
      );
      await tester.enterText(find.byKey(const ValueKey('otp-box-0')), '123456');
      await tester.pump();
      for (var i = 0; i < 6; i++) {
        expect(
          tester
              .widget<TextField>(find.byKey(ValueKey('otp-box-$i')))
              .controller!
              .text,
          '123456'[i],
        );
      }
    });

    testWidgets('Verify is not pressable before 6 digits', (tester) async {
      await openApp(
        tester,
        home: const EmailOtpScreen(
          args: EmailOtpArgs(email: 'me@mail.com', expiresInMinutes: 5),
        ),
      );
      await typeCode(tester, '12345');
      await tester.tap(find.byKey(const ValueKey('verify-otp')));
      await tester.pump();
      expect(api.posts, isEmpty);
      await typeCode(tester, '123456');
      await tester.tap(find.byKey(const ValueKey('verify-otp')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(api.posts.single.$1, '/api/auth/email/otp/verify');
    });

    testWidgets('correct OTP: session saved, Home opens, login screens gone', (
      tester,
    ) async {
      await openApp(
        tester,
        home: const EmailOtpScreen(
          args: EmailOtpArgs(email: 'me@mail.com', expiresInMinutes: 5),
        ),
      );
      await typeCode(tester, '123456');
      await tester.tap(find.byKey(const ValueKey('verify-otp')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('HOME SCREEN'), findsOneWidget);
      expect(tokens.token, 'jwt-email');
      final nav = tester.state<NavigatorState>(find.byType(Navigator));
      expect(nav.canPop(), isFalse, reason: 'back cannot return to login');
    });

    testWidgets('incorrect or expired OTP: the API message under the boxes', (
      tester,
    ) async {
      await openApp(
        tester,
        home: const EmailOtpScreen(
          args: EmailOtpArgs(email: 'me@mail.com', expiresInMinutes: 5),
        ),
      );
      await typeCode(tester, '000000');
      await tester.tap(find.byKey(const ValueKey('verify-otp')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.byKey(const ValueKey('otp-error')), findsOneWidget);
      expect(find.text('Invalid or expired OTP'), findsOneWidget);
      expect(find.text('HOME SCREEN'), findsNothing);
      expect(tokens.hasToken, isFalse);
    });

    testWidgets('Resend OTP: calls the resend API, empties the boxes', (
      tester,
    ) async {
      await openApp(
        tester,
        home: const EmailOtpScreen(
          args: EmailOtpArgs(email: 'me@mail.com', expiresInMinutes: 5),
        ),
      );
      await typeCode(tester, '123');
      await tester.tap(find.byKey(const ValueKey('resend-otp')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(api.posts.last.$1, '/api/auth/email/otp/resend');
      expect(find.text('A new code was sent'), findsOneWidget);
      for (var i = 0; i < 6; i++) {
        expect(
          tester
              .widget<TextField>(find.byKey(ValueKey('otp-box-$i')))
              .controller!
              .text,
          isEmpty,
        );
      }
    });

    testWidgets('network error on Verify: message, can retry', (tester) async {
      await openApp(
        tester,
        home: const EmailOtpScreen(
          args: EmailOtpArgs(email: 'me@mail.com', expiresInMinutes: 5),
        ),
      );
      api.error = const ApiException(
        'No internet connection.',
        type: ApiErrorType.noConnection,
      );
      await typeCode(tester, '123456');
      await tester.tap(find.byKey(const ValueKey('verify-otp')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('No internet connection.'), findsOneWidget);
      api.error = null;
      await tester.tap(find.byKey(const ValueKey('verify-otp')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('HOME SCREEN'), findsOneWidget);
    });
  });
}
