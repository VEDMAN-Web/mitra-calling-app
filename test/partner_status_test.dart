import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mitra_user_app/core/network/api_exception.dart';
import 'package:mitra_user_app/core/network/chat_socket_service.dart';
import 'package:mitra_user_app/core/network/token_manager.dart';
import 'package:mitra_user_app/data/models/discover_response.dart';
import 'package:mitra_user_app/data/models/favorites_response.dart';
import 'package:mitra_user_app/data/models/partner_details_response.dart';
import 'package:mitra_user_app/data/models/profile_model.dart';
import 'package:mitra_user_app/data/repositories/discover_repository.dart';
import 'package:mitra_user_app/features/discover/bloc/discover_bloc.dart';
import 'package:mitra_user_app/features/favorites/bloc/favorites_bloc.dart';
import 'package:mitra_user_app/features/profile_details/bloc/profile_details_bloc.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Transport implements ChatSocketTransport {
  final Map<String, List<void Function(dynamic)>> handlers = {};
  bool _connected = false;

  @override
  bool get connected => _connected;

  @override
  void on(String event, void Function(dynamic data) handler) =>
      (handlers[event] ??= []).add(handler);

  @override
  void emitWithAck(String event, Object data, void Function(dynamic) ack) {}

  @override
  void connect() {}

  @override
  void dispose() {}

  void server(String event, [Object? data]) {
    if (event == 'connect') _connected = true;
    if (event == 'disconnect') _connected = false;
    for (final h in [...?handlers[event]]) {
      h(data);
    }
  }
}

ProfileModel _p(String id, {required bool online}) =>
    ProfileModel(id: id, name: 'P$id', isOnline: online);

/// The Discover / favorites / details APIs, answering with [profiles].
class _Repo extends Fake implements DiscoverRepository {
  _Repo(this.status, this.reconnects);

  final StreamController<PartnerStatusChange> status;
  final StreamController<void> reconnects;

  List<ProfileModel> profiles = [_p('a', online: false), _p('b', online: true)];
  ApiException? error;
  int listCalls = 0;
  int detailCalls = 0;

  @override
  Stream<PartnerStatusChange> get partnerStatusChanges => status.stream;

  @override
  Stream<void> get reconnected => reconnects.stream;

  @override
  Future<DiscoverResponse> getProfiles({
    int? page,
    int limit = 10,
    bool? isVip,
  }) async {
    listCalls++;
    final e = error;
    if (e != null) throw e;
    return DiscoverResponse(limit: limit, profiles: profiles, hasMore: false);
  }

  @override
  Future<FavoritesResponse> getFavorites({int? page, int limit = 10}) async {
    listCalls++;
    final e = error;
    if (e != null) throw e;
    return FavoritesResponse(page: 1, limit: limit, profiles: profiles);
  }

  @override
  Future<PartnerDetailsResponse> getPartnerDetails(String partnerId) async {
    detailCalls++;
    final e = error;
    if (e != null) throw e;
    return PartnerDetailsResponse(
      profile: profiles.firstWhere((p) => p.id == partnerId),
    );
  }
}

PartnerStatusChange _change(String id, bool online) =>
    PartnerStatusChange(partnerId: id, isOnline: online);

