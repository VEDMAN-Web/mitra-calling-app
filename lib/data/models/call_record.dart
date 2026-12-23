import 'package:equatable/equatable.dart';

import '../../core/utils/json_parsing.dart';

enum CallStatus {
  pending,
  ongoing,
  declined,
  completed,
  missed,
  unknown;

  static CallStatus fromApi(Object? value) => values.firstWhere(
    (s) => s.name == value,
    orElse: () => CallStatus.unknown,
  );
}

/// One call from `GET /partners/calls/history` (`CallLog` in the API).
class CallRecord extends Equatable {
  const CallRecord({
    required this.id,
    required this.callerName,
    required this.status,
    this.callerId = '',
    this.callerAvatarUrl,
    this.requestedAt,
    this.durationSeconds = 0,
  });

  factory CallRecord.fromJson(Map<String, dynamic> json) {
    final caller = Json.pick(json, const ['caller', 'callerId', 'user']);
    final callerMap = Json.map(caller);
    final rawAvatar = Json.string(
      Json.pick(callerMap, const [
            'avatarUrl',
            'photoUrl',
            'avatar',
            'profileImage',
            'photo',
          ]) ??
          Json.pick(json, const [
            'callerAvatarUrl',
            'avatarUrl',
            'photoUrl',
            'avatar',
          ]),
    )?.trim();
    return CallRecord(
      id: Json.id(json['_id'] ?? json['id']),
      callerId: Json.id(caller),
      callerName:
          Json.string(callerMap['name']) ??
          Json.string(json['callerName']) ??
          'User',
      callerAvatarUrl: rawAvatar == null || rawAvatar.isEmpty
          ? null
          : rawAvatar,
      status: CallStatus.fromApi(json['status']),
      requestedAt: Json.date(json['requestedAt'] ?? json['createdAt']),
      durationSeconds: Json.integer(json['durationSeconds']) ?? 0,
    );
  }

  final String id;
  final String callerId;
  final String callerName;
  final String? callerAvatarUrl;
  final CallStatus status;
  final DateTime? requestedAt;
  final int durationSeconds;

  @override
  List<Object?> get props => [
    id,
    callerId,
    callerName,
    callerAvatarUrl,
    status,
    requestedAt,
    durationSeconds,
  ];
}
