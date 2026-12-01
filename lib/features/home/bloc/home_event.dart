part of 'home_bloc.dart';

sealed class HomeEvent extends Equatable {
  const HomeEvent();

  @override
  List<Object?> get props => [];
}

class HomeTabSelected extends HomeEvent {
  const HomeTabSelected(this.index);
  final int index;

  @override
  List<Object?> get props => [index];
}
