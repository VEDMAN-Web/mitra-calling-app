import 'package:equatable/equatable.dart';

enum PermissionType { camera, microphone, notifications }

class PermissionItem extends Equatable {
  const PermissionItem({
    required this.type,
    required this.title,
    required this.description,
    this.enabled = false,
  });

  final PermissionType type;
  final String title;
  final String description;
  final bool enabled;

  PermissionItem copyWith({bool? enabled}) => PermissionItem(
    type: type,
    title: title,
    description: description,
    enabled: enabled ?? this.enabled,
  );

  @override
  List<Object?> get props => [type, title, description, enabled];
}
