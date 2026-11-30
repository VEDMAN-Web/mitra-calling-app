import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mitra_user_app/app.dart';
import 'package:mitra_user_app/core/config/startup_popups.dart';
import 'package:mitra_user_app/core/network/api_response.dart';
import 'package:mitra_user_app/core/network/api_service.dart';
import 'package:mitra_user_app/core/network/dio_client.dart';
import 'package:mitra_user_app/core/network/token_manager.dart';
import 'package:mitra_user_app/data/repositories/auth_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

String _jwt(DateTime exp) {
  String enc(Map<String, Object?> m) =>
      base64Url.encode(utf8.encode(jsonEncode(m))).replaceAll('=', '');
  return '${enc({'alg': 'HS256'})}.'
      '${enc({'sub': 'u1', 'exp': exp.millisecondsSinceEpoch ~/ 1000})}.sig';
}

class _QuietApi extends Fake implements ApiService {
  int posts = 0;

  @override
  Future<ApiResponse<dynamic>> post(
    String path, {
    Object? data,
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
  }) async {
    posts++;
    return const ApiResponse(statusCode: 201, data: {});
  }

  @override
  Future<ApiResponse<dynamic>> get(
    String path, {
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
  }) async => ApiResponse(
    statusCode: 200,
    data: path == '/api/discover'
        ? {'page': 1, 'limit': 10, 'profiles': []}
        : {'packages': [], 'coinBalance': 0},
  );
}

class _Stub401 implements HttpClientAdapter {
  RequestOptions? last;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    last = options;
    return ResponseBody.fromString(
      '{"message":"Invalid or expired token"}',
      401,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

Future<SharedPreferences> _prefs(Map<String, Object> v) async {
  // These tests are about the session; the permission sheet (which now
  // requests by itself) is already done.
  SharedPreferences.setMockInitialValues({
    'permission_flow_completed': true,
    ...v,
  });
  return SharedPreferences.getInstance();
}

Future<void> _launch(WidgetTester tester, SharedPreferences prefs) async {
  tester.view.devicePixelRatio = 3;
  tester.view.physicalSize = const Size(1230, 2520);
  addTearDown(tester.view.reset);
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
  await tester.pumpWidget(
    MitraApp(
      prefs: prefs,
      apiService: _QuietApi(),
      startupPopups: const StartupPopups(
        showPurchaseDialog: false,
        incomingCalls: false,
        profileVideo: false,
      ),
    ),
  );
  await tester.pump(const Duration(seconds: 3));
  await tester.pumpAndSettle();
}

void main() {
  final future = DateTime.now().add(const Duration(days: 20));
  final past = DateTime.now().subtract(const Duration(days: 1));

  testWidgets('a saved valid token opens Home, not Login', (tester) async {
    final prefs = await _prefs({
      'auth_token': _jwt(future),
      'auth_user_id': 'u1',
      'auth_is_guest': true,
    });
    await _launch(tester, prefs);
    expect(find.text('Quick Login'), findsNothing);
    expect(find.text('Discover'), findsWidgets);
    expect(find.text('Me'), findsOneWidget);
  });

  testWidgets('an expired token is cleared and Login is shown', (tester) async {
    final prefs = await _prefs({
      'auth_token': _jwt(past),
      'auth_user_id': 'u1',
      'auth_is_guest': true,
    });
    await _launch(tester, prefs);
    expect(find.text('Quick Login'), findsOneWidget);
    expect(prefs.getString('auth_token'), isNull);
    expect(prefs.getString('auth_user_id'), isNull);
    expect(prefs.getBool('auth_is_guest'), isNull);
  });

  testWidgets('a rejected token (401) sends the user back to Login', (
    tester,
  ) async {
    final prefs = await _prefs({'auth_token': _jwt(future)});
    await _launch(tester, prefs);
    expect(find.text('Me'), findsOneWidget);

    await TokenManager(prefs).clearToken(); // what the 401 interceptor does
    handleSessionExpired();
    await tester.pumpAndSettle();
    expect(find.text('Quick Login'), findsOneWidget);
    expect(find.text('Me'), findsNothing);

    handleSessionExpired(); // already on Login: nothing happens
    await tester.pumpAndSettle();
    expect(find.text('Quick Login'), findsOneWidget);
  });

  testWidgets('no saved login shows Login', (tester) async {
    await _launch(tester, await _prefs({}));
    expect(find.text('Quick Login'), findsOneWidget);
  });

  testWidgets('a token that is not a JWT is trusted until the server says no', (
    tester,
  ) async {
    await _launch(tester, await _prefs({'auth_token': 'opaque-token'}));
    expect(find.text('Quick Login'), findsNothing);
    expect(find.text('Me'), findsOneWidget);
  });

  test(
    'login saves token, user id and guest flag; logout clears them',
    () async {
      final prefs = await _prefs({});
      final tokens = TokenManager(prefs);
      await tokens.saveSession(token: 't', userId: 'u9', isGuest: true);
      expect(tokens.token, 't');
      expect(tokens.userId, 'u9');
      expect(tokens.isGuest, true);

      // A new TokenManager over the same storage = app restarted.
      expect(TokenManager(prefs).hasValidToken, true);

      final repo = AuthRepository(
        apiService: _QuietApi(),
        tokenManager: tokens,
      );
      await repo.logout();
      expect(tokens.hasToken, false);
      expect(tokens.userId, isNull);
      expect(tokens.isGuest, false);
    },
  );

  test(
    'Dio attaches the saved token and a 401 clears it and signals',
    () async {
      final prefs = await _prefs({});
      final tokens = TokenManager(prefs);
      await tokens.saveSession(token: 'abc', userId: 'u1', isGuest: true);
      var expired = 0;
      final client = DioClient(
        tokenManager: tokens,
        onUnauthorized: () => expired++,
      );
      final stub = _Stub401();
      client.dio.httpClientAdapter = stub;

      await expectLater(
        client.dio.get<dynamic>('/api/users/me'),
        throwsA(anything),
      );
      expect(stub.last!.headers['Authorization'], 'Bearer abc');
      expect(expired, 1);
      expect(tokens.hasToken, false);
      expect(tokens.userId, isNull);
    },
  );
}
