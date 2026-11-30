part of 'profile_details_bloc.dart';

enum ProfileDetailsStatus { loading, loaded, failure }

class ProfileDetailsState extends Equatable {
  const ProfileDetailsState({
    required this.profile,
    this.status = ProfileDetailsStatus.loading,
    this.errorMessage,
    this.favoritePending = false,
    this.toast,
  });

  /// Until [status] is [ProfileDetailsStatus.loaded] this is the Discover
  /// card's profile (used only for its id and placeholder photo); after
  /// that it is the profile returned by the details API.
  final ProfileModel profile;

  final ProfileDetailsStatus status;

  /// Why the details request failed (set with [ProfileDetailsStatus.failure]).
  final String? errorMessage;

  /// A favorite request is in flight.
  final bool favoritePending;
  final FavoriteToast? toast;

  bool get isLoaded => status == ProfileDetailsStatus.loaded;

  ProfileDetailsState copyWith({
    ProfileModel? profile,
    ProfileDetailsStatus? status,
    String? errorMessage,
    bool? favoritePending,
    FavoriteToast? toast,
  }) => ProfileDetailsState(
    profile: profile ?? this.profile,
    status: status ?? this.status,
    errorMessage: errorMessage ?? this.errorMessage,
    favoritePending: favoritePending ?? this.favoritePending,
    toast: toast ?? this.toast,
  );

  @override
  List<Object?> get props => [
    profile,
    status,
    errorMessage,
    favoritePending,
    toast,
  ];
}
