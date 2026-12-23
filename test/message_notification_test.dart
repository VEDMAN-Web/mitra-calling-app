import 'dart:async';
import 'dart:math';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mitra_user_app/core/notifications/message_notification_service.dart';
import 'package:mitra_user_app/core/network/api_exception.dart';
import 'package:mitra_user_app/data/models/profile_model.dart';
import 'package:mitra_user_app/data/repositories/chat_repository.dart';
import 'package:mitra_user_app/features/message_notification/bloc/message_notification_bloc.dart';

/// Records what would be handed to the device's notification scheduler.
class _FakeScheduler implements BackgroundMessageScheduler {
  final List<List<FakeMessage>> batches = [];
  final List<Duration> intervals = [];
  int cancels = 0;

  /// What [schedule] reports (false: notifications not allowed).
  bool allowed = true;

  /// Batches scheduled and not cancelled since.
  int get pending => _pending;
  int _pending = 0;

  @override
  Future<bool> schedule(List<FakeMessage> messages, Duration interval) async {
    batches.add(messages);
    intervals.add(interval);
    _pending = 1;
    return allowed;
  }

  @override
  Future<void> cancel() async {
    cancels++;
    _pending = 0;
  }
}

/// Records `POST /api/chats/message` requests: (partnerId, message).
class _FakeChats extends Fake implements ChatRepository {
  final List<(String, String)> sent = [];
  List<String> quickMessages = MessageNotificationBloc.messages;
  bool fails = false;
  bool quickMessagesFail = false;

  @override
  Future<List<String>> getQuickMessages() async {
    if (quickMessagesFail) throw const ApiException('Server error.');
    return quickMessages;
  }

  @override
  Future<void> sendPartnerMessage({
    required String partnerId,
    required String message,
  }) async {
    sent.add((partnerId, message));
    if (fails) throw const ApiException('Server error.');
  }
}

