import 'package:equatable/equatable.dart';

enum FavoriteToastType { added, removed, failed }

/// One-shot message for the UI. [id] makes every toast unique so that two
/// identical toasts in a row both trigger a listener.
class FavoriteToast extends Equatable {
  const FavoriteToast({
    required this.id,
    required this.type,
    required this.profileName,
    this.message,
  });

  final int id;
  final FavoriteToastType type;
  final String profileName;

  /// Error text for [FavoriteToastType.failed].
  final String? message;

  @override
  List<Object?> get props => [id, type, profileName, message];
}
