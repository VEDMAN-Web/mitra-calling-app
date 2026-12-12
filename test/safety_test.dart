import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mitra_partner_app/data/models/blocked_user.dart';
import 'package:mitra_partner_app/features/safety/bloc/blocked_users_bloc.dart';
import 'package:mitra_partner_app/features/safety/bloc/user_safety_bloc.dart';

import 'helpers/fake_api.dart';

const _asha = {
  'id': '66a2aaaaaaaaaaaaaaaaaaaa',
  'name': 'Asha',
  'avatarUrl': 'https://example.com/a.jpg',
  'blockedAt': '2026-11-02T10:00:00.000Z',
};

void main() {
  group('blocked users', () {
    test('loads the list from GET /partners/blocks', () async {
      final api = FakeApi();
      api.routes['GET /partners/blocks'] = (_) => const FakeReply({
        'blocks': [_asha],
      });
      final deps = await fakeDependencies(api);
      final bloc = BlockedUsersBloc(repository: deps.partners)
        ..add(const BlockedUsersStarted());
      final s = await bloc.stream.firstWhere(
        (s) => s.status != BlockedUsersStatus.loading,
      );
      expect(s.status, BlockedUsersStatus.ready);
      expect(s.users.single.name, 'Asha');
      expect(s.users.single.blockedAt, isNotNull);
      await bloc.close();
    });

    test('an empty list is ready, not an error', () async {
      final api = FakeApi();
      api.routes['GET /partners/blocks'] = (_) =>
          const FakeReply({'blocks': []});
      final deps = await fakeDependencies(api);
      final bloc = BlockedUsersBloc(repository: deps.partners)
        ..add(const BlockedUsersStarted());
      final s = await bloc.stream.firstWhere(
        (s) => s.status != BlockedUsersStatus.loading,
      );
      expect(s.status, BlockedUsersStatus.ready);
      expect(s.users, isEmpty);
      await bloc.close();
    });

    test('a failed load reports the server message', () async {
      final api = FakeApi();
      api.routes['GET /partners/blocks'] = (_) =>
          const FakeReply({'message': 'Boom'}, status: 400);
      final deps = await fakeDependencies(api);
      final bloc = BlockedUsersBloc(repository: deps.partners)
        ..add(const BlockedUsersStarted());
      final s = await bloc.stream.firstWhere(
        (s) => s.status != BlockedUsersStatus.loading,
      );
      expect(s.status, BlockedUsersStatus.failure);
      expect(s.error, 'Boom');
      await bloc.close();
    });

    test('unblock calls DELETE and removes the row', () async {
      final api = FakeApi();
      api.routes['GET /partners/blocks'] = (_) => const FakeReply({
        'blocks': [_asha],
      });
      api.routes['DELETE /partners/blocks/66a2aaaaaaaaaaaaaaaaaaaa'] = (_) =>
          const FakeReply({
            'userId': '66a2aaaaaaaaaaaaaaaaaaaa',
            'blocked': false,
          });
      final deps = await fakeDependencies(api);
      final bloc = BlockedUsersBloc(repository: deps.partners)
        ..add(const BlockedUsersStarted());
      await bloc.stream.firstWhere((s) => s.users.isNotEmpty);
      bloc.add(const BlockedUserUnblocked('66a2aaaaaaaaaaaaaaaaaaaa'));
      final s = await bloc.stream.firstWhere(
        (s) => s.users.isEmpty && s.busyUserId == null,
      );
      expect(s.notice, isNotNull);
      expect(api.paths('DELETE'), [
        '/partners/blocks/66a2aaaaaaaaaaaaaaaaaaaa',
      ]);
      await bloc.close();
    });

    test('a failed unblock keeps the row and says why', () async {
      final api = FakeApi();
      api.routes['GET /partners/blocks'] = (_) => const FakeReply({
        'blocks': [_asha],
      });
      api.routes['DELETE /partners/blocks/66a2aaaaaaaaaaaaaaaaaaaa'] = (_) =>
          const FakeReply({'message': 'Invalid user id'}, status: 400);
      final deps = await fakeDependencies(api);
      final bloc = BlockedUsersBloc(repository: deps.partners)
        ..add(const BlockedUsersStarted());
      await bloc.stream.firstWhere((s) => s.users.isNotEmpty);
      bloc.add(const BlockedUserUnblocked('66a2aaaaaaaaaaaaaaaaaaaa'));
      final s = await bloc.stream.firstWhere(
        (s) => s.noticeIsError && s.busyUserId == null,
      );
      expect(s.notice, 'Invalid user id');
      expect(s.users, hasLength(1));
      await bloc.close();
    });
  });

  group('report and block a user', () {
    test('report sends {userId, reason, note} as JSON', () async {
      final api = FakeApi();
      RequestOptions? seen;
      api.routes['POST /partners/reports'] = (r) {
        seen = r;
        return const FakeReply({
          'report': {'id': 'r1', 'status': 'open'},
        }, status: 201);
      };
      final deps = await fakeDependencies(api);
      final bloc = UserSafetyBloc(repository: deps.partners)
        ..add(
          const UserReported(
            userId: 'u1',
            reason: ReportReason.spam,
            note: ' too many msgs ',
          ),
        );
      final s = await bloc.stream.firstWhere((s) => !s.isSubmitting);
      expect(s.status, UserSafetyStatus.reported);
      expect(seen!.data, {
        'userId': 'u1',
        'reason': 'spam',
        'note': 'too many msgs',
      });
      await bloc.close();
    });

    test('an empty note is left out of the request', () async {
      final api = FakeApi();
      RequestOptions? seen;
      api.routes['POST /partners/reports'] = (r) {
        seen = r;
        return const FakeReply({'report': {}}, status: 201);
      };
      final deps = await fakeDependencies(api);
      final bloc = UserSafetyBloc(repository: deps.partners)
        ..add(const UserReported(userId: 'u1', reason: ReportReason.other));
      await bloc.stream.firstWhere((s) => !s.isSubmitting);
      expect((seen!.data as Map).containsKey('note'), isFalse);
      await bloc.close();
    });

    test('a rejected report shows the server message', () async {
      final api = FakeApi();
      api.routes['POST /partners/reports'] = (_) =>
          const FakeReply({'message': 'User not found'}, status: 404);
      final deps = await fakeDependencies(api);
      final bloc = UserSafetyBloc(repository: deps.partners)
        ..add(const UserReported(userId: 'u1', reason: ReportReason.abusive));
      final s = await bloc.stream.firstWhere((s) => !s.isSubmitting);
      expect(s.status, UserSafetyStatus.failure);
      expect(s.error, 'User not found');
      await bloc.close();
    });

    test('block posts to /partners/blocks/{userId}', () async {
      final api = FakeApi();
      api.routes['POST /partners/blocks/u1'] = (_) =>
          const FakeReply({'userId': 'u1', 'blocked': true});
      final deps = await fakeDependencies(api);
      final bloc = UserSafetyBloc(repository: deps.partners)
        ..add(const UserBlocked('u1'));
      final s = await bloc.stream.firstWhere((s) => !s.isSubmitting);
      expect(s.status, UserSafetyStatus.blocked);
      expect(api.paths('POST'), contains('/partners/blocks/u1'));
      await bloc.close();
    });
  });
}
