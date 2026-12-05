import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mitra_user_app/core/network/chat_socket_service.dart';
import 'package:mitra_user_app/core/network/api_response.dart';
import 'package:mitra_user_app/core/network/api_service.dart';
import 'package:mitra_user_app/data/models/chat_message.dart';
import 'package:mitra_user_app/data/models/chat_preview.dart';
import 'package:mitra_user_app/data/models/profile_model.dart';
import 'package:mitra_user_app/data/repositories/chat_repository.dart';
import 'package:mitra_user_app/features/chat_details/bloc/chat_details_bloc.dart';
import 'package:mitra_user_app/features/home/home_actions.dart';

/// `GET /api/chats` with [total] conversations, partner ids `p0`, `p1`...
class _ChatsApi extends Fake implements ApiService {
  _ChatsApi(this.total);

  final int total;
  final List<Map<String, dynamic>?> queries = [];

  @override
  Future<ApiResponse<dynamic>> get(
    String path, {
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
  }) async {
    queries.add(queryParameters);
    final page = queryParameters!['page'] as int;
    final limit = queryParameters['limit'] as int;
    final start = (page - 1) * limit;
    return ApiResponse(
      statusCode: 200,
      data: {
        'conversations': [
          for (var i = start; i < total && i < start + limit; i++)
            {
              'id': 'conv$i',
              'other': {'id': 'p$i', 'name': 'Partner $i'},
            },
        ],
      },
    );
  }
}

class _MessagesRepo extends Fake implements ChatRepository {
  @override
  Stream<IncomingChatMessage> get incomingMessages => const Stream.empty();

  @override
  Stream<void> get reconnected => const Stream.empty();

  @override
  bool get isLiveConnected => true;

  int calls = 0;

  @override
  Future<ChatMessagesResponse> getMessages(
    String conversationId, {
    int page = 1,
    int limit = 30,
  }) async {
    calls++;
    throw StateError('not expected');
  }
}

void main() {
  group('HomeActions', () {
    const partner = ProfileModel(id: 'p1', name: 'Aanya');

    test('Call runs Home\'s Discover call flow with that partner', () {
      final actions = HomeActions();
      expect(actions.startCall(partner), isFalse, reason: 'no Home yet');
      final calls = <ProfileModel>[];
      final home = Object();
      actions.attach(
        home,
        startCall: calls.add,
        loadedChats: () => const [
          ChatPreview(
            id: 'c1',
            name: 'Aanya',
            message: '',
            time: '',
            avatar: '',
            partnerId: 'p1',
          ),
        ],
        partnerBlocked: (_) {},
      );
      expect(actions.startCall(partner), isTrue);
      expect(calls, [partner]);
      expect(actions.loadedChats.single.id, 'c1');
    });

    test('an old Home closing does not disconnect the new one', () {
      final actions = HomeActions();
      final oldHome = Object();
      final newHome = Object();
      actions.attach(
        oldHome,
        startCall: (_) {},
        loadedChats: () => const [],
        partnerBlocked: (_) {},
      );
      actions.attach(
        newHome,
        startCall: (_) {},
        loadedChats: () => const [],
        partnerBlocked: (_) {},
      );
      actions.detach(oldHome);
      expect(actions.startCall(partner), isTrue);
      actions.detach(newHome);
      expect(actions.startCall(partner), isFalse);
    });

    test(
      'partnerBlocked runs Home\'s partner-blocked handling; nothing when '
      'Home is not open',
      () {
        final actions = HomeActions();
        actions.partnerBlocked('p1'); // no Home yet: does nothing, no throw
        final blocked = <String>[];
        final home = Object();
        actions.attach(
          home,
          startCall: (_) {},
          loadedChats: () => const [],
          partnerBlocked: blocked.add,
        );
        actions.partnerBlocked('p1');
        expect(blocked, ['p1']);
        actions.detach(home);
        actions.partnerBlocked('p1');
        expect(blocked, ['p1'], reason: 'Home closed: no more calls through it');
      },
    );
  });

  group('findChatWithPartner', () {
    test('finds the conversation id on a later page', () async {
      final api = _ChatsApi(120);
      final chat = await ChatRepository(apiService: api)
          .findChatWithPartner('p75');
      expect(chat?.id, 'conv75');
      expect(chat?.partnerId, 'p75');
      expect(api.queries.map((q) => q!['page']), [1, 2]);
    });

    test('no conversation yet: null, stops at the last page', () async {
      final api = _ChatsApi(60);
      final chat = await ChatRepository(apiService: api)
          .findChatWithPartner('nobody');
      expect(chat, isNull);
      expect(api.queries, hasLength(2));
    });
  });

  test(
    'Chat Details without a conversation: empty chat, no API call',
    () async {
      final repo = _MessagesRepo();
      final bloc = ChatDetailsBloc(repository: repo, conversationId: '')
        ..add(const ChatDetailsLoaded());
      await Future<void>.delayed(Duration.zero);
      expect(bloc.state.status, ChatDetailsStatus.success);
      expect(bloc.state.messages, isEmpty);
      expect(bloc.state.hasMore, isFalse);
      expect(repo.calls, 0);
      await bloc.close();
    },
  );
}
