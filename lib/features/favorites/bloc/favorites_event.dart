part of 'favorites_bloc.dart';

sealed class FavoritesEvent extends Equatable {
  const FavoritesEvent();

  @override
  List<Object?> get props => [];
}

class FavoritesLoaded extends FavoritesEvent {
  const FavoritesLoaded();
}

class FavoritesRefreshed extends FavoritesEvent {
  const FavoritesRefreshed();
}

class FavoritesLoadMore extends FavoritesEvent {
  const FavoritesLoadMore();
}

/// A partner went online / offline (`partner:status_changed`).
class FavoritesPartnerStatusChanged extends FavoritesEvent {
  const FavoritesPartnerStatusChanged(this.partnerId, this.isOnline);

  final String partnerId;
  final bool isOnline;

  @override
  List<Object?> get props => [partnerId, isOnline];
}

/// A profile's heart was changed on its details screen. Un-favorited
/// profiles leave the list; favorited ones just update.
class FavoriteProfileSynced extends FavoritesEvent {
  const FavoriteProfileSynced(this.profile);

  final ProfileModel profile;

  @override
  List<Object?> get props => [profile];
}

/// Live block / unblock update for one partner.
class FavoritesPartnerBlockChanged extends FavoritesEvent {
  const FavoritesPartnerBlockChanged(this.partnerId, this.isBlocked);

  final String partnerId;
  final bool isBlocked;

  @override
  List<Object?> get props => [partnerId, isBlocked];
}
