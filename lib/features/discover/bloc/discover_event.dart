part of 'discover_bloc.dart';

sealed class DiscoverEvent extends Equatable {
  const DiscoverEvent();

  @override
  List<Object?> get props => [];
}

/// First load (also used for "Retry" after an error).
class DiscoverLoaded extends DiscoverEvent {
  const DiscoverLoaded();
}

/// Pull-to-refresh: loads a fresh list and keeps the grid visible meanwhile.
///
/// [keepLoaded] (after a call ends): a quiet background update instead.
/// Only the first batch is replaced, later batches, paging and card videos
/// stay, nothing on screen shows a refresh, and a failure is ignored.
class DiscoverRefreshed extends DiscoverEvent {
  const DiscoverRefreshed({this.keepLoaded = false});

  final bool keepLoaded;

  @override
  List<Object?> get props => [keepLoaded];
}

/// Fetches the next batch when the user nears the bottom.
class DiscoverLoadMore extends DiscoverEvent {
  const DiscoverLoadMore();
}

class FavoriteToggled extends DiscoverEvent {
  const FavoriteToggled(this.profileId);

  final String profileId;

  @override
  List<Object?> get props => [profileId];
}

/// A partner went online / offline (`partner:status_changed`).
class DiscoverPartnerStatusChanged extends DiscoverEvent {
  const DiscoverPartnerStatusChanged(this.partnerId, this.isOnline);

  final String partnerId;
  final bool isOnline;

  @override
  List<Object?> get props => [partnerId, isOnline];
}

/// A favorite change that already happened elsewhere (profile screen).
class FavoriteSynced extends DiscoverEvent {
  const FavoriteSynced(this.profileId, this.isFavorited);

  final String profileId;
  final bool isFavorited;

  @override
  List<Object?> get props => [profileId, isFavorited];
}

/// The user just blocked this partner (elsewhere, e.g. Profile Details or
/// the call-ended Report/Block option): drops them from the list at once,
/// wherever they are in it, ahead of the [DiscoverRefreshed] that follows.
class DiscoverPartnerBlocked extends DiscoverEvent {
  const DiscoverPartnerBlocked(this.partnerId);

  final String partnerId;

  @override
  List<Object?> get props => [partnerId];
}

/// All unwatched videos for [profile] are complete (`allVideosWatched == true`
/// or 404 `"No unwatched videos remaining"`): moves [profile] out of the
/// Discover grid into [DiscoverState.archivedProfiles] ahead of the
/// [DiscoverRefreshed] that follows.
class DiscoverPartnerArchived extends DiscoverEvent {
  const DiscoverPartnerArchived(this.profile);

  final ProfileModel profile;

  @override
  List<Object?> get props => [profile];
}
