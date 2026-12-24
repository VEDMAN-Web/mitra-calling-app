import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:mitra_partner_app/core/config/app_dependencies.dart';
import 'package:mitra_partner_app/core/services/media_picker.dart';
import 'package:mitra_partner_app/core/services/sound_service.dart';
import 'package:mitra_partner_app/core/storage/session_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_call_engine.dart';
import 'fake_socket.dart';

/// A canned HTTP reply.
class FakeReply {
  const FakeReply(this.body, {this.status = 200});
  final Object? body;
  final int status;
}

typedef FakeHandler = FakeReply Function(RequestOptions request);

/// In-memory partner backend for widget tests. Routes are keyed by
/// `'METHOD /path'` (no query string).
class FakeApi implements HttpClientAdapter {
  FakeApi() {
    routes.addAll(_defaultRoutes());
  }

  final Map<String, FakeHandler> routes = {};
  final List<RequestOptions> requests = [];

  /// How long the server takes to answer, to test in-flight states.
  Duration responseDelay = Duration.zero;

  /// Mutable partner returned by `/partners/me` and login.
  Map<String, dynamic> partner = {
    // A real-looking Mongo id: the Agora uid is its last 8 hex digits.
    '_id': '665f1c2ab3e4d5f6a7b8c9d0',
    'partnerCode': 'PRT48219',
    'name': 'Riya',
    'age': 24,
    'languages': ['Hindi', 'English'],
    'bio': 'Friendly, calm and active every evening ✨',
    'isOnline': false,
    'verificationStatus': 'approved',
  };

  bool isOnline = false;

  /// What `GET /partners/me` reports as the preview clip's encoding
  /// status; null until a preview video is uploaded.
  String? previewVideoStatus;

  /// When true (the default), a `GET /partners/me` poll that finds
  /// `previewVideoStatus` still `PROCESSING` resolves it to `READY` on
  /// the spot — standing in for a short clip that finishes encoding
  /// almost immediately, so most tests never need to wait out a real
  /// poll interval. Set to false to test `FAILED` or a stuck/timed-out
  /// `PROCESSING` state.
  bool autoResolvePreviewVideo = true;

  List<String> paths(String method) => [
    for (final r in requests)
      if (r.method == method) r.path,
  ];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    if (responseDelay > Duration.zero) {
      await Future<void>.delayed(responseDelay);
    }
    // Drain multipart bodies so uploads complete.
    if (requestStream != null) await requestStream.drain<void>();
    final handler = routes['${options.method} ${options.path}'];
    final reply = handler == null
        ? const FakeReply({'message': 'Not found'}, status: 404)
        : handler(options);
    return ResponseBody.fromString(
      jsonEncode(reply.body),
      reply.status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}

