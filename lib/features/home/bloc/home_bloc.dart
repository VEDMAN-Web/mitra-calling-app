import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

part 'home_event.dart';
part 'home_state.dart';

/// Which bottom tab is showing.
class HomeBloc extends Bloc<HomeEvent, HomeState> {
  HomeBloc({int initialTab = 0}) : super(HomeState(tabIndex: initialTab)) {
    on<HomeTabSelected>((e, emit) => emit(HomeState(tabIndex: e.index)));
  }
}
