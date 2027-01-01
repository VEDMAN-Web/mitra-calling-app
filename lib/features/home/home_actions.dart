import '../../data/models/chat_preview.dart';
import '../../data/models/profile_model.dart';

/// Lets screens opened on top of Home (such as Profile Details, reached from
/// Discover or Favorites) use Home's own flows: the call flow of the
/// Discover video icon and the chats already loaded. Provided above every
/// route; Home connects itself while it is open.
class HomeActions {
  void Function(ProfileModel partner)? _startCall;
  List<ChatPreview> Function()? _loadedChats;
  void Function(String partnerId)? _partnerBlocked;
  void Function(String partnerId)? _partnerUnblocked;
  void Function(int balance)? _updateDiamondBalance;
  Object? _owner;

  /// Home is open: [startCall] runs the Discover call flow, [loadedChats]
  /// returns the chats the Chats tab has loaded, [partnerBlocked] drops a
  /// just-blocked partner from Discover and quietly refreshes it, and
  /// [updateDiamondBalance] syncs Home's diamond balance chip.
  void attach(
    Object owner, {
    required void Function(ProfileModel partner) startCall,
    required List<ChatPreview> Function() loadedChats,
    required void Function(String partnerId) partnerBlocked,
    void Function(String partnerId)? partnerUnblocked,
    void Function(int balance)? updateDiamondBalance,
  }) {
    _owner = owner;
    _startCall = startCall;
    _loadedChats = loadedChats;
    _partnerBlocked = partnerBlocked;
    _partnerUnblocked = partnerUnblocked;
    _updateDiamondBalance = updateDiamondBalance;
  }

  /// Home closed (only the Home that attached can detach).
  void detach(Object owner) {
    if (!identical(_owner, owner)) return;
    _owner = null;
    _startCall = null;
    _loadedChats = null;
    _partnerBlocked = null;
    _partnerUnblocked = null;
    _updateDiamondBalance = null;
  }

  /// Starts a video call with [partner] exactly like the Discover video
  /// icon. False when Home is not open.
  bool startCall(ProfileModel partner) {
    final start = _startCall;
    if (start == null) return false;
    start(partner);
    return true;
  }

  /// The chats loaded in the Chats tab (empty when Home is not open).
  List<ChatPreview> get loadedChats => _loadedChats?.call() ?? const [];

  /// [partnerId] was just blocked: removes them from Discover at once,
  /// wherever they are in it, and quietly refreshes its first batch from
  /// the API, same as after a call ends. Does nothing when Home is not
  /// open.
  void partnerBlocked(String partnerId) => _partnerBlocked?.call(partnerId);

  /// [partnerId] was just unblocked: refreshes Discover and Reels so they
  /// can appear again without restarting the app.
  void partnerUnblocked(String partnerId) =>
      _partnerUnblocked?.call(partnerId);

  /// Updates Home's [DiamondBloc] balance immediately when a child route
  /// spends or refreshes diamonds.
  void updateDiamondBalance(int balance) =>
      _updateDiamondBalance?.call(balance);
}
