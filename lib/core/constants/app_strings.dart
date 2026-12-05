class AppStrings {
  AppStrings._();

  static const String appName = 'Crush Calls';
  static const String loginAppName = 'CRUSH CALLS';
  static const String quickLogin = 'Quick Login';
  static const String termsCheckbox = 'I agree to the Terms & Conditions';
  static const String agreeTitle =
      'Please read and agree to the following terms';
  static const String userAgreement = 'User agreement';
  static const String privacyPolicy = 'Privacy Policy';
  static const String and = 'and';
  static const String agreeAndContinue = 'Agree and continue';
  static const String moreLoginOptions = 'More login options';
  static const String consentNote = '18+ · Respect and consent first';

  static const String permissionsTitle = 'Permissions needed';
  static const String continueLabel = 'Continue';
  static const String notNow = 'Not now';

  static const String sayHello = 'Say hello';
  static const String incomingCall = 'Incoming call';
  static const String callAccept = 'Accept';
  static const String callDecline = 'Decline';
  static const String videoCallLabel = 'Crush Calls video call';
  static const String videoCallConnecting = 'Connecting…';
  static const String videoCallVideoUnavailable =
      "Partner's video is unavailable";
  static const String videoCallCameraOff = 'Camera off';
  static const String callMute = 'Mute';
  static const String callUnmute = 'Unmute';
  static const String callSpeaker = 'Speaker';
  static const String callFlip = 'Flip';
  static const String callEnd = 'End';
  static const String callMicUnavailable = "Couldn't turn on the microphone";
  static const String buyDiamondsTitle = 'Buy Diamonds';
  static const String buyDiamondsSubtitle =
      'Get diamonds to make video calls, chat and unlock premium features.';
  static const String buyDiamondsUnit = 'Diamonds';
  static const String buyDiamondsBestValue = 'Best value';
  static const String buyDiamondsOffSuffix = '% Off';
  static const String buyDiamondsContinue = 'Continue';

  // "Diamonds ran out" dialog (after the free video call).
  static const String diamondsRanOutTitle = 'Your Diamonds Ran Out!';
  static const String diamondsRanOutSubtitle =
      "Your call is paused. Choose how you'd like to continue.";
  static const String diamondsRanOutBuy = 'Buy Diamonds & Continue';
  static const String diamondsRanOutBuyHint =
      'Recharge to keep chatting without trouble.';
  static const String diamondsRanOutAd = 'Watch Ad to Continue';
  static const String diamondsRanOutAdHint = 'Get 1 extra minute of call time';
  static const String diamondsRanOutFree = 'FREE';
  static const String diamondsRanOutLater = 'Talk Tomorrow';
  static const String diamondsRanOutLaterHint =
      'End this call and come back later.';

  // Same dialog, shown with the `check-eligibility` API's answer: on
  // accepting an incoming call, or when a call ends / is disconnected and
  // may continue. "Buy Diamonds & Continue" (not enough diamonds) reuses
  // the strings above; "Watch Ad to Continue" above also reuses as "Watch
  // Reward Ad" here.
  static const String eligibilityTitle = 'Want to continue the call?';
  static const String eligibilitySubtitle =
      "Your call paused when your diamonds ran out. Choose how you'd like "
      'to continue.';
  static const String eligibilitySpend = 'Spend Diamonds & Continue';
  static const String eligibilitySpendHint = 'Resume your call using diamonds.';
  static const String eligibilityAd = 'Watch Reward Ad';
  static const String eligibilityAdHint =
      'Watch an ad & get 1 extra min of call.';

  // "The Host is Busy" dialog (the partner has no video to play).
  static const String hostBusyTitle = 'The Host is Busy';
  static const String hostBusySubtitle =
      "The host is currently on another call.\nHere's how you can connect.";
  static const String hostBusyGet = 'Get This Host';
  static const String hostBusyGetHint =
      'Use 1,000 diamonds to request access to this host.';
  static const String hostBusyPrice = '1,000';
  static const String hostBusyUseDiamonds = 'Use Diamonds';
  static const String hostBusyOther = 'Choose another Host';
  static const String hostBusyOtherHint =
      'Explore other hosts who are available now.';
  static String favoriteAdded(String name) => 'Added $name to favorites';
  static String favoriteRemoved(String name) => 'Removed $name from favorites';
  static const String noProfiles = 'No profiles yet';
  static const String noProfilesHint = 'Pull down to refresh';
  static const String noPacks = 'No coin packs available';
  static const String noPacksHint = 'Please check back soon';
  static const String tapToRetry = 'Tap to retry';
  static const String purchaseTitle = 'Get more diamonds';
  static const String purchaseBalance = 'diamonds';
  static const String bestValueBadge = 'BEST VALUE';
  static const String maybeLater = 'Maybe later';
  static const String retry = 'Retry';

  // Email login (More login options).
  static const String emailLoginTitle = 'Login with Email';
  static const String emailLoginSubtitle =
      "Enter your email and we'll send you a 6-digit code";
  static const String emailLabel = 'Email address';
  static const String emailHint = 'you@example.com';
  static const String emailRequired = 'Please enter your email address';
  static const String emailInvalid = 'Enter a valid email address';
  static const String sendOtp = 'Send OTP';
  static const String otpTitle = 'Verify your email';
  static String otpSubtitle(String email) =>
      'Enter the 6-digit code sent to $email';
  static const String verifyOtp = 'Verify OTP';
  static const String otpIncomplete = 'Enter all 6 digits';
  static const String otpDidntGet = "Didn't get the code?";
  static const String resendOtp = 'Resend OTP';
  static const String otpResent = 'A new code was sent';
  static const String useAnotherEmail = 'Use a different email';

  // Real video calls (Agora).
  static const String realCallCalling = 'Calling…';
  static const String realCallWaiting = 'Waiting for an answer';
  static const String realCallConnecting = 'Connecting…';
  static const String realCallEnded = 'Call ended';
  static const String realCallCancelled = 'Call cancelled';
  static const String realCallDeclined = 'The host declined the call';
  static const String realCallNoAnswer = 'The host did not answer';
  static const String realCallFailed = "Couldn't start the call. Try again.";
  static const String realCallPermissionNeeded =
      'Camera and microphone permission is needed for video calls';
  static const String realCallOutOfDiamonds =
      'Your diamonds ran out. The call ended.';
  static const String realCallConnectionLost = 'Call ended: connection lost';

  // Logout (Profile menu).
  static const String logoutMenu = 'Logout';
  static const String logoutTitle = 'Logout?';
  static const String logoutMessage =
      'Are you sure you want to logout? You will need to log in again to '
      'continue.';
  static const String logoutCancel = 'Cancel';
  static const String logoutConfirm = 'Logout';

  // Delete account (Profile menu).
  static const String deleteAccountMenu = 'Delete account';
  static const String deleteAccountTitle = 'Delete account?';
  static const String deleteAccountMessage =
      'This will permanently delete your account and all its data. This '
      'action cannot be undone.';
  static const String deleteAccountCancel = 'Cancel';
  static const String deleteAccountConfirm = 'Delete';
  static const String deleteAccountFailed =
      'Could not delete your account. Please try again.';

  // Exit App dialog (back pressed on Home).
  static const String exitAppMessage = 'Are you sure you want to exit the app?';
  static const String exitAppYes = 'Yes';
  static const String exitAppNo = 'No';

  // Partner Offline dialog (a call is started with isOnline == false).
  static const String partnerOfflineMessage = 'Partner is currently offline.';
  static const String partnerOfflineOk = 'OK';

  /// Message on Profile Details could not find the chat (network/API).
  static const String chatOpenFailed =
      'Could not open the chat. Please try again.';
  static const String videoUnavailable = 'Video unavailable';
  static const String chatImageUnavailable = 'Image unavailable';
  static const String loadMoreFailed = "Couldn't load more. Tap to retry";

  static const String online = 'Online';
  static const String offline = 'Offline';
  static const String message = 'Message';
  static const String callMe = 'Call Me';
  static const String callAvailability = 'Available for a call';
  static const String languages = 'Languages';
  static const String aboutMe = 'About Me';
  static const String minutesUnit = 'minutes';
  static const String forLabel = 'for';
  static const String diamonds = 'diamonds';

  static const String messagesTitle = 'Messages 💌';
  static const String messagesSubtitle = 'Good conversations begin here';
  static const String sampleChats = 'Sample chat conversations only';
  static const String noChats = 'No chats yet';
  static const String noChatsHint = 'Pull down to refresh';
  static const String noMessages = 'No messages yet';
  static const String noMessagesHint = 'Your calls and messages appear here';
  static const String callRejected = 'Rejected';
  static const String callMissed = 'Missed';
  static const String callVideo = 'Video call';
  static const String chatInputHint = 'Type a message…';
  static const String chatCallRate = '2,100 / Min';
  static const String attachImage = 'Attach a photo';

  /// Sending an image before any message has created the conversation yet
  /// (the image API needs an existing conversation; unlike text, there is
  /// no "create by partnerId" variant for images).
  static const String chatImageNeedsConversation =
      'Send a text message first to start this chat.';

  static const String walletTitle = 'My wallet ✨';
  static const String walletSubtitle = 'Make every connection count';
  static const String balanceLabel = 'Available coin balance';
  static const String balanceHint = 'Coins can unlock premium video calls';
  static const String getMoreCoins = 'Get more coins';
  static const String demoPurchases = 'Demo purchases only';
  static const String myWalletTitle = 'My Wallet';
  static const String yourDiamonds = 'Your Diamonds';
  static const String diamondsBalanceHint =
      'Use diamonds for video calls, chats and unlock premium features.';
  static const String chooseDiamondPack = 'Choose a Diamond Pack';
  static const String noDiamondPacks = 'No diamond packs available';
  static String percentOff(int percent) => '$percent% Off';
  static const String pricingNote =
      'Indicative product pricing: video calling 20 coins/min, text chat free. '
      'Tapping a price adds demo coins only; no money is charged.';

  static const String profileTitle = 'My space ✨';
  static const String profileSubtitle = 'Your account, your comfort';
  static const String guestName = 'Guest explorer';
  static const String guestMeta = 'Demo account • Age 18+';
  static const String guestBadge = 'Guest account';
  static const String memberBadge = 'Member';
  static const String coinBalanceLabel = 'Diamond balance';
  static const String favoritesLabel = 'Favorites';
  static const String accountDetails = 'Account details';
  static const String userIdLabel = 'User ID';
  static const String accountTypeLabel = 'Account type';
  static const String memberSinceLabel = 'Member since';
  static const String idCopied = 'User ID copied';
  static const String noFavorites = 'No favorites yet';
  static const String noFavoritesHint =
      'Tap the heart on a profile in Discover to save it here.';
  static const String profileLoadFailed = "Couldn't load your account";
  static const String editProfileTitle = 'Edit profile';
  static const String saveChanges = 'Save changes';
  static const String changePhoto = 'Tap to choose a photo from your gallery';
  static const String nameLabel = 'Name';
  static const String ageLabel = 'Age (optional)';
  static const String nameRequired = 'Please enter your name';
  static const String nameTooLong = 'Name can be up to 40 characters';
  static const String ageInvalid = 'Enter an age between 18 and 99';
  static const String profileUpdated = 'Profile updated';
  static const String ageShort = 'Age';
  static const String favoritesTitle = 'My favorites';
  static const String favoritesLoadFailed = "Couldn't load your favorites";
  static const String partnerDetailsLoadFailed = "Couldn't load this profile";
  static const String viewFavorites = 'View all';
  static const String profileFootnote =
      'Crush Calls © UI concept • Interactions are simulations';

  // Report & Block a partner (profile details header menu, and after a
  // call ends).
  static const String reportAction = 'Report';
  static const String blockAction = 'Block';
  static const String reportOrBlockAction = 'Report / Block';
  static String reportPartnerTitle(String name) => 'Report $name?';
  static const String reportPartnerSubtitle =
      "Tell us what happened. Our team will review it; this doesn't block "
      'them.';
  static const String reportReasonLabel = 'Reason';
  static const String reportReasonHint = 'Select a reason';
  static const String reportOtherReasonLabel = 'Please specify (required)';
  static const String reportOtherReasonHint = 'Tell us what happened…';
  static const String reportPartnerCancel = 'Cancel';
  static const String reportPartnerSubmit = 'Submit';
  static const String reportPartnerSuccess =
      'Thanks, our team will review this.';
  static const String reportPartnerAlreadyTitle = 'Already reported';
  static const String reportPartnerAlreadyMessage =
      "You've already reported this user and it's under review.";
  static const String reportPartnerFailed =
      'Could not submit your report. Please try again.';
  static const String reportPartnerClose = 'Got it';

  static String blockPartnerTitle(String name) => 'Block $name?';
  static const String blockPartnerMessage =
      "They won't be able to call or message you, gift you, or say hello "
      "to you again, and they won't appear in Discover. This can't be "
      'undone yet.';
  static const String blockPartnerCancel = 'Cancel';
  static const String blockPartnerConfirm = 'Block';
  static String blockPartnerSuccess(String name) => '$name is blocked';
  static const String blockPartnerFailed =
      'Could not block this partner. Please try again.';
}
