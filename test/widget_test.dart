import 'dart:async';

import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mitra_user_app/core/widgets/diamond_price_text.dart';
import 'package:mitra_user_app/app.dart';
import 'package:mitra_user_app/core/constants/app_dimensions.dart';
import 'package:mitra_user_app/core/call/real_call_engine.dart';
import 'package:mitra_user_app/features/discover/view/discover_profile_card.dart';
import 'package:mitra_user_app/core/config/startup_popups.dart';
import 'package:mitra_user_app/core/media/image_picker_service.dart';
import 'package:mitra_user_app/core/network/api_exception.dart';
import 'package:mitra_user_app/core/network/api_response.dart';
import 'package:mitra_user_app/core/network/api_service.dart';
import 'package:mitra_user_app/core/network/token_manager.dart';
import 'package:mitra_user_app/core/permissions/permission_service.dart';
import 'package:mitra_user_app/core/widgets/primary_button.dart';
import 'package:mitra_user_app/core/widgets/mitra_logo.dart';
import 'package:mitra_user_app/core/widgets/status_indicator.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_checkout.dart';
import 'support/fake_video_platform.dart';

Map<String, dynamic> _profileJson(int i) => {
  'id': '6b05172000000000000000${i.toString().padLeft(2, '0')}',
  'name': 'User $i',
  'age': 20 + i,
  'bio': 'Bio of user $i',
  'avatarUrl': '/uploads/partners/user-$i.jpg',
  'selfieImageUrl': 'https://example.test/uploads/partners/user-$i.jpg',
  'languages': ['English', 'Hindi'],
  'isOnline': i.isEven,
  'isFavorited': false,
};

class _FakeApiService extends Fake implements ApiService {
  _FakeApiService({
    this.error,
    this.totalProfiles = 22,
    this.discoverErrors = 0,
    this.repeatEvery,
    this.favoriteError,
    this.favoriteResponseOverride,
  });

  /// Error for favorite calls (null = succeed).
  ApiException? favoriteError;

  /// Forces the `isFavorited` value the fake server answers with.
  final bool? favoriteResponseOverride;

  final Set<String> serverFavorites = {};
  final List<String> favoritePaths = [];

  /// Error for the login call.
  final ApiException? error;

  /// How many profiles the fake backend holds (paged by `limit`).
  final int totalProfiles;

  /// The first N discover calls fail with a network error.
  int discoverErrors;

  /// When set, Discover profile i is profile (i % repeatEvery): the same
  /// people come back, like the real (random) backend.
  final int? repeatEvery;

  int calls = 0;

  /// Body of GET /api/coins/packages; `packageError` makes it fail.
  List<Map<String, dynamic>> packages = [
    {'id': 'starter', 'coins': 100, 'label': 'Starter', 'priceInr': 49},
    {
      'id': 'extra_value',
      'coins': 600,
      'label': 'Extra value',
      'priceInr': 199,
      'bestValue': true,
    },
    {
      'id': 'super_pack',
      'coins': 1500,
      'label': 'Super pack',
      'priceInr': 399,
      'bestValue': false,
    },
  ];
  ApiException? packageError;
  int packageCalls = 0;

  /// GET /api/diamonds/packages; `diamondPackageError` makes it fail.
  List<Map<String, dynamic>> diamondPackages = [
    {
      '_id': 'pk_small',
      'diamonds': 8820,
      'price': 100,
      'originalPrice': 250,
      'discountPercent': 60,
    },
    {'_id': 'pk_mid', 'diamonds': 1200, 'price': 199, 'originalPrice': 221},
    {'_id': 'pk_big', 'diamonds': 500, 'price': 49},
  ];
  ApiException? diamondPackageError;
  int diamondPackageCalls = 0;

  /// GET /api/diamonds/balance.
  int diamondBalance = 120;
  ApiException? diamondBalanceError;
  Duration diamondBalanceDelay = const Duration(milliseconds: 300);
  int diamondBalanceCalls = 0;

  /// POST /api/diamonds/purchase.
  final List<Object?> diamondPurchaseBodies = [];
  ApiException? diamondPurchaseError;

  /// When false, the purchase response has no balance (forces a re-fetch).
  bool diamondPurchaseReturnsBalance = true;

  /// GET /api/coins/balance: value, optional error, delay and call count.
  int serverBalance = 240;
  ApiException? balanceError;
  Duration balanceDelay = const Duration(milliseconds: 300);
  int balanceCalls = 0;

  /// GET/PATCH /api/users/me.
  Map<String, dynamic> me = {
    '_id': 'u1',
    'name': 'Guest explorer 1',
    'isGuest': true,
    'coinBalance': 100,
    'diamondBalance': 150,
    'favorites': <String>[],
    'createdAt': '2026-11-24T08:46:51.771Z',
  };
  int totalFavorites = 0;

  /// GET /api/discover/favorites: how many favorites the server holds
  /// (ids of users 0..n-1), plus error / call log.
  int favoritesTotal = 0;
  ApiException? favoritesError;
  final List<Map<String, dynamic>> favoritesQueries = [];
  ApiException? meError;
  int meGets = 0;

  /// While set, GET /api/users/me waits for it (a slow answer).
  Completer<void>? meGate;
  final List<FormData> patches = [];
  ApiException? patchError;

  /// POST /api/coins/purchase.
  final List<Object?> purchaseBodies = [];
  ApiException? purchaseError;
  Duration purchaseDelay = const Duration(milliseconds: 400);
  Duration packageDelay = const Duration(milliseconds: 300);
  final List<Map<String, dynamic>> discoverQueries = [];

  /// GET /api/chats: body, optional error and call count.
  Object? chatsBody = const {'conversations': []};
  ApiException? chatsError;
  int chatsCalls = 0;

  /// GET /api/discover/{id}: call log, optional error and delay.
  final List<String> detailsPaths = [];
  ApiException? detailsError;
  Duration detailsDelay = const Duration(milliseconds: 300);

  /// Next profile index for the Discover list.
  int _discoverCursor = 0;

  /// Extra fields on every Discover profile (`isReal`, `isOnCall`).
  Map<String, dynamic> profileExtra = const {};

  /// Every `POST /api/calls/agora-token` body sent during tests.
  final List<Object?> tokenBodies = [];

  /// POST /api/calls/check-eligibility answer.
  bool hasEnoughDiamonds = true;

  /// `video.url` of the videos / fallback APIs (null: no video left), and
  /// every video, fallback and watched request.
  String? callVideo;
  final List<String> videoRequests = [];

  @override
  Future<ApiResponse<dynamic>> post(
    String path, {
    Object? data,
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
  }) async {
    if (path == '/api/calls/check-eligibility') {
      return ApiResponse(
        statusCode: 200,
        data: {'hasEnoughDiamonds': hasEnoughDiamonds},
      );
    }
    if (path == '/api/calls/agora-token') {
      tokenBodies.add(data);
      return const ApiResponse(
        statusCode: 200,
        data: {'channel': 'fallback1', 'token': 'viewer-token', 'uid': 5},
      );
    }
    if (path.endsWith('/videos/watched')) {
      videoRequests.add('POST $path ${(data as Map)['url']}');
      return const ApiResponse(statusCode: 200, data: {'success': true});
    }
    if (path == '/api/diamonds/razorpay/order') {
      diamondPurchaseBodies.add(data);
      await Future<void>.delayed(purchaseDelay);
      if (diamondPurchaseError != null) throw diamondPurchaseError!;
      final id = (data as Map)['packageId'];
      return ApiResponse(
        statusCode: 201,
        data: {
          'keyId': 'rzp_test_key',
          'orderId': 'order_$id',
          'amount': 10000,
          'currency': 'INR',
        },
      );
    }
    if (path == '/api/diamonds/razorpay/verify') {
      final id = ((data as Map)['razorpayOrderId'] as String).substring(6);
      final pack = diamondPackages.firstWhere((p) => p['_id'] == id);
      diamondBalance += pack['diamonds'] as int;
      return ApiResponse(
        statusCode: 200,
        data: {
          'message': 'Purchase successful',
          if (diamondPurchaseReturnsBalance) 'diamondBalance': diamondBalance,
        },
      );
    }
    if (path == '/api/coins/purchase') {
      purchaseBodies.add(data);
      await Future<void>.delayed(purchaseDelay);
      if (purchaseError != null) throw purchaseError!;
      final id = (data as Map)['packageId'];
      final pack = packages.firstWhere((p) => p['id'] == id);
      serverBalance += pack['coins'] as int;
      return ApiResponse(
        statusCode: 200,
        data: {
          'coinBalance': serverBalance,
          'purchased': {
            'id': id,
            'label': pack['label'],
            'coins': pack['coins'],
          },
        },
      );
    }
    if (path.startsWith('/api/discover/') && path.endsWith('/favorite')) {
      favoritePaths.add(path);
      await Future<void>.delayed(const Duration(milliseconds: 400));
      if (favoriteError != null) throw favoriteError!;
      final id = path.split('/')[3];
      final now = serverFavorites.add(id) ? true : !serverFavorites.remove(id);
      return ApiResponse(
        statusCode: 200,
        data: {'isFavorited': favoriteResponseOverride ?? now},
      );
    }
    calls++;
    await Future<void>.delayed(const Duration(milliseconds: 300));
    if (error != null) throw error!;
    expect(path, '/api/auth/guest');
    return const ApiResponse(
      statusCode: 201,
      data: {
        'token': 'test-token',
        'user': {
          '_id': 'u1',
          'name': 'Guest explorer 1',
          'coinBalance': 100,
          'isGuest': true,
          'favorites': <String>[],
          'createdAt': '2026-11-24T08:46:51.771Z',
        },
      },
    );
  }

  @override
  Future<ApiResponse<dynamic>> patch(
    String path, {
    Object? data,
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
  }) async {
    expect(path, '/api/users/me');
    expect(options?.contentType, Headers.multipartFormDataContentType);
    final form = data! as FormData;
    patches.add(form);
    await Future<void>.delayed(const Duration(milliseconds: 400));
    if (patchError != null) throw patchError!;
    for (final f in form.fields) {
      me[f.key] = f.key == 'age' ? int.parse(f.value) : f.value;
    }
    if (form.files.any((f) => f.key == 'image')) {
      me['imageUrl'] = '/uploads/users/new.png';
    }
    return ApiResponse(statusCode: 200, data: {'user': me});
  }

