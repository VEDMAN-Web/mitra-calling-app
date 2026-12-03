part of 'message_notification_bloc.dart';

sealed class MessageNotificationEvent extends Equatable {
  const MessageNotificationEvent();

  @override
  List<Object?> get props => [];
}

/// Start the 60 s notifications (once Home's startup popups are closed).
class MessageNotificationsStarted extends MessageNotificationEvent {
  const MessageNotificationsStarted();
}

/// A call started ([active]) or no call is on any more.
class MessageNotificationsCallChanged extends MessageNotificationEvent {
  const MessageNotificationsCallChanged({required this.active});

  final bool active;

  @override
  List<Object?> get props => [active];
}

/// The app went to the background (Home's screen is no longer visible).
class MessageNotificationsAppBackgrounded extends MessageNotificationEvent {
  const MessageNotificationsAppBackgrounded();
}

/// The app is in the foreground again.
class MessageNotificationsAppResumed extends MessageNotificationEvent {
  const MessageNotificationsAppResumed();
}

/// The app is being shut down for good (not just backgrounded): drops every
/// notification scheduled with the device, so none fire once the app is no
/// longer running at all.
class MessageNotificationsAppDetached extends MessageNotificationEvent {
  const MessageNotificationsAppDetached();
}

class _MessageDue extends MessageNotificationEvent {
  const _MessageDue();
}
