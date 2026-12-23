import 'package:dio/dio.dart';

import '../../data/repositories/auth_repository.dart';
import '../../data/repositories/call_repository.dart';
import '../../data/repositories/chat_repository.dart';
import '../../data/repositories/partner_repository.dart';
import '../../data/repositories/wallet_repository.dart';
import '../network/api_client.dart';
import '../network/api_config.dart';
import '../network/socket_service.dart';
import '../network/socket_transport.dart';
import '../services/agora_video_call_engine.dart';
import '../services/call_permissions.dart';
import '../services/media_picker.dart';
import '../services/sound_service.dart';
import '../services/video_call_engine.dart';
import '../storage/session_storage.dart';

/// Everything the app needs, built once at startup.
class AppDependencies {
  AppDependencies({
    required this.storage,
    required this.client,
    required this.mediaPicker,
    required this.socket,
    required this.callEngine,
    this.callPermissions = const CallPermissions(),
    this.sound = const PlatformSoundService(),
  }) : auth = AuthRepository.fromClient(client, storage),
       calls = CallRepository.fromSocket(socket, storage, client: client),
       partners = PartnerRepository.fromClient(client, storage),
       chats = ChatRepository.fromClient(client, socket),
       wallet = WalletRepository.fromClient(client, socket: socket);

  /// [dio], [socketTransport], [callEngine] and [callPermissions] let tests
  /// plug in fakes.
  static Future<AppDependencies> create({
    Dio? dio,
    MediaPicker? mediaPicker,
    bool? logRequests,
    SocketTransport? socketTransport,
    VideoCallEngine? callEngine,
    CallPermissions? callPermissions,
    SoundService? sound,
  }) async {
    final storage = await SessionStorage.create();
    return AppDependencies(
      storage: storage,
      client: logRequests == null
          ? ApiClient(storage: storage, dio: dio)
          : ApiClient(storage: storage, dio: dio, logRequests: logRequests),
      mediaPicker: mediaPicker ?? MediaPicker(),
      socket: SocketService(
        storage: storage,
        transport: socketTransport ?? SocketIoTransport(ApiConfig.socketUrl),
      ),
      callEngine:
          callEngine ?? AgoraVideoCallEngine(appId: ApiConfig.agoraAppId),
      callPermissions: callPermissions ?? const CallPermissions(),
      sound: sound ?? const PlatformSoundService(),
    );
  }

  final SessionStorage storage;
  final ApiClient client;
  final MediaPicker mediaPicker;

  /// The single realtime (Socket.IO) connection.
  final SocketService socket;

  /// The single video engine (Agora), used one call at a time.
  final VideoCallEngine callEngine;
  final CallPermissions callPermissions;
  final SoundService sound;
  final CallRepository calls;
  final AuthRepository auth;
  final PartnerRepository partners;
  final ChatRepository chats;
  final WalletRepository wallet;
}
