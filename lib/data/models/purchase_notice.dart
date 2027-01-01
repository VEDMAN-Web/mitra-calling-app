import 'package:equatable/equatable.dart';

/// One-shot message for the UI. [id] makes every notice unique so that two
/// identical ones in a row both trigger a listener.
class PurchaseNotice extends Equatable {
  const PurchaseNotice({
    required this.id,
    required this.message,
    required this.isError,
    this.isPending = false,
  });

  final int id;
  final String message;
  final bool isError;

  /// Paid, but the diamonds come later: neither a success nor an error yet.
  final bool isPending;

  @override
  List<Object?> get props => [id, message, isError, isPending];
}
