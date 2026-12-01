import 'package:dio/dio.dart';

import '../../data/repositories/auth_repository.dart';
import '../../data/repositories/chat_repository.dart';
import '../../data/repositories/partner_repository.dart';
import '../../data/repositories/wallet_repository.dart';
import '../network/api_client.dart';
import '../network/api_config.dart';
import '../network/socket_service.dart';
import '../network/socket_transport.dart';
import '../services/media_picker.dart';
import '../storage/session_storage.dart';

/// Everything the app needs, built once at startup.
class AppDependencies {
  AppDependencies({
    required this.storage,
    required this.client,
    required this.mediaPicker,
    required this.socket,
  }) : auth = AuthRepository.fromClient(client, storage),
       partners = PartnerRepository.fromClient(client, storage),
       chats = ChatRepository.fromClient(client, socket),
       wallet = WalletRepository.fromClient(client);

  /// [dio] and [socketTransport] let tests plug in fakes.
  static Future<AppDependencies> create({
    Dio? dio,
    MediaPicker? mediaPicker,
    bool? logRequests,
    SocketTransport? socketTransport,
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
    );
  }

  final SessionStorage storage;
  final ApiClient client;
  final MediaPicker mediaPicker;

  /// The single realtime (Socket.IO) connection.
  final SocketService socket;
  final AuthRepository auth;
  final PartnerRepository partners;
  final ChatRepository chats;
  final WalletRepository wallet;
}
