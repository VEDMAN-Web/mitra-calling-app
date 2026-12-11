part of 'reels_bloc.dart';

sealed class ReelsEvent extends Equatable {
  const ReelsEvent();

  @override
  List<Object?> get props => [];
}

/// First load when the Reels tab opens (also "Retry"). Ignored once loaded.
class ReelsLoaded extends ReelsEvent {
  const ReelsLoaded();
}

/// Reloads the feed from the start (the empty / error "Refresh" button).
class ReelsRefreshed extends ReelsEvent {
  const ReelsRefreshed();
}

/// Fetches the next batch when the user nears the last loaded reel.
class ReelsLoadMore extends ReelsEvent {
  const ReelsLoadMore();
}

/// The favorite icon of a reel was tapped.
class ReelFavoriteToggled extends ReelsEvent {
  const ReelFavoriteToggled(this.partnerId);

  final String partnerId;

  @override
  List<Object?> get props => [partnerId];
}

/// A favorite change that already happened elsewhere (Discover, profile).
class ReelFavoriteSynced extends ReelsEvent {
  const ReelFavoriteSynced(this.partnerId, this.isFavorited);

  final String partnerId;
  final bool isFavorited;

  @override
  List<Object?> get props => [partnerId, isFavorited];
}
