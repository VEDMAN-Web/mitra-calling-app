part of 'dashboard_bloc.dart';

class DashboardState extends Equatable {
  const DashboardState({this.profile, this.summary, this.isOnline = false});

  final PartnerProfile? profile;
  final DailySummary? summary;
  final bool isOnline;

  bool get isLoading => summary == null;

  DashboardState copyWith({bool? isOnline}) => DashboardState(
    profile: profile,
    summary: summary,
    isOnline: isOnline ?? this.isOnline,
  );

  @override
  List<Object?> get props => [profile, summary, isOnline];
}
