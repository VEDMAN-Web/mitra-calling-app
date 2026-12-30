import 'dart:async';
import 'dart:math';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_strings.dart';
import '../../../core/network/chat_log.dart';
import '../../../core/notifications/message_notification_service.dart';
import '../../../data/models/profile_model.dart';
import '../../../data/repositories/chat_repository.dart';

part 'message_notification_event.dart';
part 'message_notification_state.dart';

/// Fake "new message" notifications while Home is open: every 60 s a random
/// Exclusive partner (from the Discover list already loaded, no extra API
/// call) "sends" a random message, in the current app language.
///
/// - Only one timer exists at a time, and each notice is emitted once.
/// - Nothing is shown while a call is ringing, connecting or on screen:
///   when a call starts the timer stops, and a fresh 60 s starts once no
///   call is on any more.
/// - Partner and message never repeat back to back (when others exist).
/// - In the background (no Dart timer can be relied on there) the next
///   messages, 60 s apart, are handed to the device's notification
///   scheduler ([BackgroundMessageScheduler]); they are cancelled when the
///   app comes back or a call starts. In the foreground only the in-app
///   banner shows, so no message ever shows twice.
/// - When the app itself is shut down (not just backgrounded), every
///   notification already handed to the device is dropped too: nothing
///   fires once the app is no longer running at all.
/// - Every message shown is saved once with `POST /api/chats/message`
///   (same partner and text, `chatRole: partner`), in the background and
///   ignoring errors. A background message is saved once the app runs
///   again (the app is not running when the device shows it); messages
///   cancelled before their time were never shown and are not saved.
class MessageNotificationBloc
    extends Bloc<MessageNotificationEvent, MessageNotificationState> {
  MessageNotificationBloc({
    required List<ProfileModel> Function() partners,
    required bool Function() isCallActive,
    BackgroundMessageScheduler? background,
    ChatRepository? chats,
    Random? random,
    DateTime Function()? now,
  }) : _partners = partners,
       _isCallActive = isCallActive,
       _background = background,
       _chats = chats,
       _random = random ?? Random(),
       _now = now ?? DateTime.now,
       super(const MessageNotificationState()) {
    on<MessageNotificationsStarted>(_onStarted);
    on<MessageNotificationsCallChanged>(_onCallChanged);
    on<MessageNotificationsAppBackgrounded>(_onBackgrounded);
    on<MessageNotificationsAppResumed>(_onResumed);
    on<MessageNotificationsAppDetached>(_onDetached);
    on<_MessageDue>(_onDue);
    // The app is in the foreground now: drop what an earlier run left
    // scheduled for the background.
    unawaited(_background?.cancel());
  }

  /// Background messages handed to the device at once (an hour at 60 s;
  /// iOS keeps at most 64 pending).
  static const int backgroundBatch = 60;

  /// Time between two notifications in the foreground.
  static const Duration interval = Duration(minutes: 1);

  /// Time between two notifications in the background or when killed.
  static const Duration backgroundInterval = Duration(minutes: 60);

  /// Messages a partner may send (picked at random), in the current
  /// language.
  static List<String> get messages => AppStrings.simulatedPartnerMessages;

  /// The Exclusive partners currently loaded.
  final List<ProfileModel> Function() _partners;

  /// Whether a call is ringing, connecting or on screen.
  final bool Function() _isCallActive;
  final BackgroundMessageScheduler? _background;

  /// Saves each message shown (null = not saved, e.g. in tests).
  final ChatRepository? _chats;
  final Random _random;
  final DateTime Function() _now;

  /// The background batch handed to the device, when it was handed over,
  /// and whether the device accepted it (notifications allowed).
  List<FakeMessage>? _batch;
  DateTime? _batchStart;
  bool _batchAccepted = false;

  Timer? _timer;
  DateTime? _timerStartedAt;
  Duration _remaining = interval;
  bool _started = false;

  /// The app is in the background: messages go through [_background].
  bool _inBackground = false;

  /// The app is being closed/killed (not logged out): keep scheduled
  /// notifications alive so they continue every [interval].
  bool _detached = false;

  /// Background messages are scheduled right now.
  bool _backgroundScheduled = false;
  Future<void>? _quickMessagesLoad;
  List<String> _apiMessages = const [];
  int _noticeId = 0;
  String? _lastPartnerId;
  String? _lastMessage;

  Future<void> _loadQuickMessages() {
    final inFlight = _quickMessagesLoad;
    if (inFlight != null) return inFlight;
    final chats = _chats;
    if (chats == null) return Future.value();
    late final Future<void> run;
    run = () async {
      try {
        final fetched = await chats.getQuickMessages();
        if (!isClosed) {
          _apiMessages = fetched;
        }
      } catch (e, stack) {
        ChatLog.failure('loading quick messages failed', e, stack);
        // Keep the last fetched API messages (if any) and retry later.
      } finally {
        if (identical(_quickMessagesLoad, run)) {
          _quickMessagesLoad = null;
        }
      }
    }();
    _quickMessagesLoad = run;
    return run;
  }

  void _onStarted(
    MessageNotificationsStarted event,
    Emitter<MessageNotificationState> emit,
  ) {
    if (_started) return;
    _started = true;
    unawaited(_loadQuickMessages());
    _resume();
  }

  /// Starts whatever fits the moment: nothing during a call, the in-app
  /// timer in the foreground, scheduled notifications in the background.
  void _resume() {
    if (!_started || _isCallActive()) return;
    if (_inBackground) {
      _scheduleBackground();
    } else if (_timer == null) {
      _schedule();
    }
  }

  void _scheduleBackground() {
    final background = _background;
    if (background == null || _backgroundScheduled) return;
    final batch = <FakeMessage>[];
    for (var i = 0; i < backgroundBatch; i++) {
      final next = _next();
      if (next == null) break;
      batch.add(next);
    }
    if (batch.isEmpty) return;
    _backgroundScheduled = true;
    _batch = batch;
    _batchStart = _now();
    _batchAccepted = false;
    unawaited(
      background.schedule(batch, backgroundInterval).then((accepted) {
        // Still the same batch: remember whether it will really show.
        if (identical(_batch, batch)) _batchAccepted = accepted;
      }),
    );
  }

  void _cancelBackground() {
    if (!_backgroundScheduled) return;
    _backgroundScheduled = false;
    _saveShownBackgroundMessages();
    unawaited(_background?.cancel());
  }

  /// The background messages whose time has come were shown by the device:
  /// each is saved once; the rest are cancelled and never shown.
  void _saveShownBackgroundMessages() {
    final batch = _batch;
    final start = _batchStart;
    final accepted = _batchAccepted;
    _batch = null;
    _batchStart = null;
    _batchAccepted = false;
    if (batch == null || start == null || !accepted) return;
    final elapsed = _now().difference(start);
    final shown =
        (elapsed.inMilliseconds ~/ backgroundInterval.inMilliseconds).clamp(
      0,
      batch.length,
    );
    for (final m in batch.take(shown)) {
      _save(m);
    }
  }

  /// `POST /api/chats/message` in the background; errors are ignored.
  void _save(FakeMessage m) {
    final chats = _chats;
    if (chats == null) return;
    unawaited(
      Future.sync(
        () => chats.sendPartnerMessage(
          partnerId: m.partner.id,
          message: m.message,
        ),
      ).catchError((Object _) {}),
    );
  }

  void _pauseForegroundTimer() {
    if (_timer == null) return;
    _timer?.cancel();
    _timer = null;
    final startedAt = _timerStartedAt;
    _timerStartedAt = null;
    if (startedAt != null) {
      final elapsed = _now().difference(startedAt);
      _remaining -= elapsed;
      if (_remaining < Duration.zero) _remaining = Duration.zero;
    }
  }

  void _onBackgrounded(
    MessageNotificationsAppBackgrounded event,
    Emitter<MessageNotificationState> emit,
  ) {
    if (_inBackground) return;
    _inBackground = true;
    _pauseForegroundTimer();
    _resume();
  }

  void _onResumed(
    MessageNotificationsAppResumed event,
    Emitter<MessageNotificationState> emit,
  ) {
    _detached = false;
    if (!_inBackground) return;
    _inBackground = false;
    _cancelBackground();
    unawaited(_loadQuickMessages());
    _resume();
  }

  /// The app is being destroyed/killed: stop the in-app timer while keeping
  /// scheduled notifications active so messages keep arriving every [interval].
  void _onDetached(
    MessageNotificationsAppDetached event,
    Emitter<MessageNotificationState> emit,
  ) {
    _detached = true;
    _pauseForegroundTimer();
    if (!_inBackground) {
      _inBackground = true;
      _resume();
    }
  }

  /// A call started: no notification until it is over. No call on any more:
  /// the timer resumes from its remaining time.
  void _onCallChanged(
    MessageNotificationsCallChanged event,
    Emitter<MessageNotificationState> emit,
  ) {
    if (!_started) return;
    if (event.active) {
      _pauseForegroundTimer();
      _cancelBackground();
    } else {
      _resume();
    }
  }

  void _schedule() {
    _timer?.cancel();
    final delay = _remaining < Duration.zero ? Duration.zero : _remaining;
    _timerStartedAt = _now();
    _timer = Timer(delay, () {
      if (!isClosed) add(const _MessageDue());
    });
  }

  void _onDue(_MessageDue event, Emitter<MessageNotificationState> emit) {
    _timer = null;
    _timerStartedAt = null;
    // In the background the scheduled notifications take over.
    if (_inBackground) return;
    // A call came up without a change event yet: skip; the next "no call"
    // change resumes immediately.
    if (_isCallActive()) {
      _remaining = Duration.zero;
      return;
    }
    if (_apiMessages.isEmpty && _chats != null) {
      unawaited(_loadQuickMessages());
    }
    final next = _next();
    if (next != null) {
      // Saved once, with exactly the partner and text shown.
      _save(next);
      emit(
        MessageNotificationState(
          notice: ++_noticeId,
          partner: next.partner,
          message: next.message,
        ),
      );
    }
    // Reset to full interval for the next message.
    _remaining = interval;
    _schedule();
  }

  /// The next random partner and message (no back-to-back repeats), or
  /// null when no Exclusive partner or message is available.
  FakeMessage? _next() {
    final partner = _pickPartner();
    if (partner == null) return null;
    final pool = _apiMessages.isNotEmpty
        ? _apiMessages
        : (_chats == null ? messages : const <String>[]);
    if (pool.isEmpty) return null;
    final message = _pick(pool, _lastMessage);
    _lastPartnerId = partner.id;
    _lastMessage = message;
    return (partner: partner, message: message);
  }

  /// Fetches/reuses `GET /api/quick-messages` and returns one random API
  /// message text (without repeating the last one when possible), or null
  /// when the API returns none.
  Future<String?> pickQuickMessage() async {
    if (_apiMessages.isEmpty) {
      await _loadQuickMessages();
    }
    if (_apiMessages.isEmpty) return null;
    final message = _pick(_apiMessages, _lastMessage);
    _lastMessage = message;
    return message;
  }

  /// A random non-real (`isReal == false`), non-VIP partner with a name, not
  /// the previous one when another is available.
  ProfileModel? _pickPartner() {
    final all = [
      for (final p in _partners())
        if (!p.isReal && !p.isVip && p.id.isNotEmpty && p.name.trim().isNotEmpty)
          p,
    ];
    if (all.isEmpty) return null;
    final others = [
      for (final p in all)
        if (p.id != _lastPartnerId) p,
    ];
    final pool = others.isEmpty ? all : others;
    return pool[_random.nextInt(pool.length)];
  }

  T _pick<T>(List<T> items, T? last) {
    final others = [
      for (final i in items)
        if (i != last) i,
    ];
    final pool = others.isEmpty ? items : others;
    return pool[_random.nextInt(pool.length)];
  }

  @override
  Future<void> close() {
    _timer?.cancel();
    _timer = null;
    // Home closed (e.g. logout): cancel pending notifications unless the OS
    // is killing/detaching the app itself.
    if (!_detached) {
      _cancelBackground();
    }
    return super.close();
  }
}
