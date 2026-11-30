part of 'profile_bloc.dart';

enum ProfileStatus { loading, success, failure }

class ProfileState extends Equatable {
  const ProfileState({
    this.menuItems = const [],
    this.status = ProfileStatus.loading,
    this.user,
    this.totalFavorites = 0,
    this.errorMessage,
  });

  final List<ProfileMenuItem> menuItems;
  final ProfileStatus status;
  final GuestUserModel? user;
  final int totalFavorites;
  final String? errorMessage;

  @override
  List<Object?> get props => [
    menuItems,
    status,
    user,
    totalFavorites,
    errorMessage,
  ];
}
