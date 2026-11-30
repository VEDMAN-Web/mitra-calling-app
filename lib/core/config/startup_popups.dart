/// Which popups Home shows when it opens (in this order): the purchase
/// dialog, then the permissions sheet. Also whether the fake incoming-call
/// schedule runs while Home is open.
class StartupPopups {
  const StartupPopups({
    this.showPurchaseDialog = true,
    this.incomingCalls = true,
    this.profileVideo = true,
    this.messageNotifications = true,
  });

  final bool showPurchaseDialog;
  final bool incomingCalls;

  /// The fake "new message" notifications every 10 s while Home is open.
  final bool messageNotifications;

  /// Play the video on the Profile Details screen (tests switch it off).
  final bool profileVideo;
}
