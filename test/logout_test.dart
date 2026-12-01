import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mitra_user_app/core/network/api_exception.dart';
import 'package:mitra_user_app/core/network/api_response.dart';
import 'package:mitra_user_app/core/network/api_service.dart';
import 'package:mitra_user_app/core/network/token_manager.dart';
import 'package:mitra_user_app/core/router/app_router.dart';
import 'package:mitra_user_app/data/repositories/auth_repository.dart';
import 'package:mitra_user_app/data/repositories/wallet_repository.dart';
import 'package:mitra_user_app/features/logout/bloc/logout_bloc.dart';
import 'package:mitra_user_app/features/logout/view/logout_dialog.dart';
import 'package:mitra_user_app/features/wallet/bloc/wallet_bloc.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Records POSTs; answers with [error] when set, or waits for [gate].
class _Api extends Fake implements ApiService {
  final List<String> posts = [];
  ApiException? error;
  Completer<void>? gate;

  @override
  Future<ApiResponse<dynamic>> post(
    String path, {
    Object? data,
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
  }) async {
    posts.add(path);
    await gate?.future;
    final e = error;
    if (e != null) throw e;
    return const ApiResponse(statusCode: 200, data: {});
  }
}

void main() {
  late _Api api;
  late TokenManager tokens;
  late AuthRepository auth;

  Future<void> setUpSession() async {
    SharedPreferences.setMockInitialValues({});
    tokens = TokenManager(await SharedPreferences.getInstance());
    await tokens.saveSession(token: 'tok', userId: 'u1', isGuest: true);
    api = _Api();
    auth = AuthRepository(apiService: api, tokenManager: tokens);
  }

  group('AuthRepository.logout', () {
    setUp(setUpSession);

    test(
      'calls POST /api/auth/logout, then clears the saved session',
      () async {
        await auth.logout();
        expect(api.posts, ['/api/auth/logout']);
        expect(tokens.hasToken, isFalse);
        expect(tokens.userId, isNull);
        expect(tokens.isGuest, isFalse);
        // A restart (new TokenManager over the same storage) stays logged out.
        expect(
          TokenManager(await SharedPreferences.getInstance()).hasToken,
          isFalse,
        );
      },
    );

    test('401 (login already ended on the server): logged out too', () async {
      api.error = const ApiException(
        'Unauthorized',
        type: ApiErrorType.unauthorized,
        statusCode: 401,
      );
      await auth.logout();
      expect(tokens.hasToken, isFalse);
    });

    test('any other error keeps the login and throws', () async {
      api.error = const ApiException(
        'Server error',
        type: ApiErrorType.server,
        statusCode: 500,
      );
      await expectLater(auth.logout(), throwsA(isA<ApiException>()));
      expect(tokens.token, 'tok');
    });
  });

  group('LogoutBloc', () {
    setUp(setUpSession);

    test('loading, then success; extra taps send no second request', () async {
      api.gate = Completer<void>();
      final bloc = LogoutBloc(authRepository: auth);
      final states = <LogoutStatus>[];
      final sub = bloc.stream.listen((s) => states.add(s.status));
      bloc
        ..add(const LogoutRequested())
        ..add(const LogoutRequested());
      await Future<void>.delayed(Duration.zero);
      expect(bloc.state.isLoading, isTrue);
      api.gate!.complete();
      await Future<void>.delayed(Duration.zero);
      expect(states, [LogoutStatus.loading, LogoutStatus.success]);
      expect(api.posts, hasLength(1));
      await sub.cancel();
      await bloc.close();
    });

    test('failure: message shown, can try again', () async {
      api.error = const ApiException(
        'No internet connection.',
        type: ApiErrorType.noConnection,
      );
      final bloc = LogoutBloc(authRepository: auth)
        ..add(const LogoutRequested());
      await Future<void>.delayed(Duration.zero);
      expect(bloc.state.status, LogoutStatus.failure);
      expect(bloc.state.errorMessage, 'No internet connection.');
      api.error = null;
      bloc.add(const LogoutRequested());
      await Future<void>.delayed(Duration.zero);
      expect(bloc.state.status, LogoutStatus.success);
      await bloc.close();
    });
  });

  group('Logout dialog', () {
    Future<void> open(WidgetTester tester) async {
      await tester.runAsync(setUpSession);
      await tester.pumpWidget(
        MultiRepositoryProvider(
          providers: [RepositoryProvider<AuthRepository>.value(value: auth)],
          child: BlocProvider(
            create: (_) =>
                WalletBloc(repository: WalletRepository(apiService: api)),
            child: MaterialApp(
              initialRoute: '/profile',
              onGenerateRoute: (settings) => MaterialPageRoute<void>(
                settings: settings,
                builder: (context) => settings.name == AppRoutes.login
                    ? const Scaffold(body: Text('LOGIN SCREEN'))
                    : Scaffold(
                        body: TextButton(
                          onPressed: () => showLogoutDialog(context),
                          child: const Text('Logout menu'),
                        ),
                      ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Logout menu'));
      await tester.pumpAndSettle();
    }

    testWidgets('shows the message with Cancel and Logout', (tester) async {
      await open(tester);
      expect(find.byKey(const ValueKey('logout-dialog')), findsOneWidget);
      expect(find.text('Logout?'), findsOneWidget);
      expect(find.text('Cancel'), findsOneWidget);
      expect(find.text('Logout'), findsOneWidget);
    });

    testWidgets('Cancel closes it; still logged in, no API call', (
      tester,
    ) async {
      await open(tester);
      await tester.tap(find.byKey(const ValueKey('logout-cancel')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('logout-dialog')), findsNothing);
      expect(api.posts, isEmpty);
      expect(tokens.token, 'tok');
    });

    testWidgets('Logout: API, session cleared, Login with nothing behind', (
      tester,
    ) async {
      await open(tester);
      await tester.tap(find.byKey(const ValueKey('logout-confirm')));
      await tester.pumpAndSettle();
      expect(api.posts, ['/api/auth/logout']);
      expect(tokens.hasToken, isFalse);
      expect(find.text('LOGIN SCREEN'), findsOneWidget);
      expect(find.byKey(const ValueKey('logout-dialog')), findsNothing);
      // The stack was cleared: back has nowhere to go.
      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      expect(navigator.canPop(), isFalse);
    });

    testWidgets('failure: stays open with the error, still logged in', (
      tester,
    ) async {
      await open(tester);
      api.error = const ApiException(
        'Server error',
        type: ApiErrorType.server,
        statusCode: 500,
      );
      await tester.tap(find.byKey(const ValueKey('logout-confirm')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('logout-dialog')), findsOneWidget);
      expect(find.byKey(const ValueKey('logout-error')), findsOneWidget);
      expect(tokens.token, 'tok');
      expect(find.text('LOGIN SCREEN'), findsNothing);
    });
  });
}
