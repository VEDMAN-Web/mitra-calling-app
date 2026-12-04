/// Which popups Home shows when it opens (in this order): the purchase
/// dialog, then the permissions sheet.
class StartupPopups {
  const StartupPopups({
    this.showPurchaseDialog = true,
    this.profileVideo = true,
    this.messageNotifications = true,
  });

  final bool showPurchaseDialog;

  /// The fake "new message" notifications every 60 s while Home is open.
  final bool messageNotifications;

  /// Play the video on the Profile Details screen (tests switch it off).
  final bool profileVideo;
}
