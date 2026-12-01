part of 'dashboard_bloc.dart';

sealed class DashboardEvent extends Equatable {
  const DashboardEvent();

  @override
  List<Object?> get props => [];
}

class DashboardStarted extends DashboardEvent {
  const DashboardStarted();
}

class DashboardOnlineToggled extends DashboardEvent {
  const DashboardOnlineToggled(this.online);
  final bool online;

  @override
  List<Object?> get props => [online];
}
