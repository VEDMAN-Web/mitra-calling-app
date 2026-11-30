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

/// A profile's heart was changed on its details screen. Un-favorited
/// profiles leave the list; favorited ones just update.
class FavoriteProfileSynced extends FavoritesEvent {
  const FavoriteProfileSynced(this.profile);

  final ProfileModel profile;

  @override
  List<Object?> get props => [profile];
}
