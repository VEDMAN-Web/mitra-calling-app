part of 'profile_bloc.dart';

enum ProfileStatus { loading, success, failure }

/// What `GET /api/users/me` says about VIP access: [verifying] until the
/// first answer of this app session, then [unlocked] (`isVipUnlock: true`) or
/// [locked] (false, or the request failed: no access without an answer).
enum VipAccess { verifying, locked, unlocked }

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

  /// VIP access from the latest `/users/me` answer. Nothing is kept from an
  /// earlier app session: a fresh state has no user, so it is [verifying].
  VipAccess get vipAccess {
    final u = user;
    if (u != null) return u.isVipUnlock ? VipAccess.unlocked : VipAccess.locked;
    return status == ProfileStatus.failure
        ? VipAccess.locked
        : VipAccess.verifying;
  }

  @override
  List<Object?> get props => [
    menuItems,
    status,
    user,
    totalFavorites,
    errorMessage,
  ];
}
