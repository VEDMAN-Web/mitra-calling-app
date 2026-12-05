import '../../core/network/api_endpoints.dart';
import '../../core/network/api_service.dart';
import '../models/report_reason.dart';

/// User-side "Report" and "Block" against a partner. The mirror of the
/// partner app's own "Partner Safety" endpoints: a user and a partner can
/// each independently report/block the other, and reporting never implies
/// blocking (or the reverse).
class SafetyRepository {
  SafetyRepository({required ApiService apiService}) : _api = apiService;

  final ApiService _api;

  /// `POST /api/users/reports`. [note] is the mandatory custom reason when
  /// [reason] is [ReportReason.other]; it is omitted from the request for
  /// every other reason. Throws `ApiException` on failure; a `409` (this
  /// user already has an open report against [partnerId]) is still thrown,
  /// with `statusCode` set, so callers can show a dedicated message instead
  /// of a generic failure.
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

  /// `POST /api/users/blocks/{partnerId}`. Idempotent on the server: calling
  /// it again (or on an already-blocked partner) still succeeds. Throws
  /// `ApiException` on failure. There is no unblock API yet.
  Future<void> blockPartner(String partnerId) async {
    await _api.post(ApiEndpoints.blockPartner(partnerId));
  }
}
