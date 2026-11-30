import '../../data/models/chat_preview.dart';
import '../../data/models/profile_model.dart';

/// Lets screens opened on top of Home (such as Profile Details, reached from
/// Discover or Favorites) use Home's own flows: the call flow of the
/// Discover video icon and the chats already loaded. Provided above every
/// route; Home connects itself while it is open.
class HomeActions {
  void Function(ProfileModel partner)? _startCall;
  List<ChatPreview> Function()? _loadedChats;
  Object? _owner;

  /// Home is open: [startCall] runs the Discover call flow, [loadedChats]
  /// returns the chats the Chats tab has loaded.
  void attach(
    Object owner, {
    required void Function(ProfileModel partner) startCall,
    required List<ChatPreview> Function() loadedChats,
  }) {
    _owner = owner;
    _startCall = startCall;
    _loadedChats = loadedChats;
  }

  /// Home closed (only the Home that attached can detach).
  void detach(Object owner) {
    if (!identical(_owner, owner)) return;
    _owner = null;
    _startCall = null;
    _loadedChats = null;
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
}
