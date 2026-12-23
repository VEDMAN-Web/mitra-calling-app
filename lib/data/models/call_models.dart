import 'dart:convert';

import 'package:equatable/equatable.dart';

import '../../core/utils/json_parsing.dart';

/// Normalizes a Socket.IO payload (`Map`, `[Map]`, or JSON string) into a map.
Map<String, dynamic> _asCallMap(Object? data) {
  var value = data;
  if (value is List && value.isNotEmpty) value = value.first;
  if (value is String) {
    final trimmed = value.trim();
    if (trimmed.startsWith('{')) {
      try {
        value = jsonDecode(trimmed);
      } catch (_) {}
    }
  }
  return Json.map(value);
}

/// Reads a call identifier from `{callId}`, `{_id}`, `{id}`, or `{call: {_id}}`.
String extractCallId(Object? data) {
  final json = _asCallMap(data);
  return Json.id(
    json['callId'] ??
        json['_id'] ??
        json['id'] ??
        Json.map(json['call'])['_id'] ??
        Json.map(json['call'])['id'],
  );
}

/// A ringing call from a user (`call:incoming`).
class IncomingCall extends Equatable {
  const IncomingCall({
    required this.callId,
    required this.channel,
    required this.callerId,
    required this.callerName,
    this.callerAvatarUrl,
  });

  /// Returns null when the payload has no call id.
  static IncomingCall? tryParse(Object? data) {
    final json = Json.map(data);
    final callId = extractCallId(json);
    if (callId.isEmpty) return null;
    final caller = Json.map(json['caller']);
    final avatar = Json.string(caller['avatarUrl']);
    return IncomingCall(
      callId: callId,
      channel: Json.string(json['channel']) ?? '',
      callerId: Json.id(caller['id'] ?? caller['_id']),
      callerName: Json.string(caller['name']) ?? 'User',
      callerAvatarUrl: avatar == null || avatar.isEmpty ? null : avatar,
    );
  }

  final String callId;

  /// Agora channel announced with the call. The token comes with the accept.
  final String channel;
  final String callerId;
  final String callerName;
  final String? callerAvatarUrl;

  @override
  List<Object?> get props => [
    callId,
    channel,
    callerId,
    callerName,
    callerAvatarUrl,
  ];
}

/// What the server returns when the partner accepts: where to join.
class CallJoinInfo extends Equatable {
  const CallJoinInfo({required this.channel, required this.token});

  final String channel;
  final String token;

  @override
  List<Object?> get props => [channel, token];
}

/// What the server returns when the partner starts a call (`call:start`
/// ack): the new call's id and where to join once the user accepts.
class OutgoingCallStart extends Equatable {
  const OutgoingCallStart({
    required this.callId,
    required this.channel,
    required this.token,
  });

  final String callId;
  final String channel;
  final String token;

  @override
  List<Object?> get props => [callId, channel, token];
}

/// The called user accepted (`call:accepted`).
class CallAccepted extends Equatable {
  const CallAccepted({required this.callId, required this.channel});

  static CallAccepted? tryParse(Object? data) {
    final json = Json.map(data);
    final callId = extractCallId(json);
    if (callId.isEmpty) return null;
    return CallAccepted(
      callId: callId,
      channel: Json.string(json['channel']) ?? '',
    );
  }

  final String callId;
  final String channel;

  @override
  List<Object?> get props => [callId, channel];
}

/// Why a call finished (`call:ended` reason).
enum CallEndReason {
  hangup,
  connectionLost,
  outOfDiamonds,
  maxDuration,
  serverRestart,
  unknown;

  static CallEndReason parse(String? value) => switch (value) {
    'hangup' => hangup,
    'connection_lost' => connectionLost,
    'out_of_diamonds' => outOfDiamonds,
    'max_duration' => maxDuration,
    'server_restart' => serverRestart,
    _ => unknown,
  };
}

/// A finished call (`call:ended`).
class EndedCall extends Equatable {
  const EndedCall({
    required this.callId,
    this.durationSeconds,
    this.reason = CallEndReason.unknown,
  });

  /// Accepts payloads even without `callId` (so `out_of_diamonds` /
  /// `max_duration` events are never silently dropped).
  static EndedCall? tryParse(Object? data) {
    final json = _asCallMap(data);
    if (json.isEmpty) return null;
    final callId = extractCallId(json);
    return EndedCall(
      callId: callId,
      durationSeconds: Json.integer(json['durationSeconds']),
      reason: CallEndReason.parse(Json.string(json['reason'])),
    );
  }

  final String callId;
  final int? durationSeconds;
  final CallEndReason reason;

  @override
  List<Object?> get props => [callId, durationSeconds, reason];
}

/// Real-time call earning chunk (`call:earning_credited`).
class CallEarningCredited extends Equatable {
  const CallEarningCredited({
    required this.callId,
    this.amountDiamonds = 0,
    this.amountInr = 0,
    this.chunkSeconds = 60,
  });

  static CallEarningCredited? tryParse(Object? data) {
    final json = Json.map(data);
    if (json.isEmpty) return null;
    final amountInr = Json.number(json['amountInr']) ?? 0;
    final amountDiamonds = Json.integer(json['amountDiamonds']) ?? 0;
    if (amountInr <= 0 && amountDiamonds <= 0) return null;
    return CallEarningCredited(
      callId: Json.id(json['callId']),
      amountDiamonds: amountDiamonds,
      amountInr: amountInr,
      chunkSeconds: Json.integer(json['chunkSeconds']) ?? 60,
    );
  }

  final String callId;
  final int amountDiamonds;
  final num amountInr;
  final int chunkSeconds;

  int get amountPaise => (amountInr * 100).round();

  @override
  List<Object?> get props => [callId, amountDiamonds, amountInr, chunkSeconds];
}
