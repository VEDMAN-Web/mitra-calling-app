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

/// One free video-call emoji reaction (`GET /partners/calls/emojis`).
class CallEmojiItem extends Equatable {
  const CallEmojiItem({
    required this.id,
    required this.emoji,
    this.label = '',
    this.sortOrder = 0,
  });

  static CallEmojiItem? tryParse(Object? data) {
    final json = Json.map(data);
    final emoji = Json.string(json['emoji'])?.trim() ?? '';
    if (emoji.isEmpty) return null;
    return CallEmojiItem(
      id: Json.id(json['id'] ?? json['_id']),
      emoji: emoji,
      label: Json.string(json['label']) ?? '',
      sortOrder: Json.integer(json['sortOrder']) ?? 0,
    );
  }

  static List<CallEmojiItem> listFrom(Object? data) {
    final map = Json.map(data);
    final raw = Json.list(map.containsKey('emojis') ? map['emojis'] : data);
    final items = <CallEmojiItem>[];
    for (final entry in raw) {
      final parsed = tryParse(entry);
      if (parsed != null) items.add(parsed);
    }
    items.sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    return items;
  }

  final String id;
  final String emoji;
  final String label;
  final int sortOrder;

  @override
  List<Object?> get props => [id, emoji, label, sortOrder];
}

/// A live video-call reaction broadcast (`call:emoji`).
class CallEmojiReaction extends Equatable {
  const CallEmojiReaction({
    required this.callId,
    required this.emoji,
    this.emojiId = '',
    this.label = '',
    this.senderRole = '',
    this.senderId = '',
    this.sentAt,
  });

  static CallEmojiReaction? tryParse(Object? data) {
    final json = _asCallMap(data);
    final emoji = Json.string(json['emoji'])?.trim() ?? '';
    if (emoji.isEmpty) return null;
    return CallEmojiReaction(
      callId: extractCallId(json),
      emojiId: Json.id(json['emojiId']),
      emoji: emoji,
      label: Json.string(json['label']) ?? '',
      senderRole: Json.string(json['senderRole']) ?? '',
      senderId: Json.id(json['senderId']),
      sentAt: Json.date(json['sentAt']),
    );
  }

  final String callId;
  final String emojiId;
  final String emoji;
  final String label;
  final String senderRole;
  final String senderId;
  final DateTime? sentAt;

  bool isFromPartner(String partnerId) =>
      senderRole == 'partner' && (senderId.isEmpty || senderId == partnerId);

  @override
  List<Object?> get props => [
    callId,
    emojiId,
    emoji,
    label,
    senderRole,
    senderId,
    sentAt,
  ];
}

/// Live camera/mic state broadcast (`call:media_state`).
///
/// Only keys sent by the peer are populated so partial updates (e.g. toggling
/// mic only) never reset the other state.
class CallMediaState extends Equatable {
  const CallMediaState({
    required this.callId,
    this.senderRole = '',
    this.senderId = '',
    this.isCameraOn,
    this.isMicOn,
  });

  static CallMediaState? tryParse(Object? data) {
    final json = _asCallMap(data);
    if (json.isEmpty) return null;
    final hasCamera = json.containsKey('isCameraOn');
    final hasMic = json.containsKey('isMicOn');
    if (!hasCamera && !hasMic) return null;
    return CallMediaState(
      callId: extractCallId(json),
      senderRole: Json.string(json['senderRole']) ?? '',
      senderId: Json.id(json['senderId']),
      isCameraOn: hasCamera ? json['isCameraOn'] == true : null,
      isMicOn: hasMic ? json['isMicOn'] == true : null,
    );
  }

  final String callId;
  final String senderRole;
  final String senderId;
  final bool? isCameraOn;
  final bool? isMicOn;

  bool isFromPartner(String partnerId) =>
      senderRole == 'partner' && (senderId.isEmpty || senderId == partnerId);

  @override
  List<Object?> get props => [callId, senderRole, senderId, isCameraOn, isMicOn];
}