  Map<String, FakeHandler> _defaultRoutes() => {
    'POST /partners/auth/email/otp/request': (_) =>
        const FakeReply({'message': 'OTP generated'}),
    'POST /partners/auth/email/otp/resend': (_) =>
        const FakeReply({'message': 'OTP resent'}),
    'POST /partners/auth/email/otp/verify': (r) {
      final otp = (r.data as Map)['otp'];
      if (otp != '123456') {
        return const FakeReply({
          'message': 'Invalid or expired OTP',
        }, status: 400);
      }
      return FakeReply({
        'token': 'test-token',
        'partner': partner,
        'isNewPartner': true,
      });
    },
    'GET /partners/me': (_) {
      if (autoResolvePreviewVideo && previewVideoStatus == 'PROCESSING') {
        previewVideoStatus = 'READY';
      }
      return FakeReply({
        'partner': partner,
        'onlineSecondsToday': 5760,
        'previewVideoStatus': previewVideoStatus,
      });
    },
    'PATCH /partners/me': (r) {
      if (r.data is Map) partner = {...partner, ...(r.data as Map)};
      return FakeReply({'partner': partner});
    },
    'POST /partners/me/preview-video': (_) {
      previewVideoStatus = 'PROCESSING';
      return const FakeReply({
        'message': 'Preview video uploaded',
        'previewVideoStatus': 'PROCESSING',
      }, status: 201);
    },
    'POST /partners/me/videos': (_) =>
        const FakeReply({'message': 'Videos uploaded'}, status: 201),
    'POST /partners/me/assets': (_) =>
        const FakeReply({'message': 'Gallery uploaded'}, status: 201),
    'POST /partners/verification': (_) {
      partner = {...partner, 'verificationStatus': 'in_review'};
      return FakeReply({'partner': partner}, status: 201);
    },
    'POST /partners/availability': (r) {
      isOnline = (r.data as Map)['isOnline'] as bool;
      return FakeReply({'isOnline': isOnline});
    },
    'POST /partners/auth/logout': (_) =>
        const FakeReply({'message': 'Logged out successfully'}),
    'GET /partners/dashboard': (_) => FakeReply({
      'isOnline': isOnline,
      'fixedPayToday': 500,
      'giftBonusToday': 400,
      'totalPayoutToday': 900,
      'callsCompleted': 12,
      'totalTalkSeconds': 5760,
      'avgCallDurationSeconds': 480,
      'onlineSecondsToday': 7200,
    }),
    'GET /partners/payout': (_) => const FakeReply({
      'date': '2026-11-22',
      'fixedPay': 500,
      'giftBonus': 400,
      'totalPayout': 900,
      'callsCompleted': 12,
      'totalTalkSeconds': 5760,
      'avgCallDurationSeconds': 480,
      'availablePaise': 125000,
      'pendingPaise': 50000,
    }),
    'GET /partners/gifts/summary': (_) => const FakeReply({
      'date': '2026-11-22',
      'giftsCount': 9,
      'giftDiamondsTotal': 800,
      'bonusTotalInr': 400,
    }),
    'GET /partners/gifts': (_) => const FakeReply({
      'page': 1,
      'limit': 20,
      'transactions': [
        {
          'id': 'g1',
          'giftId': 'rose',
          'label': 'Rose Gift',
          'emoji': '🌹',
          'valueDiamonds': 100,
          'bonusInr': 50,
          'from': {'id': 'u1', 'name': 'Rahul'},
          'createdAt': '2026-11-22T17:11:00.000Z',
        },
      ],
    }),
    'GET /partners/chats': (_) => const FakeReply({
      'page': 1,
      'limit': 10,
      'total': 2,
      'maxImageMb': 3,
      'conversations': [
        {
          '_id': 'c1',
          'user': {'_id': 'u1', 'name': 'Rahul', 'isOnline': true},
          'lastMessage': {'text': 'Are you free for a video call?'},
          'unreadCount': 1,
          'isCallRequest': true,
        },
        {
          '_id': 'c2',
          'user': {'_id': 'u2', 'name': 'Karan'},
          'lastMessage': {'text': 'You free tonight?'},
          'unreadCount': 0,
        },
      ],
    }),
    'GET /partners/chats/c1/messages': (_) => const FakeReply({
      'page': 1,
      'limit': 50,
      'messages': [
        {
          '_id': 'm1',
          'senderRole': 'user',
          'text': 'Hi 😊',
          'createdAt': '2026-11-22T16:54:00.000Z',
        },
        {
          '_id': 'm2',
          'senderRole': 'partner',
          'text': 'Yes, I’m free now 🙂',
          'createdAt': '2026-11-22T16:56:00.000Z',
        },
      ],
    }),
    'GET /partners/calls/emojis': (_) =>
        const FakeReply({'emojis': <Map<String, dynamic>>[]}),
    'GET /partners/users': (_) => const FakeReply({
      'page': 1,
      'limit': 20,
      'users': [
        {'_id': 'u1', 'name': 'Rahul'},
        {'_id': 'u2', 'name': 'Karan'},
      ],
    }),
    'GET /partners/calls/history': (_) => const FakeReply({
      'page': 1,
      'limit': 20,
      'calls': [
        {
          '_id': 'call1',
          'callerId': {'_id': 'u1', 'name': 'Rahul'},
          'status': 'completed',
          'durationSeconds': 325,
          'requestedAt': '2026-11-22T16:00:00.000Z',
        },
      ],
    }),
    'GET /partners/wallet': (_) => const FakeReply({
      'availablePaise': 125000,
      'pendingPaise': 50000,
      'earnedTodayPaise': 90000,
      'canWithdraw': true,
    }),
    'GET /partners/wallet/transactions': (_) => const FakeReply({
      'page': 1,
      'limit': 20,
      'transactions': [
        {
          '_id': 't1',
          'type': 'gift_bonus',
          'amountPaise': 5000,
          'createdAt': '2026-11-22T17:11:00.000Z',
        },
      ],
    }),
    'GET /partners/payout-account': (_) => const FakeReply({'account': null}),
    'PUT /partners/payout-account': (r) => FakeReply({
      'account': {...(r.data as Map), 'status': 'approved'},
    }),
    'GET /partners/withdrawals': (_) =>
        const FakeReply({'page': 1, 'limit': 20, 'requests': []}),
    'POST /partners/withdrawals': (r) => FakeReply({
      '_id': 'w1',
      'amountPaise': (r.data as Map)['amountPaise'],
      'status': 'requested',
      'payoutMode': 'manual',
      'payTo': {'method': 'upi', 'maskedTo': 'UPI ••••axis'},
      'requestedAt': '2026-12-17T08:00:00Z',
    }, status: 201),
  };
}

/// Returns a real temp file instead of opening the camera or gallery.
class FakeMediaPicker extends MediaPicker {
  FakeMediaPicker(this.path);
  final String path;

  @override
  Future<String?> pickImage({
    bool fromCamera = false,
    bool frontCamera = false,
  }) async => path;

  @override
  Future<String?> pickVideo() async => path;

  @override
  Future<List<String>> pickMultiImage({int? limit}) async =>
      List.filled(limit ?? 1, path);
}

/// Builds app dependencies backed by [api]; [token] starts signed in.
Future<AppDependencies> fakeDependencies(
  FakeApi api, {
  String? token = 'test-token',
  String imagePath = '',
  FakeSocketTransport? socket,
  FakeVideoCallEngine? callEngine,
  FakeCallPermissions? callPermissions,
  SoundService? sound,
  bool homeTourSeen = true,
}) async {
  final partnerId = '${api.partner['_id'] ?? ''}';
  SharedPreferences.setMockInitialValues({
    'auth_token': ?token,
    if (homeTourSeen) SessionStorage.homeTourKey(partnerId): true,
    if (homeTourSeen) SessionStorage.homeTourKey(null): true,
  });
  return AppDependencies.create(
    dio: Dio()..httpClientAdapter = api,
    mediaPicker: FakeMediaPicker(imagePath),
    logRequests: false,
    socketTransport: socket ?? FakeSocketTransport(),
    callEngine: callEngine ?? FakeVideoCallEngine(),
    callPermissions: callPermissions ?? FakeCallPermissions(),
    sound: sound ?? FakeSoundService(),
  );
}

/// A small file to stand in for picked photos.
File createTempImage() {
  final dir = Directory.systemTemp.createTempSync('mitra_test');
  return File('${dir.path}/photo.jpg')..writeAsBytesSync(List.filled(64, 1));
}