  @override
  Future<ApiResponse<dynamic>> get(
    String path, {
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
  }) async {
    if (path.endsWith('/videos') || path.endsWith('/videos/fallback')) {
      videoRequests.add('GET $path');
      return ApiResponse(
        statusCode: 200,
        data: {
          'video': callVideo == null ? null : {'url': callVideo},
        },
      );
    }
    if (path == '/api/chats') {
      chatsCalls++;
      await Future<void>.delayed(const Duration(milliseconds: 300));
      final error = chatsError;
      if (error != null) throw error;
      return ApiResponse(data: chatsBody, statusCode: 200);
    }
    if (path == '/api/discover/favorites') {
      favoritesQueries.add({...?queryParameters});
      await Future<void>.delayed(const Duration(milliseconds: 300));
      if (favoritesError != null) throw favoritesError!;
      final page = queryParameters!['page'] as int;
      final limit = queryParameters['limit'] as int;
      final start = ((page - 1) * limit).clamp(0, favoritesTotal);
      final end = (start + limit).clamp(0, favoritesTotal);
      return ApiResponse(
        statusCode: 200,
        data: {
          'page': page,
          'limit': limit,
          'total': favoritesTotal,
          'profiles': [
            for (var i = start; i < end; i++)
              {..._profileJson(i), 'isFavorited': true},
          ],
        },
      );
    }
    if (path == '/api/users/me') {
      meGets++;
      await Future<void>.delayed(const Duration(milliseconds: 300));
      await meGate?.future;
      if (meError != null) throw meError!;
      return ApiResponse(
        statusCode: 200,
        data: {'user': me, 'totalFavorites': totalFavorites},
      );
    }
    if (path == '/api/diamonds/balance') {
      diamondBalanceCalls++;
      await Future<void>.delayed(diamondBalanceDelay);
      if (diamondBalanceError != null) throw diamondBalanceError!;
      return ApiResponse(
        statusCode: 200,
        data: {'diamondBalance': diamondBalance},
      );
    }
    if (path == '/api/diamonds/packages') {
      diamondPackageCalls++;
      await Future<void>.delayed(packageDelay);
      if (diamondPackageError != null) throw diamondPackageError!;
      return ApiResponse(statusCode: 200, data: {'packages': diamondPackages});
    }
    if (path == '/api/coins/balance') {
      balanceCalls++;
      await Future<void>.delayed(balanceDelay);
      if (balanceError != null) throw balanceError!;
      return ApiResponse(statusCode: 200, data: {'coinBalance': serverBalance});
    }
    if (path == '/api/coins/packages') {
      packageCalls++;
      await Future<void>.delayed(packageDelay);
      if (packageError != null) throw packageError!;
      return ApiResponse(statusCode: 200, data: {'packages': packages});
    }
    if (path.startsWith('/api/discover/')) {
      detailsPaths.add(path);
      await Future<void>.delayed(detailsDelay);
      if (detailsError != null) throw detailsError!;
      final id = path.split('/')[3];
      final i = int.parse(id.substring(id.length - 2));
      return ApiResponse(
        statusCode: 200,
        data: {
          'profile': {
            ..._profileJson(i),
            'bio': 'Details bio of user $i',
            'assets': [
              'https://example.test/uploads/partners/a-$i-0.jpg',
              'https://example.test/uploads/partners/a-$i-1.jpg',
              'https://example.test/uploads/partners/a-$i-2.jpg',
            ],
            'previewUrl':
                'https://drive.google.com/file/d/video$i/view?usp=drivesdk',
            'isFavorited': serverFavorites.contains(id),
            'createdAt': '2026-11-26T04:23:02.921Z',
          },
        },
      );
    }
    expect(path, '/api/discover');
    discoverQueries.add({...?queryParameters});
    await Future<void>.delayed(const Duration(milliseconds: 300));
    if (discoverErrors > 0) {
      discoverErrors--;
      throw const ApiException(
        'No internet connection. Please check your network.',
        type: ApiErrorType.noConnection,
      );
    }
    // Like the real backend: no page/cursor in the request or response;
    // each call hands out the next batch of the list.
    final limit = queryParameters!['limit'] as int;
    final start = _discoverCursor;
    final end = (start + limit).clamp(0, totalProfiles);
    _discoverCursor = end;
    return ApiResponse(
      statusCode: 200,
      data: {
        'limit': limit,
        'hasMore': end < totalProfiles,
        'profiles': [
          for (var i = start; i < end; i++)
            {
              ..._profileJson(repeatEvery == null ? i : i % repeatEvery!),
              ...profileExtra,
            },
        ],
      },
    );
  }
}

class _FakeImagePicker extends ImagePickerService {
  _FakeImagePicker({this.path, this.fail = false});

  String? path;
  final bool fail;
  int opened = 0;

  @override
  Future<String?> pickFromGallery() async {
    opened++;
    if (fail) throw Exception('no gallery');
    return path;
  }
}

class _FakePermissionService extends PermissionService {
  _FakePermissionService({
    Map<AppPermission, PermissionResult>? statuses,
    Map<AppPermission, PermissionResult>? dialogResults,
    this.statusesAfterSettings = const {},
  }) : statuses = {
         for (final p in AppPermission.values) p: PermissionResult.denied,
         ...?statuses,
       },
       dialogResults = {
         for (final p in AppPermission.values) p: PermissionResult.granted,
         ...?dialogResults,
       };

  final Map<AppPermission, PermissionResult> statuses;
  final Map<AppPermission, PermissionResult> dialogResults;
  final Map<AppPermission, PermissionResult> statusesAfterSettings;

  /// Permissions for which the system dialog was shown, in order.
  final List<AppPermission> requested = [];
  int settingsOpened = 0;

  /// While set, a system dialog stays open until it is completed.
  Completer<void>? hold;

  @override
  Future<PermissionResult> status(AppPermission permission) async =>
      statuses[permission]!;

  @override
  Future<PermissionResult> request(AppPermission permission) async {
    requested.add(permission);
    final gate = hold;
    if (gate != null) await gate.future;
    return statuses[permission] = dialogResults[permission]!;
  }

  @override
  Future<bool> openSettings() async {
    settingsOpened++;
    statuses.addAll(statusesAfterSettings);
    return true;
  }
}

const _agreeTitle = 'Please read and agree to the following terms';

class _Harness {
  _Harness(this.api, this.perms, this.prefs);
  final _FakeApiService api;
  final _FakePermissionService perms;
  final SharedPreferences prefs;
}

/// The Quick Login gradient loops forever, which pumpAndSettle can never
/// wait out; the app stops it when the system asks for no animations.
void _disableLoopingAnimations(WidgetTester tester) {
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
}

Future<_Harness> _openLogin(
  WidgetTester tester, {
  ApiException? error,
  _FakeApiService? api,
  _FakePermissionService? perms,
  _FakeImagePicker? picker,
  bool purchaseDialog = false,
  bool profileVideo = false,
  bool recordedCalls = false,
  RealCallEngine? callEngine,
  Map<String, Object> prefsValues = const {},
}) async {
  SharedPreferences.setMockInitialValues(prefsValues);
  final prefs = await SharedPreferences.getInstance();
  final fakeApi = api ?? _FakeApiService(error: error);
  final permissionService = perms ?? _FakePermissionService();
  _disableLoopingAnimations(tester);
  await tester.pumpWidget(
    MitraApp(
      prefs: prefs,
      apiService: fakeApi,
      permissionService: permissionService,
      imagePickerService: picker,
      paymentCheckout: FakeCheckout(),
      callEngine: callEngine,
      startupPopups: StartupPopups(
        showPurchaseDialog: purchaseDialog,
        profileVideo: profileVideo,
        recordedCalls: recordedCalls,
      ),
    ),
  );
  await tester.pump(const Duration(seconds: 3));
  await tester.pumpAndSettle();
  expect(find.text('Quick Login'), findsOneWidget);
  expect(find.text('I agree to the Terms & Conditions'), findsOneWidget);
  return _Harness(fakeApi, permissionService, prefs);
}

/// Simulates leaving the app (to Settings) and coming back.
Future<void> _leaveAndReturn(WidgetTester tester) async {
  final binding = tester.binding;
  binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
  binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
  binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
  await tester.pump();
  binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
  binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
  binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pump(const Duration(seconds: 1));
  await tester.pumpAndSettle();
}

/// Quick Login -> agree -> the login API runs -> Home opens and shows the
/// permissions sheet, which requests by itself and closes once done.
Future<void> _agreeAndOpenPermissions(WidgetTester tester) async {
  await tester.tap(find.text('Quick Login'));
  await tester.pumpAndSettle();
  expect(find.text(_agreeTitle), findsOneWidget);
  await tester.tap(find.text('Agree and continue'));
  await tester.pump(const Duration(seconds: 1));
  await tester.pumpAndSettle();
  expect(find.text('Me'), findsOneWidget, reason: 'on Home, not on Login');
}

