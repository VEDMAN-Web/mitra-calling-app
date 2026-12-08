import 'package:equatable/equatable.dart';

import '../../core/constants/app_strings.dart';
import '../../core/network/api_exception.dart';
import 'diamond_balance_response.dart';

/// Response of `POST /api/diamonds/purchase`, e.g.
/// `{ "diamondBalance": 340, "diamondsAdded": 220, "message": "..." }`.
///
/// Every field is optional: when the balance is missing the caller fetches
/// it again.
class DiamondPurchaseResponse extends Equatable {
  const DiamondPurchaseResponse({
    this.diamondBalance,
    this.diamondsAdded,
    this.message,
  });

  final int? diamondBalance;
  final int? diamondsAdded;

  /// Server's own success message, if any.
  final String? message;

  factory DiamondPurchaseResponse.fromJson(Object? json) {
    if (json is! Map) {
      throw ApiException(
        AppStrings.unexpectedServerResponse,
        type: ApiErrorType.parsing,
      );
    }
    final message = json['message'];
    return DiamondPurchaseResponse(
      diamondBalance: readDiamondBalance(json),
      diamondsAdded: _readAdded(json),
      message: message is String && message.trim().isNotEmpty
          ? message.trim()
          : null,
    );
  }

  static int? _readAdded(Map json) {
    for (final key in const ['diamondsAdded', 'addedDiamonds', 'added']) {
      final v = json[key];
      final n = v is num ? v.toInt() : (v is String ? int.tryParse(v) : null);
      if (n != null) return n;
    }
    for (final key in const ['purchased', 'package']) {
      final p = json[key];
      if (p is Map) {
        final v = p['diamonds'] ?? p['diamondCount'];
        final n = v is num ? v.toInt() : (v is String ? int.tryParse(v) : null);
        if (n != null) return n;
      }
    }
    return null;
  }

  Map<String, dynamic> toJson() => {
    'diamondBalance': diamondBalance,
    'diamondsAdded': diamondsAdded,
    'message': message,
  };

  @override
  List<Object?> get props => [diamondBalance, diamondsAdded, message];
}
