part of 'message_notification_bloc.dart';

class MessageNotificationState extends Equatable {
  const MessageNotificationState({
    this.notice = 0,
    this.partner,
    this.message = '',
  });

  /// Non-zero and new for each notification to show.
  final int notice;

  /// Who "sent" the message.
  final ProfileModel? partner;
  final String message;

  @override
  List<Object?> get props => [notice, partner, message];
}