/// Like [_agreeAndOpenPermissions], but the notification system dialog
/// stays open ([_FakePermissionService.hold]), so the sheet stays visible.
/// Frames are pumped by hand: the Continue spinner never settles.
Future<void> _agreeAndHoldPermissions(
  WidgetTester tester,
  _FakePermissionService perms,
) async {
  perms.hold = Completer<void>();
  await tester.tap(find.text('Quick Login'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Agree and continue'));
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump(const Duration(milliseconds: 600));
  await tester.pump(const Duration(seconds: 1));
  expect(find.text('Permissions needed'), findsOneWidget);
}

/// Answers the held system dialog; the flow then finishes and the sheet
/// closes.
Future<void> _releasePermissions(
  WidgetTester tester,
  _FakePermissionService perms,
) async {
  perms.hold?.complete();
  perms.hold = null;
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pumpAndSettle();
}

class _FakeCallEngine extends Fake implements RealCallEngine {
  final _events = StreamController<RealCallEngineEvent>.broadcast();

  @override
  Stream<RealCallEngineEvent> get events => _events.stream;

  void push(RealCallEngineEvent e) => _events.add(e);

  @override
  Future<void> joinAsViewer({
    required String channel,
    required String token,
    required int uid,
  }) async {}

  @override
  Future<void> leaveViewer() async {}

  @override
  Future<void> leave() async {}

  @override
  Widget remoteView(int uid) => const SizedBox();

  @override
  Future<void> dispose() async {}
}

void main() {
  group('Video call from a Discover card', () {
    const id = '6b0517200000000000000000';
    final screen = find.byKey(const ValueKey('video-call'));
    final busy = find.byKey(const ValueKey('host-busy-dialog'));

    Future<void> frames(WidgetTester tester) async {
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    Future<FakeVideoPlatform> tapCall(
      WidgetTester tester,
      _FakeApiService api, {
      RealCallEngine? engine,
    }) async {
      final video = FakeVideoPlatform.install();
      tester.view.devicePixelRatio = 3;
      tester.view.physicalSize = const Size(1230, 2520);
      addTearDown(tester.view.reset);
      await _openLogin(
        tester,
        api: api,
        profileVideo: true,
        callEngine: engine ?? _FakeCallEngine(),
      );
      await _agreeAndOpenPermissions(tester);
      await tester.tap(find.byKey(const ValueKey('video-call-$id')));
      await frames(tester);
      return video;
    }

    for (final (name, extra) in [
      ('not real', <String, dynamic>{}),
      ('on a call', <String, dynamic>{'isReal': true, 'isOnCall': true}),
    ]) {
      testWidgets('$name: checks eligibility and starts call:start flow (no old video API)', (
        tester,
      ) async {
        final api = _FakeApiService()..profileExtra = extra;
        await tapCall(tester, api);
        expect(find.byKey(const ValueKey('real-call-screen')), findsOneWidget);
        expect(screen, findsNothing);
        expect(busy, findsNothing);
        expect(api.videoRequests, isEmpty);
        await tester.pumpWidget(const SizedBox());
      });
    }
  });

  group('Automatic recorded-video calls', () {
    final ringing = find.byKey(const ValueKey('recorded-call-accept'));
    final decline = find.byKey(const ValueKey('recorded-call-decline'));
    final videoScreen = find.byKey(const ValueKey('video-call'));

    Future<void> seconds(WidgetTester tester, int count) async {
      for (var i = 0; i < count * 2; i++) {
        await tester.pump(const Duration(milliseconds: 500));
      }
    }

    Future<_Harness> openHome(
      WidgetTester tester, {
      Map<String, dynamic> extra = const {'isOnline': true},
      _FakeApiService? api,
    }) async {
      final h = await _openLogin(
        tester,
        api: (api ?? _FakeApiService())..profileExtra = extra,
        callEngine: _FakeCallEngine(),
        recordedCalls: true,
      );
      await _agreeAndOpenPermissions(tester);
      return h;
    }

    testWidgets('rings at 7 s, then 15 s and 20 s later, three times only', (
      tester,
    ) async {
      await openHome(tester);
      await seconds(tester, 4);
      expect(ringing, findsNothing);
      await seconds(tester, 4);
      expect(ringing, findsOneWidget);
      expect(find.text('Incoming call'), findsOneWidget);
      expect(find.text('Recorded video - not live'), findsNothing);
      expect(find.text('Incoming recorded video call'), findsNothing);
      expect(
        find.text(
          'This call uses diamonds. The price is not available right now.',
        ),
        findsOneWidget,
      );

      await tester.tap(decline);
      await seconds(tester, 12);
      expect(ringing, findsNothing);
      await seconds(tester, 4);
      expect(ringing, findsOneWidget);

      await tester.tap(decline);
      await seconds(tester, 17);
      expect(ringing, findsNothing);
      await seconds(tester, 4);
      expect(ringing, findsOneWidget);

      await tester.tap(decline);
      await seconds(tester, 60);
      expect(ringing, findsNothing);
      expect(videoScreen, findsNothing);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('shows the price the API sends', (tester) async {
      await openHome(
        tester,
        extra: {'isOnline': true, 'callDiamonds': 90, 'callMinutes': 1},
      );
      await seconds(tester, 8);
      expect(find.text('90 diamonds for 1 min'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('Accept opens the labelled video call, pauses timer while active, '
        'and resumes sequence 15 s after call ends', (tester) async {
      final api = _FakeApiService()..profileExtra = const {'isOnline': true};
      final engine = _FakeCallEngine();
      await _openLogin(
        tester,
        api: api,
        callEngine: engine,
        recordedCalls: true,
      );
      await _agreeAndOpenPermissions(tester);

      await seconds(tester, 8);
      await tester.tap(ringing);
      await seconds(tester, 2);
      expect(ringing, findsNothing);
      expect(videoScreen, findsOneWidget);
      expect(find.text('Recorded video - not live'), findsNothing);
      expect(
        api.tokenBodies.single,
        predicate<Object?>(
          (b) =>
              b is Map &&
              b['initiatedBy'] == 'partner' &&
              '${b['partnerId']}'.isNotEmpty,
        ),
      );

      // Publisher joins so the active call plays without timing out.
      engine.push(const RealCallRemoteJoined(7));
      await seconds(tester, 25);
      expect(ringing, findsNothing);

      // End the active call -> 2nd automatic call arrives 15 s after ending.
      engine.push(const RealCallRemoteLeft(7));
      await seconds(tester, 2);
      expect(videoScreen, findsNothing);

      await seconds(tester, 11);
      expect(ringing, findsNothing);
      await seconds(tester, 4);
      expect(ringing, findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('switching to another tab keeps timer running and rings over active tab', (
      tester,
    ) async {
      await openHome(tester);
      await seconds(tester, 3);
      expect(ringing, findsNothing);

      // Switch to Chats tab before 7 s completes: timer keeps running and rings over Chats.
      await tester.tap(find.text('Chats'));
      await tester.pump();
      await seconds(tester, 6);
      expect(ringing, findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('offline-only partners: never rings', (tester) async {
      await openHome(tester, extra: {'isOnline': false, 'isReal': false});
      await seconds(tester, 50);
      expect(ringing, findsNothing);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('unanswered call auto-declines at 10 s and resumes sequence 15 s later', (
      tester,
    ) async {
      await openHome(tester);
      await seconds(tester, 8);
      expect(ringing, findsOneWidget);

      // Still ringing before 10s, auto-declined & closed by 10s.
      await seconds(tester, 7);
      expect(ringing, findsOneWidget);
      await seconds(tester, 4);
      expect(ringing, findsNothing);

      // Next call in the sequence rings 15 s after the 10s timeout.
      await seconds(tester, 11);
      expect(ringing, findsNothing);
      await seconds(tester, 5);
      expect(ringing, findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('accepted call auto-ends at 59 s and resumes sequence 15 s later', (
      tester,
    ) async {
      final engine = _FakeCallEngine();
      await _openLogin(
        tester,
        api: _FakeApiService()..profileExtra = const {'isOnline': true},
        callEngine: engine,
        recordedCalls: true,
      );
      await _agreeAndOpenPermissions(tester);

      await seconds(tester, 8);
      await tester.tap(ringing);
      await seconds(tester, 1);
      expect(videoScreen, findsOneWidget);

      engine.push(const RealCallRemoteJoined(7));
      await seconds(tester, 57);
      expect(videoScreen, findsOneWidget);
      expect(ringing, findsNothing);

      // Strict 59s limit stops the call automatically.
      await seconds(tester, 2);
      expect(videoScreen, findsNothing);

      // 2nd incoming call arrives 15s after the 59s call ended.
      await seconds(tester, 13);
      expect(ringing, findsNothing);
      await seconds(tester, 3);
      expect(ringing, findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('only real partners: never rings', (tester) async {
      await openHome(tester, extra: {'isOnline': true, 'isReal': true});
      await seconds(tester, 50);
      expect(ringing, findsNothing);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('background stops the ringing and the timers', (tester) async {
      await openHome(tester);
      await seconds(tester, 8);
      expect(ringing, findsOneWidget);
      final binding = tester.binding;
      binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await seconds(tester, 40);
      expect(ringing, findsNothing);

      binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await seconds(tester, 12);
      expect(ringing, findsNothing, reason: 'full 15 s again');
      await seconds(tester, 4);
      expect(ringing, findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('pushing another screen keeps timer running and rings over it', (
      tester,
    ) async {
      await openHome(tester);
      await tester.tap(
        find.byKey(ValueKey('exclusive-card-${_profileJson(0)['id']}')),
      );
      await seconds(tester, 2);
      expect(find.byKey(const ValueKey('details-more')), findsOneWidget);
      await seconds(tester, 7);
      expect(ringing, findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('after 3 calls complete, returning to Discover stays stopped until fresh app launch', (
      tester,
    ) async {
      await openHome(tester);
      await seconds(tester, 8);
      expect(ringing, findsOneWidget);
      await tester.tap(decline);

      await seconds(tester, 16);
      expect(ringing, findsOneWidget);
      await tester.tap(decline);

      await seconds(tester, 21);
      expect(ringing, findsOneWidget);
      await tester.tap(decline);

      // Staying on Discover or returning to Discover in same session: nothing more triggers.
      await seconds(tester, 40);
      expect(ringing, findsNothing);

      await tester.tap(find.text('Chats'));
      await tester.pump();
      await seconds(tester, 10);
      expect(ringing, findsNothing);

      await tester.tap(find.text('Discover'));
      await tester.pump();
      await seconds(tester, 30);
      expect(ringing, findsNothing);

      // Unmount current app session and launch fresh (simulating app kill + relaunch).
      await tester.pumpWidget(const SizedBox());
      await openHome(tester);
      await seconds(tester, 8);
      expect(ringing, findsOneWidget);
      await tester.tap(decline);

      await seconds(tester, 16);
      expect(ringing, findsOneWidget);
      await tester.tap(decline);

      await seconds(tester, 21);
      expect(ringing, findsOneWidget);
      await tester.tap(decline);

      await seconds(tester, 30);
      expect(ringing, findsNothing);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets(
      'zero or insufficient diamonds on Accept opens Buy Diamonds dialog and blocks call',
      (tester) async {
        // Case 1: Zero diamonds.
        final apiZero = _FakeApiService()
          ..profileExtra = const {'isOnline': true}
          ..diamondBalance = 0;
        await openHome(tester, api: apiZero);
        await seconds(tester, 8);
        expect(ringing, findsOneWidget);

        await tester.tap(ringing);
        await seconds(tester, 1);
        expect(videoScreen, findsNothing);
        expect(apiZero.tokenBodies, isEmpty);
        expect(find.byKey(const ValueKey('call-limit-dialog')), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey('call-limit-close')));
        await seconds(tester, 1);
        expect(videoScreen, findsNothing);
        expect(apiZero.tokenBodies, isEmpty);
        await tester.pumpWidget(const SizedBox());

        // Case 2: Non-zero but insufficient diamonds.
        final apiLow = _FakeApiService()
          ..profileExtra = const {'isOnline': true}
          ..diamondBalance = 5
          ..hasEnoughDiamonds = false;
        await openHome(tester, api: apiLow);
        await seconds(tester, 8);
        expect(ringing, findsOneWidget);

        await tester.tap(ringing);
        await seconds(tester, 1);
        expect(videoScreen, findsNothing);
        expect(apiLow.tokenBodies, isEmpty);
        expect(find.byKey(const ValueKey('call-limit-dialog')), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
      },
    );
  });

  group('Startup popups on Home', () {
    Future<_Harness> loginWithDialog(
      WidgetTester tester, {
      _FakeApiService? api,
      Map<String, Object> prefsValues = const {},
    }) async {
      tester.view.devicePixelRatio = 3;
      tester.view.physicalSize = const Size(1230, 2520);
      addTearDown(tester.view.reset);
      // The dialog only opens when the diamond balance is 0.
      final fakeApi = (api ?? _FakeApiService())..diamondBalance = 0;
      final h = await _openLogin(
        tester,
        api: fakeApi,
        purchaseDialog: true,
        prefsValues: prefsValues,
      );
      await tester.tap(find.text('Quick Login'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Agree and continue'));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 600));
      return h;
    }

    final dialog = find.byKey(const ValueKey('call-limit-dialog'));

    Future<void> closeDialog(WidgetTester tester) async {
      await tester.tap(find.byKey(const ValueKey('call-limit-close')));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
    }

    testWidgets('Home opens the new diamond dialog, then permissions', (
      tester,
    ) async {
      final h = await loginWithDialog(tester);
      await tester.pump(const Duration(seconds: 1));

      // The new Buy Diamonds dialog first, and only that one.
      expect(dialog, findsOneWidget);
      expect(find.text('Buy Diamonds'), findsOneWidget);
      expect(find.text('Get more diamonds'), findsNothing); // old dialog
      expect(find.text('Permissions needed'), findsNothing);
      expect(find.text('Me'), findsOneWidget); // Home is underneath
      // Packs from the diamonds API.
      expect(
        h.api.diamondPackageCalls,
        greaterThanOrEqualTo(1),
      ); // dialog + Coins tab
      expect(h.api.packageCalls, 0); // old coins API not used
      expect(find.text('8,820'), findsOneWidget);
      expect(find.text('₹100'), findsOneWidget);
      expect(find.text('₹199'), findsOneWidget);
      expect(find.text('₹49'), findsOneWidget);
      expect(find.text('60% Off'), findsOneWidget);

      // Close it: the permissions sheet follows, never overlapping, and
      // requests by itself (no Continue tap), then closes.
      await closeDialog(tester);
      expect(dialog, findsNothing);
      expect(h.perms.requested, [
        AppPermission.notifications,
        AppPermission.camera,
        AppPermission.microphone,
      ]);
      expect(find.text('Permissions needed'), findsNothing);
    });

    testWidgets(
      'a diamond balance above 0 skips the dialog, straight to permissions',
      (tester) async {
        tester.view.devicePixelRatio = 3;
        tester.view.physicalSize = const Size(1230, 2520);
        addTearDown(tester.view.reset);
        final api = _FakeApiService()..diamondBalance = 5;
        final h = await _openLogin(tester, api: api, purchaseDialog: true);
        await tester.tap(find.text('Quick Login'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Agree and continue'));
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pump(const Duration(milliseconds: 600));
        await tester.pump(const Duration(seconds: 1));
        await tester.pumpAndSettle();

        expect(dialog, findsNothing);
        expect(h.perms.requested, [
          AppPermission.notifications,
          AppPermission.camera,
          AppPermission.microphone,
        ]);
        expect(find.text('Permissions needed'), findsNothing);
      },
    );

    testWidgets('a failed balance check falls back to showing the dialog', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 3;
      tester.view.physicalSize = const Size(1230, 2520);
      addTearDown(tester.view.reset);
      final api = _FakeApiService()
        ..diamondBalance = 5
        ..diamondBalanceError = const ApiException(
          'No internet connection.',
          type: ApiErrorType.noConnection,
        );
      await _openLogin(tester, api: api, purchaseDialog: true);
      await tester.tap(find.text('Quick Login'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Agree and continue'));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump(const Duration(seconds: 1));

      expect(dialog, findsOneWidget);
    });

    testWidgets('fits on a small screen without overflow', (tester) async {
      await loginWithDialog(tester);
      tester.view.devicePixelRatio = 2;
      tester.view.physicalSize = const Size(640, 960); // 320 x 480 logical
      await tester.pump(const Duration(seconds: 1));
      expect(dialog, findsOneWidget);
      expect(tester.takeException(), isNull);
      await closeDialog(tester);
    });

    testWidgets('Continue buys the selected pack, closes, then permissions', (
      tester,
    ) async {
      final api = _FakeApiService();
      final h = await loginWithDialog(tester, api: api);
      await tester.pump(const Duration(seconds: 1));

      await tester.tap(find.byKey(const ValueKey('call-limit-pack-pk_big')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('call-limit-continue')));
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pumpAndSettle();

      expect(api.diamondPurchaseBodies, [
        {'packageId': 'pk_big'},
      ]);
      expect(dialog, findsNothing);
      // The permissions sheet follows directly, requesting by itself.
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(h.perms.requested.first, AppPermission.notifications);
      expect(find.text('Permissions needed'), findsNothing);
      await tester.pump(const Duration(seconds: 4)); // toast timer
    });

    testWidgets('a failed purchase keeps the dialog open', (tester) async {
      final api = _FakeApiService()
        ..diamondPurchaseError = const ApiException(
          'Guest users cannot purchase diamonds',
          type: ApiErrorType.client,
        );
      await loginWithDialog(tester, api: api);
      await tester.pump(const Duration(seconds: 1));

      await tester.tap(find.byKey(const ValueKey('call-limit-continue')));
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('Guest users cannot purchase diamonds'), findsOneWidget);
      expect(dialog, findsOneWidget);
      expect(find.text('Permissions needed'), findsNothing);
      await tester.pump(const Duration(seconds: 4)); // toast timer
      await tester.pumpAndSettle();
    });

    testWidgets('with permissions already done, closing ends the sequence', (
      tester,
    ) async {
      await loginWithDialog(
        tester,
        prefsValues: {'permission_flow_completed': true},
      );
      await tester.pump(const Duration(seconds: 1));
      await closeDialog(tester);
      expect(dialog, findsNothing);
      expect(find.text('Permissions needed'), findsNothing);
    });

    testWidgets('shimmer while packs load, error with Retry', (tester) async {
      final api = _FakeApiService()
        ..packageDelay = const Duration(seconds: 2)
        ..diamondPackageError = const ApiException(
          'No internet connection. Please check your network.',
          type: ApiErrorType.noConnection,
        );
      await loginWithDialog(tester, api: api);
      expect(find.byKey(const ValueKey('call-limit-shimmer')), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      expect(
        find.text('No internet connection. Please check your network.'),
        findsWidgets,
      );
      api.diamondPackageError = null;
      api.packageDelay = const Duration(milliseconds: 100);
      await tester.tap(find.byKey(const ValueKey('call-limit-retry')));
      await tester.pump(const Duration(seconds: 1));
      expect(find.byKey(const ValueKey('call-limit-packs')), findsOneWidget);
      await tester.pumpAndSettle();
    });
  });

  group('Login buttons', () {
    testWidgets(
      'permission sheet: no subtitles, Continue matches the agree button',
      (tester) async {
        final perms = _FakePermissionService();
        await _openLogin(tester, perms: perms);
        await _agreeAndHoldPermissions(tester, perms);

        for (final gone in [
          'For video calls',
          'For voice calls',
          'Chat and call updates',
          'For calls and updates',
          'Choose what you want to allow.',
          'Demo switches only',
        ]) {
          expect(find.textContaining(gone, findRichText: true), findsNothing);
        }
        expect(find.textContaining('device must separately'), findsNothing);
        expect(find.byType(Switch), findsNWidgets(3));
        // The Continue button (showing its spinner while the system dialog
        // is up) keeps the agree button's height.
        final continueButton = find.descendant(
          of: find.byType(BottomSheet),
          matching: find.byType(PrimaryButton),
        );
        expect(
          tester.getSize(continueButton).height,
          AppDimensions.buttonHeight,
        );

        // Compact: only a small gap remains under "Not now".
        final screenH =
            tester.view.physicalSize.height / tester.view.devicePixelRatio;
        final gap = screenH - tester.getRect(find.text('Not now')).bottom;
        expect(gap, lessThan(24), reason: 'gap under Not now: $gap');
        await _releasePermissions(tester, perms);
      },
    );

    testWidgets('bottom card holds the buttons and checkbox', (
      tester,
    ) async {
      await _openLogin(tester);
      final panel = find
          .ancestor(
            of: find.text('Quick Login'),
            matching: find.byWidgetPredicate(
              (w) =>
                  w is Container &&
                  w.decoration is BoxDecoration &&
                  (w.decoration! as BoxDecoration).borderRadius ==
                      BorderRadius.circular(AppDimensions.radiusXl),
            ),
          )
          .first;
      for (final inside in [
        find.text('Quick Login'),
        find.text('More login options'),
        find.byType(Checkbox),
      ]) {
        expect(find.descendant(of: panel, matching: inside), findsOneWidget);
      }
      final screen = tester.view.physicalSize / tester.view.devicePixelRatio;
      final rect = tester.getRect(panel);
      // Floats with the same small margin on the sides and the bottom.
      expect(rect.width, screen.width - 28);
      expect(rect.bottom, closeTo(screen.height - 14, 1));
      // The title stays on the screen center, above the panel.
      expect(tester.getRect(find.byType(MitraLogo)).bottom, lessThan(rect.top));
    });

    testWidgets('More login options opens the email login, every time; '
        'Quick Login is unchanged', (tester) async {
      tester.view.devicePixelRatio = 3;
      tester.view.physicalSize = const Size(1230, 2520);
      addTearDown(tester.view.reset);
      await _openLogin(tester);
      for (var round = 0; round < 2; round++) {
        await tester.tap(find.text('More login options'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.byKey(const ValueKey('email-field')), findsOneWidget);
        expect(find.text('Login with Email'), findsOneWidget);
        // Back to Login; the button works again.
        await tester.tap(find.byKey(const ValueKey('auth-back')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.byKey(const ValueKey('email-field')), findsNothing);
        expect(find.text('Quick Login'), findsOneWidget);
      }
    });

    testWidgets('Quick Login and More login options have the same height', (
      tester,
    ) async {
      await _openLogin(tester);
      final quick = tester.getSize(
        find
            .ancestor(
              of: find.text('Quick Login'),
              matching: find.byType(Container),
            )
            .first,
      );
      final more = tester.getSize(
        find
            .ancestor(
              of: find.text('More login options'),
              matching: find.byType(Container),
            )
            .first,
      );
      expect(quick.height, AppDimensions.buttonHeight);
      expect(more.height, AppDimensions.buttonHeight);
      expect(quick.width, more.width);
    });

    testWidgets('Quick Login gradient moves continuously', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      await tester.pumpWidget(
        MitraApp(prefs: prefs, apiService: _FakeApiService()),
      );
      await tester.pump(const Duration(seconds: 3)); // splash -> login
      await tester.pump(const Duration(seconds: 1));

      Gradient gradientNow() {
        final box = tester.widget<Container>(
          find
              .ancestor(
                of: find.text('Quick Login'),
                matching: find.byType(Container),
              )
              .first,
        );
        return (box.decoration! as BoxDecoration).gradient!;
      }

      final a = gradientNow();
      await tester.pump(const Duration(milliseconds: 700));
      final b = gradientNow();
      await tester.pump(const Duration(milliseconds: 700));
      final c = gradientNow();
      expect(a.transform, isNot(equals(b.transform)));
      expect(b.transform, isNot(equals(c.transform)));
      // Still tappable while animating.
      await tester.tap(find.text('Quick Login'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(Dialog), findsOneWidget);
    });
  });

  group('Agreement gate', () {
    testWidgets(
      'login UI: CRUSH CALL title, no tagline/icon, agreement dialog',
      (tester) async {
        await _openLogin(tester);
        expect(find.text('CRUSH CALL'), findsOneWidget);
        expect(find.text('Mitra'), findsNothing);
        expect(find.textContaining('Meet new people'), findsNothing);
        expect(find.byIcon(Icons.bolt_rounded), findsNothing);
        // The logo (text + heart) is centered, near the top.
        final screen = tester.view.physicalSize / tester.view.devicePixelRatio;
        final logo = tester.getRect(find.byType(MitraLogo));
        expect(logo.center.dx, closeTo(screen.width / 2, 1));
        expect(logo.center.dy, lessThan(screen.height / 2));

        await tester.tap(find.text('Quick Login'));
        await tester.pumpAndSettle();
        // A centered dialog (not a bottom sheet) with the button above the links.
        expect(find.byType(Dialog), findsOneWidget);
        expect(find.byType(BottomSheet), findsNothing);
        final title = tester.getTopLeft(find.text(_agreeTitle)).dy;
        final button = tester.getTopLeft(find.text('Agree and continue')).dy;
        final links = tester
            .getTopLeft(find.textContaining('User agreement'))
            .dy;
        expect(title < button && button < links, isTrue);
      },
    );

    testWidgets('Agree and continue calls the API at once; permissions come '
        'later, on Home', (tester) async {
      final h = await _openLogin(tester);
      expect(tester.widget<Checkbox>(find.byType(Checkbox)).value, isFalse);

      await tester.tap(find.text('Quick Login'));
      await tester.pumpAndSettle();
      expect(find.text(_agreeTitle), findsOneWidget);
      expect(h.api.calls, 0);

      await tester.tap(find.text('Agree and continue'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(h.api.calls, 1, reason: 'login starts right after agreeing');
      expect(find.text('Permissions needed'), findsNothing);
      expect(tester.widget<Checkbox>(find.byType(Checkbox)).value, isTrue);

      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(h.api.calls, 1, reason: 'no duplicate call');
      expect(TokenManager(h.prefs).token, 'test-token');
      expect(TokenManager(h.prefs).userId, 'u1');
      expect(TokenManager(h.prefs).isGuest, isTrue);
      // Home is open and only now did the permissions sheet run (by
      // itself, no tap needed).
      expect(find.text('Me'), findsOneWidget);
      expect(h.perms.requested.first, AppPermission.notifications);
      expect(h.prefs.getBool('permission_flow_completed'), isTrue);
    });

    testWidgets('Checked box: no dialog, logs in directly', (tester) async {
      final h = await _openLogin(tester);

      await tester.tap(find.byType(Checkbox));
      await tester.pump();
      expect(tester.widget<Checkbox>(find.byType(Checkbox)).value, isTrue);

      await tester.tap(find.text('Quick Login'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text(_agreeTitle), findsNothing);
      expect(h.api.calls, 1);
      await tester.pumpAndSettle();
      // On Home the permissions sheet ran by itself.
      expect(h.perms.requested.first, AppPermission.notifications);
    });

    testWidgets('After agreeing, Quick Login never shows the dialog again', (
      tester,
    ) async {
      final api = _FakeApiService(
        error: const ApiException(
          'No internet connection. Please check your network.',
          type: ApiErrorType.noConnection,
        ),
      );
      final h = await _openLogin(tester, api: api);
      await tester.tap(find.text('Quick Login'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Agree and continue'));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(h.api.calls, 1);
      expect(find.text('Quick Login'), findsOneWidget); // login failed

      await tester.tap(find.text('Quick Login'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text(_agreeTitle), findsNothing);
      expect(h.api.calls, 2);
      await tester.pumpAndSettle();
    });

    testWidgets('Closing the agree sheet stops the flow', (tester) async {
      final h = await _openLogin(tester);

      await tester.tap(find.text('Quick Login'));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pumpAndSettle();

      expect(find.text(_agreeTitle), findsNothing);
      expect(find.text('Permissions needed'), findsNothing);
      expect(tester.widget<Checkbox>(find.byType(Checkbox)).value, isFalse);
      expect(h.api.calls, 0);
      expect(h.perms.requested, isEmpty);
    });
  });

  group('Permission flow', () {
    testWidgets('the sheet requests by itself: notifications, then camera '
        'and microphone', (tester) async {
      final h = await _openLogin(tester);
      await _agreeAndOpenPermissions(tester);

      // No Continue / Not now tap.
      expect(h.perms.requested, [
        AppPermission.notifications,
        AppPermission.camera,
        AppPermission.microphone,
      ]);
      expect(h.perms.settingsOpened, 0);
      expect(h.prefs.getBool('permission_flow_completed'), isTrue);
      expect(h.prefs.getString('permission_decision_notifications'), 'granted');
      expect(h.api.calls, 1, reason: 'login was a single call');
      expect(find.text('Permissions needed'), findsNothing);
      expect(find.text('Me'), findsOneWidget); // stays on Home
    });

    testWidgets('the sheet stays shown while the system dialog is up; the '
        "user's answer is what counts", (tester) async {
      final perms = _FakePermissionService(
        dialogResults: {AppPermission.notifications: PermissionResult.denied},
      );
      final h = await _openLogin(tester, perms: perms);
      await _agreeAndHoldPermissions(tester, perms);

      // Requested at once; nothing else until the user answers.
      expect(perms.requested, [AppPermission.notifications]);
      expect(find.text('Not now'), findsOneWidget);
      expect(h.prefs.getBool('permission_flow_completed'), isNull);

      await _releasePermissions(tester, perms);
      // Refused in the system dialog: recorded as refused, never granted.
      expect(h.prefs.getString('permission_decision_notifications'), 'denied');
      expect(perms.requested, [
        AppPermission.notifications,
        AppPermission.camera,
        AppPermission.microphone,
      ]);
      expect(perms.settingsOpened, 0);
      expect(find.text('Permissions needed'), findsNothing);
    });

    testWidgets('notification refused still asks camera and mic', (
      tester,
    ) async {
      final perms = _FakePermissionService(
        dialogResults: {
          AppPermission.notifications: PermissionResult.permanentlyDenied,
        },
      );
      final h = await _openLogin(tester, perms: perms);
      await _agreeAndOpenPermissions(tester);

      expect(perms.requested, [
        AppPermission.notifications,
        AppPermission.camera,
        AppPermission.microphone,
      ]);
      expect(perms.settingsOpened, 0, reason: 'a fresh refusal is respected');
      expect(
        h.prefs.getString('permission_decision_notifications'),
        'permanentlyDenied',
      );
      expect(h.api.calls, 1);
    });

    testWidgets('already granted notification is not requested', (
      tester,
    ) async {
      final perms = _FakePermissionService(
        statuses: {AppPermission.notifications: PermissionResult.granted},
      );
      await _openLogin(tester, perms: perms);
      await _agreeAndOpenPermissions(tester);

      expect(perms.requested, [AppPermission.camera, AppPermission.microphone]);
    });

    testWidgets('Camera and microphone are handled independently', (
      tester,
    ) async {
      final perms = _FakePermissionService(
        dialogResults: {AppPermission.camera: PermissionResult.denied},
      );
      final h = await _openLogin(tester, perms: perms);
      await _agreeAndOpenPermissions(tester);

      expect(h.prefs.getString('permission_decision_camera'), 'denied');
      expect(h.prefs.getString('permission_decision_microphone'), 'granted');
      expect(h.api.calls, 1);
    });

    testWidgets('Permissions asked before are not requested again', (
      tester,
    ) async {
      final perms = _FakePermissionService();
      await _openLogin(
        tester,
        perms: perms,
        prefsValues: {'permission_decision_camera': 'denied'},
      );
      await _agreeAndOpenPermissions(tester);

      expect(perms.requested, [
        AppPermission.notifications,
        AppPermission.microphone,
      ]);
    });

    testWidgets('permanently denied before: recorded as it is, Settings is '
        'never opened without a tap', (tester) async {
      final perms = _FakePermissionService(
        statuses: {
          AppPermission.notifications: PermissionResult.permanentlyDenied,
        },
      );
      final h = await _openLogin(tester, perms: perms);
      await _agreeAndOpenPermissions(tester);

      expect(perms.settingsOpened, 0);
      expect(perms.requested, [AppPermission.camera, AppPermission.microphone]);
      expect(
        h.prefs.getString('permission_decision_notifications'),
        'permanentlyDenied',
      );
      expect(find.text('Permissions needed'), findsNothing);
      expect(h.api.calls, 1);
    });

    testWidgets('Sheet is never shown again once the flow is completed', (
      tester,
    ) async {
      final perms = _FakePermissionService();
      final h = await _openLogin(
        tester,
        perms: perms,
        prefsValues: {'permission_flow_completed': true},
      );

      await tester.tap(find.byType(Checkbox));
      await tester.pump();
      await tester.tap(find.text('Quick Login'));
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();

      expect(find.text('Permissions needed'), findsNothing);
      expect(perms.requested, isEmpty);
      expect(h.api.calls, 1);
      expect(find.byType(DiscoverProfileCard), findsWidgets);
    });
  });

  group('Discover API', () {
    /// Logs in through the full flow and lands on Discover (still loading).
    Future<void> goToDiscover(
      WidgetTester tester,
      _FakeApiService api, {
      _FakeImagePicker? picker,
    }) async {
      // Phone-sized screen (410 x 840 logical px) so the grid is not hidden
      // behind the bottom nav of the small default test surface.
      tester.view.devicePixelRatio = 3;
      tester.view.physicalSize = const Size(1230, 2520);
      addTearDown(tester.view.reset);
      await _openLogin(
        tester,
        api: api,
        picker: picker,
        prefsValues: {'permission_flow_completed': true},
      );
      await tester.tap(find.text('Quick Login'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Agree and continue'));
      // Login (300 ms) completes, Home opens, Discover starts loading.
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 100));
    }

    group('Chats API', () {
      Future<void> openChats(WidgetTester tester) async {
        await tester.tap(find.text('Chats'));
        await tester.pump();
      }

      testWidgets('loads GET /api/chats and shows the real conversations', (
        tester,
      ) async {
        final api = _FakeApiService()
          ..chatsBody = {
            'conversations': [
              {
                'id': 'c1',
                'other': {'id': 'p1', 'name': 'Nisha', 'avatarUrl': ''},
                'lastMessage': {
                  'text': 'Call ended - 0:12',
                  'senderRole': 'user',
                  'createdAt': '2020-01-01T10:00:00.000Z',
                },
                'unreadCount': 2,
              },
            ],
          };
        await goToDiscover(tester, api);
        await tester.pump(const Duration(seconds: 1));
        await tester.pumpAndSettle();
        expect(api.chatsCalls, 1, reason: 'loaded with Home');

        await openChats(tester);
        await tester.pump(const Duration(seconds: 1));
        await tester.pumpAndSettle();
        expect(api.chatsCalls, 2, reason: 'refreshed when the tab opens');
        expect(find.text('Nisha'), findsOneWidget);
        expect(find.text('Call ended - 0:12'), findsOneWidget);
        expect(find.text('01/01/2020'), findsOneWidget);
        expect(find.text('2'), findsOneWidget);
        expect(find.text('Ananya'), findsNothing, reason: 'no dummy data');
        expect(tester.takeException(), isNull);
      });

      testWidgets('empty list shows the empty state', (tester) async {
        final api = _FakeApiService();
        await goToDiscover(tester, api);
        await tester.pump(const Duration(seconds: 1));
        await tester.pumpAndSettle();
        await openChats(tester);
        await tester.pump(const Duration(seconds: 1));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('chats-empty')), findsOneWidget);
        expect(find.text('No chats yet'), findsOneWidget);
      });

      testWidgets('error shows Retry; Retry loads the list', (tester) async {
        final api = _FakeApiService()
          ..chatsError = const ApiException('No internet connection.');
        await goToDiscover(tester, api);
        await tester.pump(const Duration(seconds: 1));
        await tester.pumpAndSettle();
        await openChats(tester);
        await tester.pump(const Duration(seconds: 1));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('chats-error')), findsOneWidget);
        expect(find.text('No internet connection.'), findsOneWidget);

        api
          ..chatsError = null
          ..chatsBody = {
            'conversations': [
              {
                'id': 'c1',
                'other': {'id': 'p1', 'name': 'Riya'},
                'lastMessage': {'text': 'Hi'},
                'unreadCount': 0,
              },
            ],
          };
        await tester.tap(find.text('Retry'));
        await tester.pump();
        expect(find.byKey(const ValueKey('chats-loading')), findsOneWidget);
        await tester.pump(const Duration(seconds: 1));
        await tester.pumpAndSettle();
        expect(find.text('Riya'), findsOneWidget);
        expect(find.byKey(const ValueKey('chats-error')), findsNothing);
      });
    });

    testWidgets('shows shimmer while loading, then real API profiles', (
      tester,
    ) async {
      final api = _FakeApiService();
      await goToDiscover(tester, api);

      expect(find.byKey(const ValueKey('discover-shimmer')), findsOneWidget);
      expect(find.byType(DiscoverProfileCard), findsNothing);

      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('discover-shimmer')), findsNothing);
      expect(api.discoverQueries.first, {'limit': 10, 'isVip': false});
      expect(find.text('User 0, 20'), findsOneWidget);
      expect(find.text('User 1, 21'), findsOneWidget);
      // isOnline is mapped: user 0 is online, user 1 is offline.
      expect(
        find.byWidgetPredicate((w) => w is StatusDot && w.isOnline),
        findsWidgets,
      );
      expect(
        find.byWidgetPredicate((w) => w is StatusDot && !w.isOnline),
        findsWidgets,
      );
    });

    testWidgets('loads the next pages while scrolling and stops at the end', (
      tester,
    ) async {
      final api = _FakeApiService(); // 22 profiles => batches of 10, 10, 2
      await goToDiscover(tester, api);
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(api.discoverQueries.length, 1);

      Future<void> scrollDown() async {
        await tester.drag(
          find.byType(CustomScrollView),
          const Offset(0, -3000),
        );
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pumpAndSettle();
      }

      await scrollDown();
      await scrollDown();
      await scrollDown();
      await scrollDown();

      // Same request each time (no invented page numbers).
      expect(api.discoverQueries, [
        for (var i = 0; i < 3; i++) {'limit': 10, 'isVip': false},
      ]);
      expect(find.text('User 21, 41'), findsOneWidget);

      // The server said hasMore: false: no further requests.
      await scrollDown();
      expect(api.discoverQueries.length, 3);
    });

    testWidgets('shows an empty state', (tester) async {
      await goToDiscover(tester, _FakeApiService(totalProfiles: 0));
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();

      expect(find.text('No profiles yet'), findsOneWidget);
      expect(find.byType(DiscoverProfileCard), findsNothing);
    });

    testWidgets('shows an error with Retry, then loads on retry', (
      tester,
    ) async {
      final api = _FakeApiService(discoverErrors: 1);
      await goToDiscover(tester, api);
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();

      expect(
        find.text('No internet connection. Please check your network.'),
        findsOneWidget,
      );
      expect(find.text('Retry'), findsOneWidget);
      expect(find.byType(DiscoverProfileCard), findsNothing);

      await tester.tap(find.text('Retry'));
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();

      expect(find.text('Retry'), findsNothing);
      expect(find.text('User 0, 20'), findsOneWidget);
      expect(api.discoverQueries.length, 2);
    });

    group('Favorite API', () {
      const user0 = '6b0517200000000000000000';
      final heart = find.byKey(const ValueKey('favorite-$user0'));
      Finder filled() => find.descendant(
        of: heart,
        matching: find.byIcon(Icons.favorite_rounded),
      );
      Finder outline() => find.descendant(
        of: heart,
        matching: find.byIcon(Icons.favorite_border_rounded),
      );

      Future<void> openGrid(WidgetTester tester, _FakeApiService api) async {
        await goToDiscover(tester, api);
        await tester.pump(const Duration(seconds: 1));
        await tester.pumpAndSettle();
        expect(outline(), findsOneWidget);
      }

      testWidgets('flips at once, settles on the API value, shows toasts', (
        tester,
      ) async {
        final api = _FakeApiService();
        await openGrid(tester, api);

        await tester.tap(heart);
        await tester.pump(const Duration(milliseconds: 50));
        // Optimistic: the icon is already filled while the request runs.
        expect(filled(), findsOneWidget);
        expect(find.textContaining('favorites'), findsNothing);

        await tester.pump(const Duration(milliseconds: 600));
        expect(api.favoritePaths, ['/api/discover/$user0/favorite']);
        expect(filled(), findsOneWidget);
        expect(find.text('Added User 0 to favorites'), findsOneWidget);

        await tester.pumpAndSettle(); // toast finishes and disappears
        expect(find.textContaining('favorites'), findsNothing);

        await tester.tap(heart);
        await tester.pump(const Duration(milliseconds: 50));
        expect(outline(), findsOneWidget);
        await tester.pump(const Duration(milliseconds: 600));
        expect(find.text('Removed User 0 from favorites'), findsOneWidget);
        expect(api.favoritePaths.length, 2);
        await tester.pumpAndSettle();
      });

      testWidgets('ignores extra taps while a request is in flight', (
        tester,
      ) async {
        final api = _FakeApiService();
        await openGrid(tester, api);

        await tester.tap(heart);
        await tester.pump(const Duration(milliseconds: 20));
        await tester.tap(heart);
        await tester.pump(const Duration(milliseconds: 20));
        await tester.tap(heart);
        await tester.pump(const Duration(milliseconds: 600));

        expect(api.favoritePaths.length, 1);
        expect(filled(), findsOneWidget);
        await tester.pumpAndSettle();
      });

      testWidgets('reverts the icon and shows an error toast on failure', (
        tester,
      ) async {
        final api = _FakeApiService(
          favoriteError: const ApiException(
            'No internet connection. Please check your network.',
            type: ApiErrorType.noConnection,
          ),
        );
        await openGrid(tester, api);

        await tester.tap(heart);
        await tester.pump(const Duration(milliseconds: 50));
        expect(filled(), findsOneWidget);

        await tester.pump(const Duration(milliseconds: 600));
        expect(outline(), findsOneWidget, reason: 'reverted');
        expect(
          find.text('No internet connection. Please check your network.'),
          findsOneWidget,
        );
        await tester.pumpAndSettle();

        // The button works again afterwards.
        api.favoriteError = null;
        await tester.tap(heart);
        await tester.pump(const Duration(milliseconds: 600));
        expect(filled(), findsOneWidget);
        expect(find.text('Added User 0 to favorites'), findsOneWidget);
        expect(api.favoritePaths.length, 2);
        await tester.pumpAndSettle();
      });

      testWidgets('the server response decides the final state', (
        tester,
      ) async {
        final api = _FakeApiService(favoriteResponseOverride: false);
        await openGrid(tester, api);

        await tester.tap(heart);
        await tester.pump(const Duration(milliseconds: 50));
        expect(filled(), findsOneWidget); // optimistic guess
        await tester.pump(const Duration(milliseconds: 600));

        expect(outline(), findsOneWidget); // server said "not favorited"
        expect(find.text('Removed User 0 from favorites'), findsOneWidget);
        await tester.pumpAndSettle();
      });
    });

    group('Wallet (diamonds) API', () {
      Future<void> openWallet(WidgetTester tester, _FakeApiService api) async {
        // The test font (Ahem) is much wider than the real one, so text rows
        // can overflow here only. Ignore that.
        final original = FlutterError.onError;
        FlutterError.onError = (details) {
          if (details.exceptionAsString().contains('overflowed')) return;
          original?.call(details);
        };
        addTearDown(() => FlutterError.onError = original);
        await goToDiscover(tester, api);
        await tester.tap(find.text('Diamonds'));
        await tester.pump(const Duration(milliseconds: 50));
      }

      Future<void> tapVisible(WidgetTester tester, Finder finder) async {
        await tester.ensureVisible(finder);
        await tester.pump();
        await tester.tap(finder);
      }

      final continueButton = find.byKey(const ValueKey('diamond-continue'));
      Finder buying() => find.descendant(
        of: continueButton,
        matching: find.byType(CircularProgressIndicator),
      );

      testWidgets('shimmer, then API packs with prices and discounts', (
        tester,
      ) async {
        final api = _FakeApiService();
        await openWallet(tester, api);
        expect(find.byKey(const ValueKey('packs-shimmer')), findsOneWidget);
        await tester.pumpAndSettle();

        expect(find.byKey(const ValueKey('packs-shimmer')), findsNothing);
        expect(find.text('8,820'), findsOneWidget);
        expect(find.text('1,200'), findsOneWidget);
        expect(find.text('500'), findsOneWidget);
        expect(find.descendant(of: find.byType(DiamondPriceText), matching: find.text('100')), findsOneWidget);
        expect(find.descendant(of: find.byType(DiamondPriceText), matching: find.text('199')), findsOneWidget);
        expect(find.descendant(of: find.byType(DiamondPriceText), matching: find.text('49')), findsOneWidget);
        expect(find.text('250'), findsOneWidget);
        expect(find.text('60% Off'), findsOneWidget);
        // Worked out from originalPrice when the API sends no percent.
        expect(find.text('10% Off'), findsOneWidget);
        expect(find.text('My Wallet'), findsOneWidget);
        expect(find.text('120'), findsWidgets);
        expect(api.diamondPackageCalls, 1);
        expect(api.diamondBalanceCalls, 1);
      });

      testWidgets('error shows Retry, then loads', (tester) async {
        final api = _FakeApiService()
          ..diamondPackageError = const ApiException(
            'No internet connection. Please check your network.',
            type: ApiErrorType.noConnection,
          );
        await openWallet(tester, api);
        await tester.pumpAndSettle();
        expect(
          find.text('No internet connection. Please check your network.'),
          findsOneWidget,
        );
        expect(continueButton, findsNothing);

        api.diamondPackageError = null;
        await tapVisible(tester, find.text('Retry'));
        await tester.pumpAndSettle();
        expect(find.text('8,820'), findsOneWidget);
        expect(api.diamondPackageCalls, 2);
      });

      testWidgets('empty list shows an empty state', (tester) async {
        final api = _FakeApiService()..diamondPackages = [];
        await openWallet(tester, api);
        await tester.pumpAndSettle();
        expect(find.text('No diamond packs available'), findsOneWidget);
        expect(continueButton, findsNothing);
      });

      testWidgets('balance shows shimmer, then the API value', (tester) async {
        final api = _FakeApiService()
          ..diamondBalance = 777
          ..diamondBalanceDelay = const Duration(seconds: 3);
        await openWallet(tester, api);
        expect(find.byKey(const ValueKey('balance-shimmer')), findsOneWidget);
        expect(find.text('777'), findsNothing);
        await tester.pump(const Duration(seconds: 3));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('balance-shimmer')), findsNothing);
        expect(find.text('777'), findsWidgets);
      });

      testWidgets('balance error shows a message, tap retries', (tester) async {
        final api = _FakeApiService()
          ..diamondBalanceError = const ApiException(
            'No internet connection. Please check your network.',
            type: ApiErrorType.noConnection,
          );
        await openWallet(tester, api);
        await tester.pumpAndSettle();
        expect(find.textContaining('No internet connection'), findsWidgets);

        api.diamondBalanceError = null;
        await tapVisible(tester, find.byKey(const ValueKey('balance-retry')));
        await tester.pumpAndSettle();
        expect(find.text('120'), findsWidgets);
        expect(find.byKey(const ValueKey('balance-retry')), findsNothing);
      });

      testWidgets('Continue buys the preselected first pack', (tester) async {
        final api = _FakeApiService();
        await openWallet(tester, api);
        await tester.pumpAndSettle();

        await tapVisible(tester, continueButton);
        await tester.pump(const Duration(milliseconds: 100));
        expect(buying(), findsOneWidget);
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.text('Purchase successful'), findsOneWidget);
        await tester.pumpAndSettle();

        expect(api.diamondPurchaseBodies, [
          {'packageId': 'pk_small'},
        ]);
        expect(buying(), findsNothing);
        expect(find.text('8,940'), findsWidgets);
        expect(api.diamondBalanceCalls, 1, reason: 'balance came back');
      });

      testWidgets('tapping a card selects it; Continue sends its id', (
        tester,
      ) async {
        final api = _FakeApiService();
        await openWallet(tester, api);
        await tester.pumpAndSettle();

        await tapVisible(
          tester,
          find.byKey(const ValueKey('diamond-price-pk_big')),
        );
        await tester.pumpAndSettle();
        expect(api.diamondPurchaseBodies, isEmpty, reason: 'only selects');

        await tapVisible(tester, continueButton);
        await tester.pump(const Duration(milliseconds: 600));
        await tester.pumpAndSettle();
        expect(api.diamondPurchaseBodies, [
          {'packageId': 'pk_big'},
        ]);
        expect(find.text('620'), findsWidgets);
      });

      testWidgets('fetches the balance again when the purchase response has '
          'none', (tester) async {
        final api = _FakeApiService()..diamondPurchaseReturnsBalance = false;
        await openWallet(tester, api);
        await tester.pumpAndSettle();

        await tapVisible(tester, continueButton);
        await tester.pump(const Duration(milliseconds: 600));
        await tester.pumpAndSettle();
        expect(api.diamondBalanceCalls, 2);
        expect(find.text('8,940'), findsWidgets);
        await tester.pump(const Duration(milliseconds: 400));
      });

      testWidgets('taps while a purchase runs are ignored', (tester) async {
        final api = _FakeApiService();
        await openWallet(tester, api);
        await tester.pumpAndSettle();

        await tapVisible(tester, continueButton);
        await tester.pump(const Duration(milliseconds: 50));
        await tester.tap(continueButton, warnIfMissed: false);
        await tester.tap(
          find.byKey(const ValueKey('diamond-price-pk_big')),
          warnIfMissed: false,
        );
        await tester.pump(const Duration(milliseconds: 600));
        await tester.pumpAndSettle();
        expect(api.diamondPurchaseBodies, [
          {'packageId': 'pk_small'},
        ]);
      });

      testWidgets('a failed purchase shows the error and keeps the balance', (
        tester,
      ) async {
        final api = _FakeApiService()
          ..diamondPurchaseError = const ApiException(
            'Payment failed',
            type: ApiErrorType.server,
          );
        await openWallet(tester, api);
        await tester.pumpAndSettle();

        await tapVisible(tester, continueButton);
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.text('Payment failed'), findsOneWidget);
        await tester.pumpAndSettle();
        expect(find.text('120'), findsWidgets);
        expect(buying(), findsNothing);

        api.diamondPurchaseError = null;
        await tester.pump(const Duration(seconds: 4));
        await tapVisible(tester, continueButton);
        await tester.pump(const Duration(milliseconds: 500));
        await tester.pumpAndSettle();
        expect(api.diamondPurchaseBodies.length, 2);
        expect(find.text('8,940'), findsWidgets);
      });
    });

    group('My Profile + Edit Profile API', () {
      Future<void> openMe(
        WidgetTester tester,
        _FakeApiService api, {
        _FakeImagePicker? picker,
      }) async {
        await goToDiscover(tester, api, picker: picker);
        await tester.tap(find.text('Me'));
        await tester.pump(const Duration(milliseconds: 600));
        await tester.pumpAndSettle();
      }

      Future<void> openEdit(WidgetTester tester) async {
        await tester.scrollUntilVisible(
          find.text('Edit my profile'),
          200,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.tap(find.text('Edit my profile'));
        await tester.pumpAndSettle();
        expect(find.text('Edit profile'), findsOneWidget);
      }

      // Real file IO needs the real clock inside widget tests.
      Future<void> realIo(WidgetTester tester) => tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 300)),
      );

      testWidgets('shows the account and total favorites from the API', (
        tester,
      ) async {
        final api = _FakeApiService()
          ..totalFavorites = 3
          ..me['age'] = 27;
        await openMe(tester, api);

        expect(api.meGets, greaterThanOrEqualTo(1));
        expect(find.text('Guest explorer 1'), findsOneWidget);
        expect(find.text('Age 27'), findsOneWidget);
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('stat-favorites')),
            matching: find.text('3'),
          ),
          findsOneWidget,
        );
        // The live diamond balance from /api/diamonds/balance (120, not
        // coinBalance 100 or stale me.diamondBalance 150) is shown.
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('stat-coins')),
            matching: find.text('120'),
          ),
          findsOneWidget,
        );
        expect(find.text('24 Nov 2026'), findsOneWidget);
        // Removed from the UI.
        expect(find.text('User ID'), findsNothing);
        expect(find.text('u1'), findsNothing);
        expect(find.text('No favorites yet'), findsNothing);
        expect(find.byKey(const ValueKey('profile-skeleton')), findsNothing);
      });

      testWidgets('fetches again each time the tab is opened', (tester) async {
        final api = _FakeApiService();
        await openMe(tester, api);
        final before = api.meGets;

        api.totalFavorites = 5;
        await tester.tap(find.text('Discover'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Me'));
        await tester.pump(const Duration(milliseconds: 600));
        await tester.pumpAndSettle();

        expect(api.meGets, before + 1);
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('stat-favorites')),
            matching: find.text('5'),
          ),
          findsOneWidget,
        );
      });

      testWidgets('shows an error with Retry when loading fails', (
        tester,
      ) async {
        final api = _FakeApiService()
          ..meError = const ApiException(
            'No internet connection. Please check your network.',
            type: ApiErrorType.noConnection,
          );
        await goToDiscover(tester, api);
        await tester.tap(find.text('Me'));
        await tester.pump(const Duration(milliseconds: 600));
        await tester.pumpAndSettle();
        expect(find.text("Couldn't load your account"), findsOneWidget);

        api.meError = null;
        await tester.tap(find.text('Retry'));
        await tester.pump(const Duration(milliseconds: 600));
        await tester.pumpAndSettle();
        expect(find.text('Guest explorer 1'), findsOneWidget);
      });

      testWidgets('menu is still there', (tester) async {
        await openMe(tester, _FakeApiService());
        await tester.scrollUntilVisible(
          find.text('Help & support'),
          200,
          scrollable: find.byType(Scrollable).last,
        );
        expect(find.text('Help & support'), findsOneWidget);
      });

      testWidgets('edit name and age: multipart PATCH, then profile updates', (
        tester,
      ) async {
        final api = _FakeApiService();
        await openMe(tester, api);
        await openEdit(tester);
        final getsBefore = api.meGets;

        expect(
          find.descendant(
            of: find.byKey(const ValueKey('field-name')),
            matching: find.text('Guest explorer 1'),
          ),
          findsOneWidget,
        );
        await tester.enterText(
          find.byKey(const ValueKey('field-name')),
          'Asha',
        );
        await tester.enterText(find.byKey(const ValueKey('field-age')), '25');
        await tester.tap(find.byKey(const ValueKey('save-profile')));
        await tester.pump(const Duration(milliseconds: 100));
        // Loading state: the button shows a spinner and ignores taps.
        expect(find.byType(CircularProgressIndicator), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('save-profile')));
        await tester.pump(const Duration(milliseconds: 600));
        await tester.pumpAndSettle();

        expect(api.patches.length, 1);
        final form = api.patches.single;
        expect(
          {for (final f in form.fields) f.key: f.value},
          {'name': 'Asha', 'age': '25'},
        );
        expect(form.files, isEmpty);

        // Back on the profile with the new data, and re-fetched.
        expect(find.text('Edit profile'), findsNothing);
        expect(find.text('Asha'), findsOneWidget);
        expect(find.text('Age 25'), findsOneWidget);
        expect(api.meGets, getsBefore + 1);
      });

      testWidgets('picking a photo uploads it in the "image" field', (
        tester,
      ) async {
        final file = File('${Directory.systemTemp.path}/mitra_test_pick.png')
          ..writeAsBytesSync([137, 80, 78, 71, 13, 10, 26, 10]);
        addTearDown(() {
          try {
            file.deleteSync();
          } on FileSystemException {
            // Still open on Windows; the OS temp folder cleans it up.
          }
        });
        final picker = _FakeImagePicker(path: file.path);
        final api = _FakeApiService();
        await openMe(tester, api, picker: picker);
        await openEdit(tester);

        await tester.tap(find.byKey(const ValueKey('pick-photo')));
        await tester.pumpAndSettle();
        expect(picker.opened, 1);
        expect(find.byKey(const ValueKey('picked-photo')), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey('save-profile')));
        await realIo(tester);
        await tester.pump(const Duration(milliseconds: 600));
        await tester.pumpAndSettle();

        expect(api.patches.length, 1);
        final files = api.patches.single.files;
        expect(files.length, 1);
        expect(files.single.key, 'image');
        expect(files.single.value.filename, 'mitra_test_pick.png');
        // The profile now shows the uploaded picture.
        expect(find.byKey(const ValueKey('profile-photo')), findsOneWidget);
      });

      testWidgets('cancelling the gallery changes nothing', (tester) async {
        final cancelled = _FakeImagePicker();
        await openMe(tester, _FakeApiService(), picker: cancelled);
        await openEdit(tester);
        await tester.tap(find.byKey(const ValueKey('pick-photo')));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('picked-photo')), findsNothing);
      });

      testWidgets('a gallery error shows a message and keeps the old photo', (
        tester,
      ) async {
        final picker = _FakeImagePicker(fail: true);
        await openMe(tester, _FakeApiService(), picker: picker);
        await openEdit(tester);
        await tester.tap(find.byKey(const ValueKey('pick-photo')));
        await tester.pump(const Duration(milliseconds: 100));
        expect(
          find.text("Couldn't open your gallery. Please try again."),
          findsOneWidget,
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('picked-photo')), findsNothing);
      });

      testWidgets('validates name and age before calling the API', (
        tester,
      ) async {
        final api = _FakeApiService();
        await openMe(tester, api);
        await openEdit(tester);

        await tester.enterText(find.byKey(const ValueKey('field-name')), '  ');
        await tester.enterText(find.byKey(const ValueKey('field-age')), '12');
        await tester.tap(find.byKey(const ValueKey('save-profile')));
        await tester.pumpAndSettle();
        expect(find.text('Please enter your name'), findsOneWidget);
        expect(find.text('Enter an age between 18 and 99'), findsOneWidget);
        expect(api.patches, isEmpty);
      });

      testWidgets('a failed save shows the error and can be retried', (
        tester,
      ) async {
        final api = _FakeApiService()
          ..patchError = const ApiException(
            'Name is not allowed',
            type: ApiErrorType.client,
          );
        await openMe(tester, api);
        await openEdit(tester);

        await tester.enterText(find.byKey(const ValueKey('field-name')), 'Bad');
        await tester.tap(find.byKey(const ValueKey('save-profile')));
        await tester.pump(const Duration(milliseconds: 600));
        expect(find.text('Name is not allowed'), findsOneWidget);
        await tester.pumpAndSettle();
        expect(find.text('Edit profile'), findsOneWidget); // still here

        api.patchError = null;
        await tester.enterText(
          find.byKey(const ValueKey('field-name')),
          'Good',
        );
        await tester.tap(find.byKey(const ValueKey('save-profile')));
        await tester.pump(const Duration(milliseconds: 600));
        await tester.pumpAndSettle();
        expect(api.patches.length, 2);
        expect(find.text('Good'), findsOneWidget);
      });
    });

    group('Favorites screen', () {
      const id0 = '6b0517200000000000000000';
      final favCard = find.byKey(const ValueKey('stat-favorites'));

      Future<void> openFavorites(
        WidgetTester tester,
        _FakeApiService api,
      ) async {
        await goToDiscover(tester, api);
        await tester.tap(find.text('Me'));
        await tester.pump(const Duration(milliseconds: 600));
        await tester.pumpAndSettle();
        await tester.tap(favCard);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
      }

      testWidgets('tapping the favorites card opens the list from the API', (
        tester,
      ) async {
        final api = _FakeApiService()
          ..favoritesTotal = 3
          ..totalFavorites = 3;
        await openFavorites(tester, api);
        expect(find.text('My favorites'), findsOneWidget);
        expect(find.byKey(const ValueKey('favorites-shimmer')), findsOneWidget);

        await tester.pump(const Duration(milliseconds: 600));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('favorites-shimmer')), findsNothing);
        expect(api.favoritesQueries.first, {'page': 1, 'limit': 10});
        expect(find.text('User 0, 20'), findsOneWidget);
        expect(find.text('User 2, 22'), findsOneWidget);
        expect(find.text('English • Hindi'), findsWidgets);
        expect(find.text('Bio of user 1'), findsOneWidget);
        // Status (user 0 online, 1 offline) and favorite state are mapped.
        expect(
          find.byWidgetPredicate((w) => w is StatusDot && w.isOnline),
          findsWidgets,
        );
        expect(
          find.byWidgetPredicate((w) => w is StatusDot && !w.isOnline),
          findsWidgets,
        );
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('favorite-state-$id0')),
            matching: find.byIcon(Icons.favorite_rounded),
          ),
          findsOneWidget,
        );
      });

      testWidgets('paginates with page/limit and stops at total', (
        tester,
      ) async {
        final api = _FakeApiService()
          ..favoritesTotal = 25
          ..totalFavorites = 25;
        await openFavorites(tester, api);
        await tester.pump(const Duration(milliseconds: 600));
        await tester.pumpAndSettle();
        expect(api.favoritesQueries.length, 1);

        Future<void> scrollToEnd() async {
          await tester.drag(
            find.byType(CustomScrollView),
            const Offset(0, -3000),
          );
          await tester.pump(const Duration(milliseconds: 100));
          await tester.pump(const Duration(milliseconds: 600));
          await tester.pumpAndSettle();
        }

        await scrollToEnd();
        expect(api.favoritesQueries.length, 2);
        expect(api.favoritesQueries.last, {'page': 2, 'limit': 10});
        await scrollToEnd();
        expect(api.favoritesQueries.length, 3);
        expect(api.favoritesQueries.last, {'page': 3, 'limit': 10});
        await scrollToEnd();
        // 20 + 5 = 25 = total: nothing more to load.
        expect(api.favoritesQueries.length, 3);
        await tester.dragUntilVisible(
          find.text('User 24, 44'),
          find.byType(CustomScrollView),
          const Offset(0, -200),
        );
        expect(find.text('User 24, 44'), findsOneWidget);
      });

      testWidgets('shows an empty state', (tester) async {
        final api = _FakeApiService();
        await openFavorites(tester, api);
        await tester.pump(const Duration(milliseconds: 600));
        await tester.pumpAndSettle();
        expect(find.text('No favorites yet'), findsOneWidget);
      });

      testWidgets('shows an error with Retry, then loads', (tester) async {
        final api = _FakeApiService()
          ..favoritesTotal = 2
          ..favoritesError = const ApiException(
            'No internet connection. Please check your network.',
            type: ApiErrorType.noConnection,
          );
        await openFavorites(tester, api);
        await tester.pump(const Duration(milliseconds: 600));
        await tester.pumpAndSettle();
        expect(
          find.text('No internet connection. Please check your network.'),
          findsOneWidget,
        );
        api.favoritesError = null;
        await tester.tap(find.text('Retry'));
        await tester.pump(const Duration(milliseconds: 600));
        await tester.pumpAndSettle();
        expect(find.text('User 0, 20'), findsOneWidget);
      });

      testWidgets('opens the details screen; un-favoriting there removes the '
          'card and syncs Discover and the count', (tester) async {
        final api = _FakeApiService()
          ..favoritesTotal = 2
          ..totalFavorites = 2
          ..serverFavorites.addAll([
            '6b0517200000000000000000',
            '6b0517200000000000000001',
          ]);
        await openFavorites(tester, api);
        await tester.pump(const Duration(milliseconds: 600));
        await tester.pumpAndSettle();

        await tester.tap(find.text('User 1, 21'));
        await tester.pumpAndSettle();
        expect(find.text('Say hello'), findsOneWidget);
        expect(find.text('Call Me'), findsOneWidget);
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('details-favorite')),
            matching: find.byIcon(Icons.favorite_rounded),
          ),
          findsOneWidget,
        );

        // Un-favorite, then back.
        await tester.tap(find.byKey(const ValueKey('details-favorite')));
        await tester.pump(const Duration(milliseconds: 600));
        await tester.pumpAndSettle();
        await tester.tap(find.byIcon(Icons.arrow_back_rounded));
        await tester.pumpAndSettle();
        expect(find.text('My favorites'), findsOneWidget);
        expect(find.text('User 1, 21'), findsNothing);
        expect(find.text('User 0, 20'), findsOneWidget);

        // Leave the list: profile count is re-fetched.
        api.totalFavorites = 1;
        await tester.tap(find.byKey(const ValueKey('favorites-back')));
        await tester.pump(const Duration(milliseconds: 600));
        await tester.pumpAndSettle();
        expect(find.text('My favorites'), findsNothing);
        expect(
          find.descendant(of: favCard, matching: find.text('1')),
          findsOneWidget,
        );
      });
    });

    group('Profile screen favorite', () {
      const user1 = '6b0517200000000000000001';
      final detailsHeart = find.byKey(const ValueKey('details-favorite'));
      final gridHeart = find.byKey(const ValueKey('favorite-$user1'));
      Finder filledIn(Finder of) => find.descendant(
        of: of,
        matching: find.byIcon(Icons.favorite_rounded),
      );
      Finder outlineIn(Finder of) => find.descendant(
        of: of,
        matching: find.byIcon(Icons.favorite_border_rounded),
      );

      Future<void> openDetails(WidgetTester tester, _FakeApiService api) async {
        await goToDiscover(tester, api);
        await tester.pump(const Duration(seconds: 1));
        await tester.pumpAndSettle();
        await tester.tap(find.text('User 1, 21'));
        await tester.pumpAndSettle();
        expect(detailsHeart, findsOneWidget);
        expect(outlineIn(detailsHeart), findsOneWidget);
      }

      Future<void> goBack(WidgetTester tester) async {
        await tester.tap(find.byIcon(Icons.arrow_back_rounded));
        await tester.pumpAndSettle();
      }

      testWidgets('shows name, ID and status below the photo', (tester) async {
        await openDetails(tester, _FakeApiService());

        expect(find.text('User 1, 21'), findsOneWidget);
        expect(find.textContaining('ID '), findsOneWidget);
        expect(find.text('Offline'), findsOneWidget);
        expect(find.text('Say hello'), findsOneWidget);
        expect(find.text('Call Me'), findsOneWidget);

        // Back, heart and more buttons sit at the top of the photo, not
        // mid-photo; heart sits left of the more button, both on the right.
        final back = tester.getCenter(find.byIcon(Icons.arrow_back_rounded));
        final heart = tester.getCenter(detailsHeart);
        final more = tester.getCenter(
          find.byKey(const ValueKey('details-more')),
        );
        expect(back.dy, lessThan(100));
        expect(heart.dy, lessThan(100));
        expect(more.dy, lessThan(100));
        expect(back.dx, lessThan(80));
        expect(heart.dx, greaterThan(300));
        expect(more.dx, greaterThan(heart.dx));
        // Name and status sit under the photo, on one row.
        final carouselBox = tester.getRect(
          find.byKey(const ValueKey('profile-media-carousel')),
        );
        final name = tester.getRect(find.text('User 1, 21'));
        expect(name.top, greaterThanOrEqualTo(carouselBox.bottom));
        expect(
          tester.getCenter(find.text('Offline')).dy,
          closeTo(name.center.dy, 12),
        );
        expect(find.text('About Me'), findsOneWidget);
      });

      testWidgets('the more button opens Report / Block for this partner', (
        tester,
      ) async {
        await openDetails(tester, _FakeApiService());

        await tester.tap(find.byKey(const ValueKey('details-more')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('partner-safety-sheet')),
          findsOneWidget,
        );
        expect(find.text('Report'), findsOneWidget);
        expect(find.text('Block'), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey('partner-safety-report')));
        await tester.pumpAndSettle();
        expect(find.text('Report User 1?'), findsOneWidget);
      });

      testWidgets('favorite flips at once, toasts, and syncs to the grid', (
        tester,
      ) async {
        final api = _FakeApiService();
        await openDetails(tester, api);

        await tester.tap(detailsHeart);
        await tester.pump(const Duration(milliseconds: 50));
        expect(filledIn(detailsHeart), findsOneWidget); // optimistic
        await tester.pump(const Duration(milliseconds: 600));
        expect(find.text('Added User 1 to favorites'), findsOneWidget);
        expect(api.favoritePaths, ['/api/discover/$user1/favorite']);
        await tester.pumpAndSettle();

        await goBack(tester);
        expect(
          find.byType(DiscoverProfileCard),
          findsWidgets,
        ); // back on Discover
        expect(filledIn(gridHeart), findsOneWidget);
        expect(api.favoritePaths.length, 1, reason: 'sync makes no API call');
      });

      testWidgets('unfavorite shows its own toast', (tester) async {
        final api = _FakeApiService();
        await openDetails(tester, api);

        await tester.tap(detailsHeart);
        await tester.pump(const Duration(milliseconds: 600));
        await tester.pumpAndSettle();
        await tester.tap(detailsHeart);
        await tester.pump(const Duration(milliseconds: 50));
        expect(outlineIn(detailsHeart), findsOneWidget);
        await tester.pump(const Duration(milliseconds: 600));
        expect(find.text('Removed User 1 from favorites'), findsOneWidget);
        await tester.pumpAndSettle();
      });

      testWidgets('reverts and shows an error toast when the API fails', (
        tester,
      ) async {
        final api = _FakeApiService(
          favoriteError: const ApiException(
            'No internet connection. Please check your network.',
            type: ApiErrorType.noConnection,
          ),
        );
        await openDetails(tester, api);

        await tester.tap(detailsHeart);
        await tester.pump(const Duration(milliseconds: 50));
        expect(filledIn(detailsHeart), findsOneWidget);
        await tester.pump(const Duration(milliseconds: 600));
        expect(outlineIn(detailsHeart), findsOneWidget);
        expect(
          find.text('No internet connection. Please check your network.'),
          findsOneWidget,
        );
        await tester.pumpAndSettle();

        await goBack(tester);
        expect(outlineIn(gridHeart), findsOneWidget);
      });

      testWidgets('ignores repeat taps while the request is running', (
        tester,
      ) async {
        final api = _FakeApiService();
        await openDetails(tester, api);

        await tester.tap(detailsHeart);
        await tester.pump(const Duration(milliseconds: 20));
        await tester.tap(detailsHeart);
        await tester.pump(const Duration(milliseconds: 20));
        await tester.tap(detailsHeart);
        await tester.pump(const Duration(milliseconds: 600));

        expect(api.favoritePaths.length, 1);
        expect(filledIn(detailsHeart), findsOneWidget);
        await tester.pumpAndSettle();
      });

      testWidgets('going back mid-request still hands back the final state', (
        tester,
      ) async {
        final api = _FakeApiService();
        await openDetails(tester, api);

        await tester.tap(detailsHeart);
        await tester.pump(const Duration(milliseconds: 50));
        await tester.tap(find.byIcon(Icons.arrow_back_rounded));
        await tester.pump(const Duration(milliseconds: 100));
        // Still waiting for the server before leaving.
        expect(detailsHeart, findsOneWidget);

        await tester.pump(const Duration(seconds: 1)); // server answers
        await tester.pumpAndSettle();
        expect(find.byType(DiscoverProfileCard), findsWidgets);
        expect(filledIn(gridHeart), findsOneWidget);
        expect(api.favoritePaths.length, 1);
      });
    });

    testWidgets('repeated profiles are all shown and can be opened', (
      tester,
    ) async {
      final api = _FakeApiService(repeatEvery: 3);
      await goToDiscover(tester, api);
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();

      // 10 results from 3 people: every result is a card.
      expect(find.text('User 0, 20'), findsAtLeastNWidgets(2));
      expect(find.text('User 1, 21'), findsAtLeastNWidgets(2));
      expect(tester.takeException(), isNull);

      // Opening a repeated person works (only one card owns the Hero).
      await tester.tap(find.text('User 1, 21').first);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Details bio of user 1'), findsOneWidget);
    });

    testWidgets('tapping a profile opens its details from the API data', (
      tester,
    ) async {
      await goToDiscover(tester, _FakeApiService());
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();

      await tester.tap(find.text('User 1, 21'));
      await tester.pumpAndSettle();

      expect(find.text('User 1, 21'), findsOneWidget);
      expect(find.text('Details bio of user 1'), findsOneWidget);
      expect(find.text('Offline'), findsOneWidget);
      expect(find.text('Languages'), findsOneWidget);
      expect(find.text('English'), findsOneWidget);
      expect(find.text('Hindi'), findsOneWidget);
      expect(find.textContaining('ID '), findsOneWidget);
      // The API sends no pricing yet, so that card is hidden.
      expect(find.text('Available for a call'), findsNothing);
      expect(find.text('Say hello'), findsOneWidget);
      expect(find.text('Call Me'), findsOneWidget);
    });

    group('Partner details API', () {
      const user1 = '6b0517200000000000000001';
      final carousel = find.byKey(const ValueKey('profile-media-carousel'));
      Finder dots() => find.descendant(
        of: find.byKey(const ValueKey('profile-media-dots')),
        matching: find.byType(AnimatedContainer),
      );
      int page(WidgetTester tester) =>
          tester.widget<PageView>(carousel).controller!.page!.round();

      /// The active page dot is the solid white one.
      bool dotActive(WidgetTester tester, int i) =>
          (tester.widget<AnimatedContainer>(dots().at(i)).decoration
                  as BoxDecoration)
              .color ==
          Colors.white;

      Future<void> tapUser1(WidgetTester tester, _FakeApiService api) async {
        await goToDiscover(tester, api);
        await tester.pump(const Duration(seconds: 1));
        await tester.pumpAndSettle();
        await tester.tap(find.text('User 1, 21'));
      }

      testWidgets('loads once by partner id, shimmer first, then the API '
          'profile', (tester) async {
        final api = _FakeApiService()
          ..detailsDelay = const Duration(seconds: 2);
        await tapUser1(tester, api);
        await tester.pump(const Duration(milliseconds: 600));
        await tester.pump(const Duration(milliseconds: 600));
        expect(
          find.byKey(const ValueKey('details-content-shimmer')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('details-header-shimmer')),
          findsOneWidget,
        );
        expect(find.byKey(const ValueKey('details-favorite')), findsNothing);
        expect(find.text('Say hello'), findsOneWidget);

        await tester.pumpAndSettle();
        expect(api.detailsPaths, ['/api/discover/$user1']);
        expect(
          find.byKey(const ValueKey('details-content-shimmer')),
          findsNothing,
        );
        expect(find.text('Details bio of user 1'), findsOneWidget);
        expect(find.byKey(const ValueKey('details-favorite')), findsOneWidget);
      });

      testWidgets('carousel: video then every asset, dots follow swipes', (
        tester,
      ) async {
        final api = _FakeApiService();
        await tapUser1(tester, api);
        await tester.pumpAndSettle();

        // previewUrl + 3 assets.
        expect(carousel, findsOneWidget);
        expect(dots(), findsNWidgets(4));
        expect(page(tester), 0);
        expect(dotActive(tester, 0), isTrue);

        await tester.drag(carousel, const Offset(-400, 0));
        await tester.pumpAndSettle();
        expect(page(tester), 1);
        expect(dotActive(tester, 1), isTrue);

        await tester.drag(carousel, const Offset(-400, 0));
        await tester.pumpAndSettle();
        await tester.drag(carousel, const Offset(-400, 0));
        await tester.pumpAndSettle();
        expect(page(tester), 3);

        await tester.drag(carousel, const Offset(400, 0));
        await tester.pumpAndSettle();
        expect(page(tester), 2);
        expect(api.detailsPaths.length, 1, reason: 'swiping makes no calls');
      });

      testWidgets('error shows retry; retry loads the profile', (tester) async {
        final api = _FakeApiService()
          ..detailsError = const ApiException(
            'No internet connection. Please check your network.',
            type: ApiErrorType.noConnection,
          );
        await tapUser1(tester, api);
        await tester.pumpAndSettle();

        expect(find.text("Couldn't load this profile"), findsOneWidget);
        expect(
          find.text('No internet connection. Please check your network.'),
          findsOneWidget,
        );
        expect(find.text('Say hello'), findsOneWidget);
        expect(find.text('Call Me'), findsOneWidget);

        api.detailsError = null;
        final retry = find.byKey(const ValueKey('details-retry'));
        await tester.ensureVisible(retry);
        await tester.tap(retry);
        await tester.tap(retry, warnIfMissed: false);
        await tester.pumpAndSettle();
        expect(api.detailsPaths.length, 2, reason: 'double tap, one retry');
        expect(find.text('Details bio of user 1'), findsOneWidget);
        expect(find.text("Couldn't load this profile"), findsNothing);
      });
    });
  });

  testWidgets(
    'API failure shows error, restores button, retry skips the dialog',
    (tester) async {
      final h = await _openLogin(
        tester,
        error: const ApiException(
          'No internet connection. Please check your network.',
          type: ApiErrorType.noConnection,
        ),
      );
      await tester.tap(find.text('Quick Login'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Agree and continue'));
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();

      expect(
        find.text('No internet connection. Please check your network.'),
        findsOneWidget,
      );
      expect(find.text('Quick Login'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(TokenManager(h.prefs).hasToken, isFalse);
      expect(h.api.calls, 1);

      await tester.tap(find.text('Quick Login'));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(find.text(_agreeTitle), findsNothing);
      expect(find.text('Permissions needed'), findsNothing);
      expect(h.api.calls, 2);
    },
  );
}
