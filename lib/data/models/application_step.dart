import 'package:equatable/equatable.dart';

/// One line of the partner application timeline.
class ApplicationStep extends Equatable {
  const ApplicationStep({required this.title, required this.isDone});

  final String title;
  final bool isDone;

  @override
  List<Object?> get props => [title, isDone];
}
