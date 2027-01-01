import 'dart:async';

import '../../core/network/api_endpoints.dart';
import '../../core/network/api_service.dart';
import '../models/blocked_partner.dart';
import '../models/report_reason.dart';

/// Broadcast payload emitted whenever a partner is blocked or unblocked.
class BlockStatusChange {
  const BlockStatusChange({
    required this.partnerId,
    required this.isBlocked,
  });

  final String partnerId;
  final bool isBlocked;
}

/// User-side "Report", "Block", "Unblock" and Blocked List against a partner.
///
/// Also maintains the live in-memory set of partner IDs blocked by **this**
/// user and broadcasts [blockChanges] so every open screen (Chats, Chat
/// Details, Profile Details, Favorites, Wallet History, Blocked Users) stays
/// synchronized without needing an app restart.
class SafetyRepository {
  SafetyRepository({required ApiService apiService}) : _api = apiService;

  final ApiService _api;
  final Set<String> _blockedIds = {};
  final StreamController<BlockStatusChange> _blockChanges =
      StreamController<BlockStatusChange>.broadcast();

  /// Live stream of block / unblock actions completed in this session.
  Stream<BlockStatusChange> get blockChanges => _blockChanges.stream;

  /// Current set of partner IDs known to be blocked by this user.
  Set<String> get blockedPartnerIds => Set.unmodifiable(_blockedIds);

  bool isPartnerBlocked(String partnerId) =>
      partnerId.isNotEmpty && _blockedIds.contains(partnerId);

  /// Seeds the in-memory blocked set from `GET /api/users/me`'s
  /// `blockedPartnerIds` field (or refreshes it cleanly).
  void syncBlockedIds(Iterable<String> ids) {
    _blockedIds
      ..clear()
      ..addAll(ids.where((id) => id.trim().isNotEmpty).map((id) => id.trim()));
  }

  /// Merges a single known partner block state (from detail / list APIs).
  void notePartnerBlocked(String partnerId, bool isBlocked) {
    final id = partnerId.trim();
    if (id.isEmpty) return;
    if (isBlocked) {
      _blockedIds.add(id);
    } else {
      _blockedIds.remove(id);
    }
  }

  void _emitChange(String partnerId, bool isBlocked) {
    notePartnerBlocked(partnerId, isBlocked);
    if (!_blockChanges.isClosed) {
      _blockChanges.add(
        BlockStatusChange(partnerId: partnerId.trim(), isBlocked: isBlocked),
      );
    }
  }

  /// `POST /api/users/reports`.
  Future<void> reportPartner({
    required String partnerId,
    required ReportReason reason,
    String? note,
  }) async {
    final trimmedNote = note?.trim();
    await _api.post(
      ApiEndpoints.userReports,
      data: {
        'partnerId': partnerId,
        'reason': reason.apiValue,
        if (trimmedNote != null && trimmedNote.isNotEmpty) 'note': trimmedNote,
      },
    );
  }

  /// `POST /api/users/blocks/{partnerId}` — idempotent.
  /// Returns `{ partnerId, blocked: true }`.
  Future<void> blockPartner(String partnerId) async {
    await _api.post(ApiEndpoints.blockPartner(partnerId));
    _emitChange(partnerId, true);
  }

  /// `DELETE /api/users/blocks/{partnerId}` — idempotent.
  /// Returns `{ partnerId, blocked: false }`.
  Future<void> unblockPartner(String partnerId) async {
    await _api.delete(ApiEndpoints.blockPartner(partnerId));
    _emitChange(partnerId, false);
  }

  /// `GET /api/users/blocks?page=&limit=` (newest first, limit max 50).
  Future<BlockedPartnersResponse> getBlockedPartners({
    int page = 1,
    int limit = 20,
  }) async {
    final response = await _api.get(
      ApiEndpoints.blockedPartners,
      queryParameters: {'page': page, 'limit': limit.clamp(1, 50)},
    );
    final parsed = BlockedPartnersResponse.fromJson(response.data);
    for (final b in parsed.blocks) {
      _blockedIds.add(b.partnerId);
    }
    return parsed;
  }

  void dispose() {
    unawaited(_blockChanges.close());
  }
}