void main() {
  const partners = [
    ProfileModel(id: 'a', name: 'Aanya'),
    ProfileModel(id: 'b', name: 'Bela'),
    ProfileModel(id: 'c', name: 'Chhavi'),
    ProfileModel(id: 'v', name: 'Vip', isVip: true),
  ];

  late MessageNotificationBloc bloc;
  late List<MessageNotificationState> shown;
  late _FakeScheduler scheduler;
  late _FakeChats chats;
  var callOn = false;
  var list = partners;

  void run(void Function(FakeAsync async) body) {
    fakeAsync((async) {
      callOn = false;
      list = partners;
      shown = [];
      scheduler = _FakeScheduler();
      chats = _FakeChats();
      bloc = MessageNotificationBloc(
        partners: () => list,
        isCallActive: () => callOn,
        background: scheduler,
        chats: chats,
        random: Random(3),
        now: async.getClock(DateTime(2026)).now,
      );
      bloc.stream.listen(shown.add);
      bloc.add(const MessageNotificationsStarted());
      async.flushMicrotasks();
      body(async);
      bloc.close();
      async.flushMicrotasks();
    });
  }

  void tick(FakeAsync async, int seconds) {
    async.elapse(Duration(seconds: seconds));
    async.flushMicrotasks();
  }

  void call(FakeAsync async, bool active) {
    callOn = active;
    bloc.add(MessageNotificationsCallChanged(active: active));
    async.flushMicrotasks();
  }

  test('one notification every 60 s, from an Exclusive partner, with one '
      'of the Hindi messages; start is idempotent', () {
    run((async) {
      bloc.add(const MessageNotificationsStarted()); // no 2nd timer
      async.flushMicrotasks();
      tick(async, 1799);
      expect(shown, isEmpty);
      tick(async, 1);
      expect(shown, hasLength(1));
      tick(async, 1800);
      tick(async, 1800);
      expect(shown, hasLength(3));
      for (final s in shown) {
        expect(s.partner!.isVip, isFalse);
        expect(MessageNotificationBloc.messages, contains(s.message));
      }
      expect(shown.map((s) => s.notice), [1, 2, 3]);
    });
  });

  test('partner and message never repeat back to back', () {
    run((async) {
      for (var i = 0; i < 12; i++) {
        tick(async, 1800);
      }
      expect(shown, hasLength(12));
      for (var i = 1; i < shown.length; i++) {
        expect(shown[i].partner!.id, isNot(shown[i - 1].partner!.id));
        expect(shown[i].message, isNot(shown[i - 1].message));
      }
      expect(shown.map((s) => s.partner!.id).toSet().length, greaterThan(1));
    });
  });

  test('no notification during a call; a fresh 1 h once it ends', () {
    run((async) {
      tick(async, 5);
      call(async, true); // a call rings
      tick(async, 20);
      expect(shown, isEmpty);
      call(async, false); // call over: 1 h from now
      tick(async, 1799);
      expect(shown, isEmpty);
      tick(async, 1);
      expect(shown, hasLength(1));
      // Repeated "no call" changes never add a second timer.
      call(async, false);
      call(async, false);
      tick(async, 1800);
      expect(shown, hasLength(2));
    });
  });

  test('due while a call is on (no change seen yet): skipped', () {
    run((async) {
      callOn = true;
      tick(async, 1800);
      expect(shown, isEmpty);
      tick(async, 20);
      expect(shown, isEmpty);
      call(async, false);
      tick(async, 1800);
      expect(shown, hasLength(1));
    });
  });

  test('no Exclusive partner loaded yet: nothing, tried again later', () {
    run((async) {
      list = const [ProfileModel(id: 'v', name: 'Vip', isVip: true)];
      tick(async, 1800);
      expect(shown, isEmpty);
      list = partners;
      tick(async, 1800);
      expect(shown, hasLength(1));
    });
  });

  group('background', () {
    void background(FakeAsync async) {
      bloc.add(const MessageNotificationsAppBackgrounded());
      async.flushMicrotasks();
    }

    void resume(FakeAsync async) {
      bloc.add(const MessageNotificationsAppResumed());
      async.flushMicrotasks();
    }

    test('leftovers of an earlier run are cleared when Home opens', () {
      run((async) {
        expect(scheduler.cancels, 1);
        expect(scheduler.batches, isEmpty);
      });
    });

    test('backgrounded: the next messages, 60 s apart, go to the device '
        'scheduler; no in-app notice meanwhile', () {
      run((async) {
        tick(async, 5);
        background(async);
        background(async); // repeated lifecycle event: one batch only
        expect(scheduler.batches, hasLength(1));
        expect(scheduler.intervals.single, const Duration(minutes: 30));
        final batch = scheduler.batches.single;
        expect(batch, hasLength(MessageNotificationBloc.backgroundBatch));
        for (var i = 0; i < batch.length; i++) {
          expect(batch[i].partner.isVip, isFalse);
          expect(MessageNotificationBloc.messages, contains(batch[i].message));
          if (i > 0) {
            expect(batch[i].partner.id, isNot(batch[i - 1].partner.id));
            expect(batch[i].message, isNot(batch[i - 1].message));
          }
        }
        tick(async, 180);
        expect(shown, isEmpty, reason: 'the in-app timer is stopped');
      });
    });

    test('resumed: pending background messages are cancelled and the '
        'in-app 60 s start again', () {
      run((async) {
        background(async);
        final cancelsBefore = scheduler.cancels;
        resume(async);
        resume(async); // repeated: nothing more
        expect(scheduler.cancels, cancelsBefore + 1);
        expect(scheduler.pending, 0);
        tick(async, 1800);
        expect(shown, hasLength(1));
      });
    });

    test('a call in the background cancels them; scheduled again once it '
        'ends', () {
      run((async) {
        background(async);
        call(async, true); // an incoming call rings
        expect(scheduler.pending, 0);
        call(async, false);
        expect(scheduler.batches, hasLength(2));
        expect(scheduler.pending, 1);
      });
    });

    test('backgrounded during a call: nothing until the call ends', () {
      run((async) {
        call(async, true);
        background(async);
        expect(scheduler.batches, isEmpty);
        call(async, false);
        expect(scheduler.batches, hasLength(1));
      });
    });

    test('no Exclusive partner loaded: nothing is scheduled', () {
      run((async) {
        list = const [];
        background(async);
        expect(scheduler.batches, isEmpty);
      });
    });

    test('closing Home (logout) cancels pending background messages', () {
      run((async) {
        background(async);
        bloc.close();
        async.flushMicrotasks();
        expect(scheduler.pending, 0);
      });
    });

    test('the app being killed (detached) keeps pending notifications '
        'scheduled so they keep arriving every 30 min', () {
      run((async) {
        background(async);
        expect(scheduler.pending, 1);
        bloc.add(const MessageNotificationsAppDetached());
        async.flushMicrotasks();
        expect(scheduler.pending, 1);
        // Closing after detach (OS teardown) keeps them scheduled too.
        bloc.close();
        async.flushMicrotasks();
        expect(scheduler.pending, 1);
      });
    });
  });

  group('POST /api/chats/message', () {
    void background(FakeAsync async) {
      bloc.add(const MessageNotificationsAppBackgrounded());
      async.flushMicrotasks();
    }

    void resume(FakeAsync async) {
      bloc.add(const MessageNotificationsAppResumed());
      async.flushMicrotasks();
    }

    test('each in-app message is sent once, with the same partner and '
        'text', () {
      run((async) {
        tick(async, 1800);
        tick(async, 1800);
        tick(async, 1800);
        expect(shown, hasLength(3));
        expect(chats.sent, [for (final s in shown) (s.partner!.id, s.message)]);
      });
    });

    test('no message, no request (call on, nothing loaded)', () {
      run((async) {
        call(async, true);
        tick(async, 30);
        call(async, false);
        list = const [];
        tick(async, 1800);
        expect(chats.sent, isEmpty);
      });
    });

    test('API errors do not stop the messages', () {
      run((async) {
        chats.fails = true;
        tick(async, 1800);
        tick(async, 1800);
        expect(shown, hasLength(2));
        expect(chats.sent, hasLength(2));
      });
    });

    test('background: the messages shown by the device are sent when the '
        'app is back; cancelled ones never', () {
      run((async) {
        background(async);
        final batch = scheduler.batches.single;
        tick(async, 5405); // the device showed 3 (30 m, 60 m, 90 m)
        expect(chats.sent, isEmpty, reason: 'the app is not running');
        resume(async);
        expect(chats.sent, [
          for (final m in batch.take(3)) (m.partner.id, m.message),
        ]);
        resume(async); // repeated: nothing more
        expect(chats.sent, hasLength(3));
      });
    });

    test('background, a call starts: those already shown are sent', () {
      run((async) {
        background(async);
        final batch = scheduler.batches.single;
        tick(async, 1805);
        call(async, true);
        expect(chats.sent, [(batch[0].partner.id, batch[0].message)]);
      });
    });

    test('background, notifications not allowed: nothing shown, nothing '
        'sent', () {
      run((async) {
        scheduler.allowed = false;
        background(async);
        tick(async, 1800);
        resume(async);
        expect(chats.sent, isEmpty);
      });
    });

    test('uses only API quick messages and picks randomly without back-to-back repeats', () {
      const apiTexts = [
        'Hi! How are you?',
        'Hey, free to talk right now?',
        'Nice to meet you!',
      ];
      run((async) {
        chats.quickMessages = apiTexts;
        bloc.add(const MessageNotificationsAppBackgrounded());
        async.flushMicrotasks();
        bloc.add(const MessageNotificationsAppResumed());
        async.flushMicrotasks();

        tick(async, 1800);
        tick(async, 1800);
        tick(async, 1800);
        tick(async, 1800);

        expect(shown, hasLength(4));
        for (var i = 0; i < shown.length; i++) {
          expect(apiTexts, contains(shown[i].message));
          if (i > 0) {
            expect(shown[i].message, isNot(shown[i - 1].message));
          }
        }
      });
    });

    test('skips notification when API returns no quick messages', () {
      fakeAsync((async) {
        final emptyChats = _FakeChats()..quickMessages = const [];
        final localShown = <MessageNotificationState>[];
        final localBloc = MessageNotificationBloc(
          partners: () => partners,
          isCallActive: () => false,
          chats: emptyChats,
          random: Random(1),
        );
        localBloc.stream.listen(localShown.add);
        localBloc.add(const MessageNotificationsStarted());
        async.flushMicrotasks();

        tick(async, 1800);
        expect(localShown, isEmpty);
        expect(emptyChats.sent, isEmpty);

        localBloc.close();
        async.flushMicrotasks();
      });
    });

    test('never picks isReal == true partners for fake messages', () {
      fakeAsync((async) {
        final localChats = _FakeChats()
          ..quickMessages = const ['Hello from API'];
        final localShown = <MessageNotificationState>[];
        final localBloc = MessageNotificationBloc(
          partners: () => const [
            ProfileModel(id: 'r1', name: 'Real Host', isReal: true),
            ProfileModel(id: 'f1', name: 'Fake Host', isReal: false),
          ],
          isCallActive: () => false,
          chats: localChats,
          random: Random(2),
        );
        localBloc.stream.listen(localShown.add);
        localBloc.add(const MessageNotificationsStarted());
        async.flushMicrotasks();

        tick(async, 1800);
        tick(async, 1800);
        expect(localShown, hasLength(2));
        expect(localShown.every((s) => s.partner?.id == 'f1'), isTrue);

        localBloc.close();
        async.flushMicrotasks();
      });
    });

    test('pickQuickMessage returns an API text', () {
      fakeAsync((async) {
        final localChats = _FakeChats()
          ..quickMessages = const ['One', 'Two'];
        final localBloc = MessageNotificationBloc(
          partners: () => partners,
          isCallActive: () => false,
          chats: localChats,
          random: Random(0),
        );
        String? picked;
        localBloc.pickQuickMessage().then((v) => picked = v);
        async.flushMicrotasks();
        expect(const ['One', 'Two'], contains(picked));
        localBloc.close();
        async.flushMicrotasks();
      });
    });

    test('pickQuickMessage waits for an in-flight API fetch', () {
      fakeAsync((async) {
        final slowChats = _SlowQuickMessageChats();
        final localBloc = MessageNotificationBloc(
          partners: () => partners,
          isCallActive: () => false,
          chats: slowChats,
          random: Random(0),
        );
        localBloc.add(const MessageNotificationsStarted());
        async.flushMicrotasks();

        String? picked;
        localBloc.pickQuickMessage().then((v) => picked = v);
        async.flushMicrotasks();
        expect(picked, isNull);

        slowChats.gate.complete(const ['Delayed API msg']);
        async.flushMicrotasks();
        expect(picked, 'Delayed API msg');

        localBloc.close();
        async.flushMicrotasks();
      });
    });
  });
}

class _SlowQuickMessageChats extends Fake implements ChatRepository {
  final Completer<List<String>> gate = Completer<List<String>>();

  @override
  Future<List<String>> getQuickMessages() => gate.future;
}