Future<void> _settle() async {
  for (var i = 0; i < 5; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  group('isOnline from the API', () {
    test('true and false are read; missing means offline', () {
      expect(
        ProfileModel.fromJson({'id': 'a', 'name': 'A', 'isOnline': true})
            .isOnline,
        isTrue,
      );
      expect(
        ProfileModel.fromJson({'id': 'a', 'name': 'A', 'isOnline': false})
            .isOnline,
        isFalse,
      );
      expect(ProfileModel.fromJson({'id': 'a', 'name': 'A'}).isOnline, isFalse);
    });
  });

  group('socket: partner:status_changed', () {
    late _Transport transport;
    late ChatSocketService service;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      final tokens = TokenManager(await SharedPreferences.getInstance());
      await tokens.saveSession(token: 'jwt', userId: 'u1', isGuest: false);
      transport = _Transport();
      service = ChatSocketService(
        tokenManager: tokens,
        url: 'https://host',
        transportFactory: (_, _) => transport,
      )..connect();
      transport.server('connect');
    });

    tearDown(() => service.dispose());

    test('online / offline events are parsed and delivered once', () async {
      final got = <PartnerStatusChange>[];
      final sub = service.partnerStatus.listen(got.add);
      transport.server('partner:status_changed', {
        'partnerId': 'p1',
        'status': 'online',
        'timestamp': '2026-12-02T10:30:00.000Z',
      });
      transport.server('partner:status_changed', {
        'partnerId': 'p1',
        'status': 'offline',
        'timestamp': '2026-12-02T10:31:00.000Z',
      });
      await _settle();
      expect(got.map((c) => (c.partnerId, c.isOnline)), [
        ('p1', true),
        ('p1', false),
      ]);
      expect(got.first.timestamp, DateTime.utc(2026, 12, 2, 10, 30));
      // Registered once for the connection.
      expect(transport.handlers['partner:status_changed'], hasLength(1));
      await sub.cancel();
    });

    test('unusable payloads are ignored', () async {
      final got = <PartnerStatusChange>[];
      final sub = service.partnerStatus.listen(got.add);
      transport.server('partner:status_changed', {'status': 'online'});
      transport.server('partner:status_changed', {
        'partnerId': 'p1',
        'status': 'busy',
      });
      transport.server('partner:status_changed', 'nope');
      await _settle();
      expect(got, isEmpty);
      await sub.cancel();
    });
  });

  group('Discover lists (Exclusive and VIP)', () {
    late StreamController<PartnerStatusChange> status;
    late StreamController<void> reconnects;
    late _Repo repo;

    setUp(() {
      status = StreamController<PartnerStatusChange>.broadcast();
      reconnects = StreamController<void>.broadcast();
      repo = _Repo(status, reconnects);
    });

    tearDown(() async {
      await status.close();
      await reconnects.close();
    });

    Future<DiscoverBloc> loaded({bool vip = false}) async {
      final bloc = vip
          ? VipDiscoverBloc(
              repository: repo,
              statusChanges: repo.partnerStatusChanges,
              reconnected: repo.reconnected,
            )
          : DiscoverBloc(
              repository: repo,
              statusChanges: repo.partnerStatusChanges,
              reconnected: repo.reconnected,
            );
      bloc.add(const DiscoverLoaded());
      await _settle();
      return bloc;
    }

    test('API isOnline true / false shows as loaded', () async {
      final bloc = await loaded();
      expect(bloc.state.profiles.map((p) => p.isOnline), [false, true]);
      await bloc.close();
    });

    test('a status event flips that card only, live', () async {
      final bloc = await loaded();
      status.add(_change('a', true));
      await _settle();
      expect(bloc.state.profiles.map((p) => p.isOnline), [true, true]);
      status.add(_change('b', false));
      await _settle();
      expect(bloc.state.profiles.map((p) => p.isOnline), [true, false]);
      await bloc.close();
    });

    test('unknown partner / same status: no new state', () async {
      final bloc = await loaded();
      final states = <DiscoverState>[];
      final sub = bloc.stream.listen(states.add);
      status.add(_change('zzz', true));
      status.add(_change('a', false)); // already offline
      await _settle();
      expect(states, isEmpty);
      await sub.cancel();
      await bloc.close();
    });

    test('VIP list updates the same way', () async {
      final bloc = await loaded(vip: true);
      status.add(_change('a', true));
      await _settle();
      expect(bloc.state.profiles.first.isOnline, isTrue);
      await bloc.close();
    });

    test('refreshing Discover brings the API status (it wins)', () async {
      final bloc = await loaded();
      status.add(_change('a', true));
      await _settle();
      expect(bloc.state.profiles.first.isOnline, isTrue);
      // The server now says: a offline, b offline.
      repo.profiles = [_p('a', online: false), _p('b', online: false)];
      bloc.add(const DiscoverRefreshed());
      await _settle();
      expect(bloc.state.profiles.map((p) => p.isOnline), [false, false]);
      await bloc.close();
    });

    test(
      'a reconnect reads the list again (no replay of missed events)',
      () async {
        final bloc = await loaded();
        expect(repo.listCalls, 1);
        repo.profiles = [_p('a', online: true), _p('b', online: false)];
        reconnects.add(null);
        await _settle();
        expect(repo.listCalls, 2);
        expect(bloc.state.profiles.map((p) => p.isOnline), [true, false]);
        await bloc.close();
      },
    );

    test('API failure on that re-read keeps the list and statuses', () async {
      final bloc = await loaded();
      status.add(_change('a', true));
      await _settle();
      repo.error = const ApiException(
        'No internet connection.',
        type: ApiErrorType.noConnection,
      );
      reconnects.add(null);
      await _settle();
      expect(bloc.state.status, DiscoverStatus.success);
      expect(bloc.state.profiles.map((p) => p.isOnline), [true, true]);
      await bloc.close();
    });

    test('no reconnect read before the first list loaded', () async {
      final bloc = DiscoverBloc(
        repository: repo,
        reconnected: repo.reconnected,
      );
      reconnects.add(null);
      await _settle();
      expect(repo.listCalls, 0);
      await bloc.close();
    });

    test('closing the list cancels its listeners', () async {
      final bloc = await loaded();
      await bloc.close();
      expect(status.hasListener, isFalse);
      expect(reconnects.hasListener, isFalse);
    });
  });

  group('Favorites', () {
    test('status events and a refresh update the favorites list', () async {
      final status = StreamController<PartnerStatusChange>.broadcast();
      final reconnects = StreamController<void>.broadcast();
      final repo = _Repo(status, reconnects);
      final bloc = FavoritesBloc(
        repository: repo,
        statusChanges: repo.partnerStatusChanges,
        reconnected: repo.reconnected,
      )..add(const FavoritesLoaded());
      await _settle();
      expect(bloc.state.profiles.map((p) => p.isOnline), [false, true]);
      status.add(_change('a', true));
      await _settle();
      expect(bloc.state.profiles.map((p) => p.isOnline), [true, true]);
      await bloc.close();
      await status.close();
      await reconnects.close();
    });
  });

  group('Partner Profile Details', () {
    test('shows the status it opened with and follows live changes', () async {
      final status = StreamController<PartnerStatusChange>.broadcast();
      final reconnects = StreamController<void>.broadcast();
      final repo = _Repo(status, reconnects);
      final bloc = ProfileDetailsBloc(
        // The Discover card said offline when it was tapped.
        profile: _p('a', online: false),
        repository: repo,
        statusChanges: repo.partnerStatusChanges,
        reconnected: repo.reconnected,
      );
      expect(bloc.state.profile.isOnline, isFalse);
      bloc.add(const ProfileDetailsRequested());
      await _settle();
      expect(bloc.state.isLoaded, isTrue);
      expect(bloc.state.profile.isOnline, isFalse, reason: 'API says offline');

      status.add(_change('b', true)); // another partner: ignored
      await _settle();
      expect(bloc.state.profile.isOnline, isFalse);
      status.add(_change('a', true));
      await _settle();
      expect(bloc.state.profile.isOnline, isTrue);

      // After a reconnect the status is read again from the API.
      repo.profiles = [_p('a', online: false), _p('b', online: true)];
      reconnects.add(null);
      await _settle();
      expect(repo.detailCalls, 2);
      expect(bloc.state.profile.isOnline, isFalse);

      // A failed re-read keeps what is shown.
      repo.error = const ApiException('Server error');
      status.add(_change('a', true));
      await _settle();
      reconnects.add(null);
      await _settle();
      expect(bloc.state.profile.isOnline, isTrue);
      await bloc.close();
      await status.close();
      await reconnects.close();
    });
  });
}
