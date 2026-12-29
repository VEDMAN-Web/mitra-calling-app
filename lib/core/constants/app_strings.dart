class AppStrings {
  AppStrings._();

  static const String appName = 'Crush Call';
  static const String appTitle = 'Crush Call : Partner App';
  static const String partner = 'Partner';
  static const String continueLabel = 'Continue';
  static const String save = 'Save';

  static String todaysStatusText(int minutes, int calls) =>
      'You were online for $minutes minutes and completed $calls calls';

  // 01 Splash
  // Gift UI disabled:
  // static const String splashTagline =
  //     'Daily attendance pay\n+ bonus from gifts';
  // static const String splashFooter =
  //     'Go online. Talk to users. Track your gift bonus.';
  static const String splashTagline = 'Daily attendance pay';
  static const String splashFooter = 'Go online. Talk to users.';

  // 02 Quick login
  static const String loginTitle = 'Partner login';
  static const String loginSubtitle =
      'Sign in with your email to mark attendance, go online and start '
      'taking calls.';
  static const String emailHint = 'Enter email address';
  // Gift UI disabled:
  // static const String loginFooter =
  //     'Your earnings include daily pay + 50% of gift value received from users.';
  static const String loginFooter = 'Your earnings include daily pay.';
  static const String emailRequired = 'Please enter your email address';
  static const String invalidEmail = 'Enter a valid email address';

  // 03 Become a partner
  static const String welcome = 'Welcome';
  static const String becomeA = 'Become a ';
  static const String mitraPartner = 'Crush Call Partner';
  // Gift UI disabled:
  // static const String becomeSubtitle =
  //     'You will be paid a fixed daily amount for showing up and talking to '
  //     'users. Gifts bring extra bonus.';
  static const String becomeSubtitle =
      'You will be paid a fixed daily amount for showing up and talking to '
      'users.';
  static const String fixedDailyPay = 'Fixed daily pay';
  static const String fixedDailyPayDesc =
      'Attendance-based payout handled directly by Crush Call';
  static const String giftBonus50 = '50% gift bonus';
  static const String giftBonus50Desc =
      'Keep half of the value of gifts sent by users';
  static const String kpisTracked = 'KPIs tracked daily';
  static const String kpisTrackedDesc =
      'Calls completed, talk time and average duration';
  static const String startRegistration = 'Start registration';

  // 04 Create profile
  static const String createProfile = 'Create your profile';
  static const String createProfileSubtitle =
      'This is what users will see when you go online.';
  static const String displayName = 'Display name';
  static const String age = 'Age';
  static const String ageHint = 'You must be 18 or older to join as a partner';
  static const String ageRequired = 'Please enter your age';
  static const String ageMinimum = 'You must be 18 or older';
  static const String languages = 'Languages';
  static const String languageRequired = 'Please select at least one language';
  static const String aboutYou = 'About you';
  static const String profileNote =
      'Keep your profile genuine. Real photos and clear bios help improve '
      'call performance.';
  static const String previewVideo = 'Preview video';
  static const String previewVideoHint =
      'A short clip shown on your card (from gallery only)';
  static const String previewVideoSelected = 'Preview video selected';
  static const String uploadingPreviewVideo = 'Checking your video…';
  static const String processingPreviewVideo = 'Checking your video…';
  static const String previewVideoFailed =
      "Couldn't process your preview video. Please try again.";
  static const String previewVideoTimedOut =
      'Still processing your preview video. Please try saving again '
      'shortly.';
  static const String uploadingProfileVideos = 'Checking your videos…';
  static const String uploadingGalleryPhotos = 'Checking your photos…';
  static const String checkingPhoto = 'Checking your photo…';
  static const String checkingVideo = 'Checking your video…';
  static const String photoNotAllowed =
      'This photo is not allowed. Please choose another one.';
  static const String videoNotAllowed =
      'This video is not allowed. Please choose another one.';
  static String multiVideoNotAllowed(String serverMessage) =>
      serverMessage.trim().isEmpty
      ? 'One of the selected videos is not allowed. Please remove the bad '
            'file and upload again.'
      : '$serverMessage. Please remove the bad file and upload again.';
  static String multiPhotoNotAllowed(String serverMessage) =>
      serverMessage.trim().isEmpty
      ? 'One of the selected photos is not allowed. Please remove it and '
            'upload again.'
      : '$serverMessage. Please remove the bad file and upload again.';
  static const String previewVideoRequired = 'Please add a preview video';
  static const String previewVideoCardHint =
      'Short intro clip shown on your profile card (1 video)';
  static const String addPreviewVideo = 'Add preview video';
  static const String replacePreviewVideo = 'Replace';
  static const String tapToPreviewVideo = 'Tap play to preview';
  static const String previewVideoReady = 'Ready';
  static const String previewVideoProcessing = 'Processing';
  static const String previewVideoFailedBadge = 'Failed';
  static const String previewVideoUploaded = 'Preview video uploaded';
  static const String previewVideoDeleted = 'Preview video deleted';
  static const String deletePreviewVideoTitle = 'Delete preview video?';
  static const String deletePreviewVideoMessage =
      'This will remove your preview video from your profile card.';
  static const String editProfileVideosHint =
      'Showcase videos on your profile. Tap play to watch or remove anytime.';
  static const String addVideo = 'Add video';
  static const String uploadingVideo = 'Uploading video…';
  static const String deletingVideo = 'Removing video…';
  static const String profileVideoUploaded = 'Video added to your profile';
  static const String profileVideoDeleted = 'Video removed from your profile';
  static const String deleteVideoTitle = 'Delete video?';
  static String deleteVideoMessage(int number) =>
      'Video #$number will be permanently removed from your profile.';
  static const String delete = 'Delete';
  static const String videosLoadFailed = 'Could not load videos.';
  static String fileTooLarge(String label, num maxMb) {
    final formatted = maxMb == maxMb.roundToDouble()
        ? '${maxMb.toInt()}'
        : '$maxMb';
    return '$label is too large. Please choose a file under $formatted MB.';
  }
  static const String profileVideos = 'Profile videos';
  static const String profileVideosHint = 'Add exactly 3 videos from gallery';
  static const String profileVideosRequired = 'Please add all 3 videos';
  static const String galleryPhotos = 'Gallery photos';
  static const String galleryPhotosHint = 'Add 3 to 5 photos from gallery';
  static const String galleryPhotosRequired = 'Add at least 3 photos';
  static const String videoPickFailed = 'Couldn’t open your videos';

  // 05 Identity verification
  static const String identityVerification = 'Identity verification';
  static const String verifyIdentity = 'Verify your identity';
  static const String verifyIdentitySubtitle =
      'Required before you can go online and appear in the user app.';
  static const String proofOfAge = 'Proof of age (18+)';
  static const String proofOfAgeDesc = 'Valid ID for age verification';
  static const String selfieVerification = 'Selfie verification';
  static const String selfieVerificationDesc = 'Match your selfie with your ID';
  static const String partnerApproval = 'Partner approval';
  static const String partnerApprovalDesc =
      'Needed before going online and getting attendance pay';
  static const String privacyTitle = 'Your information stays private';
  static const String privacyDesc =
      'Documents are used only for verification and admin review.';
  static const String startVerification = 'Start verification';

  // 06 Upload ID
  static const String uploadIdProof = 'Upload ID proof';
  static const String chooseYourId = 'Choose your ID';
  static const String chooseYourIdSubtitle =
      'Use a valid government document for age and identity verification.';
  static const String uploadDocumentPhoto = 'Upload document photo';
  static const String uploadDocumentHint = 'Clear and readable • JPG or PNG';
  static const String idDocumentSelected = 'ID document selected';
  static const String tapToUpload = 'Tap to choose a photo';
  static const String tapToUploadVideo = 'Tap to choose a video';
  static const String uploadIdNote =
      'Once approved, your account can be switched online from the dashboard.';

  // 07 Selfie
  static const String takeSelfie = 'Take a quick selfie';
  static const String takeSelfieSubtitle =
      'Make sure your face is clearly visible for admin approval.';
  static const String selfieTip =
      'Find a bright place and look straight ahead.';
  static const String selfieDemoNote =
      'Tap the button to open your front camera';

  // 08 Application status
  static const String applicationStatus = 'Application status';
  static const String verificationInReview = 'Verification in review';
  static const String verificationInReviewDesc =
      'Once approved, you can set yourself online, receive calls and become '
      'eligible for daily attendance pay.';
  static const String profileSubmitted = 'Profile submitted';
  static const String documentsUploaded = 'Documents uploaded';
  static const String underReview = 'Under review';
  static const String done = 'Done';
  static const String pending = 'Pending';
  static const String weWillNotify = 'We’ll notify you';
  static const String weWillNotifyDesc =
      'Approval is required before your profile becomes visible to users.';
  static const String viewSubmittedProfile = 'View submitted profile';

  // 09 Dashboard
  static const String hiPrefix = 'Hi ';
  static const String readyForToday = 'You’re ready for today';
  static const String youAreOnline = 'You’re Online';
  static const String youAreOffline = 'You’re Offline';
  static const String todaysFixedPay = 'Today’s fixed pay';
  static const String fixedPayNote =
      'Attendance marked • settled by Crush Call directly';
  static const String todaysGiftBonus = 'Today’s gift bonus';
  static const String todaysKpis = 'Today’s KPIs';
  static const String callsCompleted = 'Calls completed';
  static const String totalTalkTime = 'Total talk time';
  static const String avgCallDuration = 'Avg call duration';
  static const String totalDayPayout = 'Total day payout: ';
  // Gift UI disabled:
  // static const String totalDayPayoutDesc =
  //     'Fixed pay + gift bonus. Final settlement is done directly by your '
  //     'team, not through app withdrawal.';
  static const String totalDayPayoutDesc =
      'Final settlement is done directly by your '
      'team, not through app withdrawal.';

  // Bottom navigation
  static const String navHome = 'Home';
  static const String navUsers = 'Users';
  static const String navChats = 'Chats';
  static const String navRewards = 'Rewards';
  static const String navMe = 'Me';

  // Users tab
  static const String users = 'Users';
  static const String noUsers = 'No users to call right now';
  static const String seeAll = 'See all';

  // 10 Chats
  static const String chats = 'Chats';
  static const String filterAll = 'All';
  static const String filterUnread = 'Unread';
  static const String filterCalls = 'Calls';
  static const String noChats = 'No chats here yet';
  static const String tipPrefix = 'Tip: ';
  static const String chatsTip =
      'New calls and time spent on calls are tracked by admin for daily KPI '
      'measurement.';

  // 11 Chat + call request
  static const String online = 'Online';
  static const String today = 'Today';
  static const String videoCallRequest = 'Video Call Request';
  static const String videoCallRequestDesc =
      'User request received • tap to join';
  static const String later = 'Later';
  static const String accept = 'Accept';
  static const String rememberPrefix = 'Remember: ';
  static const String rememberText =
      'Going on more completed calls and staying longer improves your KPI '
      'performance for the day.';
  static const String typeMessage = 'Type a message...';

  // 12 Incoming call
  static const String decline = 'Decline';

  // 13 Live video call
  static const String mute = 'Mute';
  static const String end = 'End';

  // 14 Gift rewards
  static const String giftRewards = 'Gift rewards';
  static const String giftShareToday =
      'Bonus earned from gifts received today';
  static const String giftValue = 'Gift value';
  static const String totalGifts = 'Total gifts';
  static const String valuePrefix = 'value ';

  // 15 Payout summary
  static const String dailyPayoutSummary = 'Daily payout summary';
  static const String forPrefix = 'For ';
  static const String totalSuffix = ' total';
  static const String giftBonusEarned = 'Gift bonus earned';
  static const String finalDayPayout = 'Final day payout';
  static const String averageCallDuration = 'Average call duration';
  static const String minutes = 'minutes';
  static const String noWithdrawals = 'No in-app withdrawals';
  static const String noWithdrawalsDesc =
      'Partners do not cash out through the app. Crush Call settles the total '
      'directly in person based on your attendance pay.';
  static const String settlementMethod = 'Settlement method';
  static const String settlementMethodDesc =
      'Handled directly by your operations/admin team';
  static const String kpiTracking = 'KPI tracking';
  static const String kpiTrackingDesc =
      'Admin panel measures calls per day, total talk time and overall '
      'durations';
  static const String attendanceEligible = 'Attendance eligible';
  static const String attendanceEligibleDesc =
      'You were online and active today';

  // 16 Profile
  static const String myProfile = 'My profile';
  static const String settings = 'Settings';
  static const String posts = 'Posts';
  static const String reels = 'Reels';
  static const String calls = 'Calls';
  static const String post = 'Post';
  static const String reel = 'Reel';
  static const String noPostsYet = 'No Posts Yet';
  static const String noReelsYet = 'No Reels Yet';
  static const String verifiedPartner = 'Verified Partner';
  static const String partnerIdPrefix = 'Partner ID • ';
  static const String editProfile = 'Edit profile';
  static const String editProfileDesc = 'Photos, bio and languages';
  static const String verificationStatus = 'Verification status';
  static const String verificationStatusDesc =
      'Approved and eligible to go online';
  static const String kpiPayoutPolicy = 'KPI & payout policy';
  static const String kpiPayoutPolicyDesc =
      'Calls, talk time and attendance pay rules';
  static const String availabilitySettings = 'Availability settings';
  static const String availabilitySettingsDesc =
      'Go online / offline and notification preferences';
  static const String blockedUsers = 'Blocked users';
  static const String noBlockedUsers = 'You haven’t blocked anyone.';
  static const String safetyInfo =
      'To report or block someone, open your chat with them and tap the ⋮ '
      'menu. Blocked users can’t call or message you, and they are never '
      'told they were blocked.';
  static String blockedOn(String date) => 'Blocked on $date';
  static const String unblock = 'Unblock';
  static const String unblockTitle = 'Unblock this user?';
  static String unblockMessage(String name) =>
      '$name will be able to call and message you again.';
  static const String block = 'Block';
  static const String blockUser = 'Block user';
  static const String reportUser = 'Report user';
  static String blockTitle(String name) => 'Block $name?';
  static const String blockMessage =
      'They won’t be able to call or message you, and they won’t be told '
      'you blocked them.';
  static const String userBlocked = 'User blocked';
  static String reportTitle(String name) => 'Report $name';
  static const String reportSubtitle =
      'Tell us what happened. Our team will review it.';
  static const String reportNoteHint = 'Add details (optional)';
  static const String reportReasonRequired = 'Please choose a reason';
  static const String submitReport = 'Submit report';
  static const String reportSent = 'Report sent. Thank you.';
  static const String somethingWentWrong = 'Something went wrong. Try again.';
  static const String termsConditions = 'Terms & Conditions';
  static const String termsConditionsDesc = 'Read our terms of use';
  static const String privacyPolicy = 'Privacy Policy';
  static const String privacyPolicyDesc = 'How we handle your data';
  static const String helpSupport = 'Help & Support';
  static const String helpSupportDesc = 'Get help and contact us';
  static const String pageLoadFailed =
      "Couldn't load this page. Check your connection and try again.";
  static const String helpSafety = 'Help & safety';
  static const String helpSafetyDesc =
      'Support, blocked users and reporting tools';
  static const String todaysStatus = 'Today’s status ';
  static const String verificationInReviewShort =
      'Documents under admin review';
  static const String verificationNotSubmittedDesc =
      'Submit your ID to get verified';
  static const String verificationRejectedDesc =
      'Rejected • tap to submit again';
  static const String notVerified = 'Not verified';
  static const String verificationRejectedBadge = 'Verification rejected';
  static const String walletPayouts = 'Wallet & payouts';
  static const String walletPayoutsDesc =
      'Balance, withdrawals and payout details';
  static const String logout = 'Log out';
  static const String logoutDesc = 'Sign out of this device';
  static const String logoutConfirm = 'Log out of Crush Call Partner?';
  static const String logoutConfirmDesc =
      'You will need to verify your phone number again to sign in.';
  static const String loggedOut = 'You have been logged out';
  static const String deleteAccount = 'Delete account';
  static const String deleteAccountDesc =
      'Permanently remove your account and data';
  static const String deleteAccountConfirm = 'Delete your account?';
  static const String deleteAccountConfirmDesc =
      'Your profile, photos, videos and account data will be permanently '
      'deleted. This cannot be undone.';
  static const String cancel = 'Cancel';

  // Common states
  static const String retry = 'Retry';
  static const String sessionExpired =
      'Your session has expired. Please log in again.';
  static const String loadFailed = 'Couldn’t load this. Please try again.';

  // OTP
  static const String verifyOtp = 'Verify OTP';
  static const String enterOtp = 'Enter the 6-digit code';
  static const String otpSentTo = 'We sent it to ';
  static const String editEmail = 'Edit';
  static const String didntGetCode = 'Didn’t get the code? ';
  static const String resendIn = 'Resend OTP in ';
  static const String resendOtp = 'Resend OTP';
  static const String verify = 'Verify';
  static const String invalidOtp = 'Enter the 6-digit OTP';
  static const String otpResent = 'A new OTP has been sent';

  // Profile & verification
  static const String profileSaved = 'Profile saved';
  static const String addPost = 'Add Post';
  static const String addReel = 'Add Reel';
  static const String postUploaded = 'Post added';
  static const String reelUploaded = 'Reel added';
  static const String uploadingPosts = 'Checking your photo…';
  static const String uploadingReel = 'Checking your video…';
  static const String photoPickFailed = 'Couldn’t open your photos';
  static const String cameraFailed = 'Couldn’t open the camera';
  static const String missingIdDocument =
      'Please upload your ID document first';
  static const String verificationSubmitted = 'Documents submitted for review';
  static const String verificationApproved = 'Verification approved';
  static const String verificationApprovedDesc =
      'You can now go online, receive calls and earn daily attendance pay.';
  static const String verificationRejected = 'Verification rejected';
  static const String verificationRejectedLongDesc =
      'Your documents could not be approved. Please submit a clear ID and '
      'selfie again.';
  static const String submitAgain = 'Submit documents again';

  // Dashboard
  static const String nowOnline = 'You’re online now';
  static const String nowOffline = 'You’re offline now';
  static String fromGifts(String value, int count) =>
      'From $value across $count ${count == 1 ? 'gift' : 'gifts'}';

  // Gifts
  static const String giftHistory = 'Gift history';
  static const String noGiftsYet =
      'No gifts yet. Gifts from users will show up here.';

  // Chats & calls
  static const String noCalls = 'No calls yet';
  static const String noMessages = 'No messages in this chat yet';
  static const String callLogAnswered = '📞 Call';
  static String callLogAnsweredFor(String duration) => '📞 Call • $duration';
  static const String callLogMissed = '📞 Missed call';

  // Chat images.
  static const String imageMessagePreview = '📷 Photo';
  static String imageTooLarge([num maxMb = 3]) {
    final label = maxMb % 1 == 0 ? '${maxMb.toInt()}' : '$maxMb';
    return 'Image must be under $label MB';
  }
  static const String imageUnavailable = 'Image unavailable';
  static const String imagePickFailed =
      'Could not open the camera or gallery. Check app permissions.';

  // Video calls.
  static const String incomingCall = 'Incoming call';
  static const String mitraVideoCall = 'Crush Call video call';
  static const String speaker = 'Speaker';
  static const String flip = 'Flip';
  static const String camera = 'Camera';
  static const String cameraIsOff = 'Camera is off';
  static const String micMuted = 'Muted';
  static const String react = 'React';
  static const String callConnecting = 'Connecting…';
  static const String callReconnecting = 'Reconnecting…';
  static String callWaitingFor(String name) => 'Waiting for $name to join…';
  static String callMissedFrom(String name) => 'Missed call from $name';
  static String callEndedAfter(String duration) => 'Call ended • $duration';
  static const String callEndedOutOfDiamonds =
      'Call ended: the user ran out of diamonds';
  static const String callEndedConnectionLost =
      'Call ended: the connection was lost';
  static const String callPermissionsNeeded =
      'Allow camera and microphone access to answer video calls.';
  static const String callLogDeclined = '📞 Declined call';
  static const String callCompleted = 'Completed';
  static const String callMissed = 'Missed';
  static const String callDeclined = 'Declined';
  static const String callOngoing = 'Ongoing';
  static const String callPending = 'Requested';
  static const String videoCall = 'Video call';

  // Outgoing calls (Users tab)
  static const String callPermissionsNeededToStart =
      'Allow camera and microphone access to start video calls.';
  static const String callingEllipsis = 'Calling…';
  static String callNoAnswerFrom(String name) => '$name didn’t answer';
  static const String callCancel = 'Cancel';
  static const String userBusyTitle = 'User is Busy';
  static String userBusyMessage(String name) =>
      '$name is busy right now and couldn’t pick up. Please try again in a little while.';
  static const String userBusyAction = 'Got it';

  // Payout summary
  static const String walletAvailable = 'Wallet available';
  static const String walletPending = 'Wallet pending';

  // Wallet
  static const String wallet = 'Wallet';
  static const String availableBalance = 'Available to withdraw';
  static const String pendingLabel = 'Pending withdrawal';
  static const String earnedToday = 'Earned today';
  static const String todayEarningsNote =
      'Today’s earnings become withdrawable the next day.';
  static const String withdraw = 'Withdraw';
  static const String withdrawMoney = 'Withdraw money';
  static const String amountHint = 'Amount in ₹';
  static const String requestWithdrawal = 'Request withdrawal';
  static const String withdrawalRequested =
      'Withdrawal request submitted! Admin will process it shortly.';
  static const String withdrawalProcessing =
      'Payout is being processed automatically via RazorpayX.';
  static const String withdrawalPaidSuccess = 'Payment sent successfully!';
  static const String invalidAmount = 'Enter a valid amount';
  static const String minWithdrawalError = 'Minimum withdrawal amount is ₹500.';
  static const String exceedsBalanceError =
      'Amount exceeds your available balance.';
  static const String payoutNotApprovedError =
      'Please add or update your UPI/Bank payout details first';
  static const String activeWithdrawalError =
      'You already have a withdrawal request waiting';
  static const String goToPayoutDetails = 'Payout details';
  static String maxWithdrawal(String amount) => 'Available: $amount';
  static const String payoutDetails = 'Payout details';
  static const String addPayoutDetails = 'Add payout details';
  static const String addPayoutDetailsPrompt =
      'Add UPI or Bank Account to receive payouts.';
  static const String addPayoutDetailsDesc =
      'Add UPI or bank details to withdraw your earnings';
  static const String edit = 'Edit';
  static const String editPayoutDetails = 'Edit details';
  static const String updateAndResubmit = 'Update & Resubmit';
  static const String transactions = 'Transactions';
  static const String withdrawals = 'Withdrawals';
  static const String noTransactions = 'No wallet activity yet';
  static const String noWithdrawalRequests = 'No withdrawal requests yet';
  static const String statusPending = 'Pending';
  static const String statusRequestedPending = 'Requested / Pending';
  static const String statusProcessing = 'Processing';
  static const String statusApproved = 'Approved ✓';
  static const String statusRejected = 'Rejected';
  static const String statusPaid = 'Paid ✓';
  static const String razorpayxProcessingNote =
      'RazorpayX transfer in progress';
  static const String withdrawalRefundedNote =
      'Amount has been refunded to your wallet';
  static const String copyUtr = 'Copy';
  static const String utrCopied = 'UTR copied';

  // Payout account
  static const String payoutMethod = 'Payout method';
  static const String upiId = 'UPI ID';
  static const String upiHint = 'name@bank';
  static const String invalidUpiError = 'Enter a valid UPI ID (e.g. name@bank)';
  static const String accountHolder = 'Account holder name';
  static const String accountNumber = 'Account number';
  static const String ifsc = 'IFSC code';
  static const String invalidIfscError = 'Enter a valid 11-character IFSC code';
  static const String panOptional = 'PAN (optional)';
  static const String invalidPanError =
      'Enter a valid 10-character PAN (e.g. ABCDE1234F)';
  static const String payoutRejectedUpdatePrompt =
      'Please update your payout details below to continue withdrawing.';
  static const String payoutSaved = 'Payout details saved';
  static const String savePayoutDetails = 'Save payout details';

  // Live earnings & notifications
  static String callEarned(String amount) => 'Earned $amount';
  static String giftSentTitle(String from, String emoji, String name) =>
      from.isNotEmpty ? '$from sent $emoji $name' : '$emoji $name received!';
  static String giftBonusAmount(String bonus) => '+$bonus';
  static const String payoutRejectedNotice = 'Your payout details were rejected';
  static const String withdrawalPaidNotice =
      'Your withdrawal has been paid!';
  static const String withdrawalRejectedNotice =
      'Withdrawal rejected. Amount has been refunded to your wallet.';

  // First-time Home spotlight tour
  static const String tourSkip = 'Skip';
  static const String tourBack = 'Back';
  static const String tourNext = 'Next';
  static const String tourDone = 'Got it';
  static const String tourOnlineTitle = 'Go online for calls';
  static const String tourOnlineDesc =
      'Switch this on whenever you are ready to receive video calls and chat requests.';
  static const String tourGiftTitle = 'Today\'s gift bonus';
  static const String tourGiftDesc =
      'Tap here to track your daily gift bonus and view reward details.';
  static const String tourUsersTitle = 'Users';
  static const String tourUsersDesc =
      'Browse available users and tap to start a video call anytime.';
  static const String tourChatsTitle = 'Chats & Calls';
  static const String tourChatsDesc =
      'Read and reply to user messages or check your call history here.';
  static const String tourProfileTitle = 'Profile & Wallet';
  static const String tourProfileDesc =
      'Update your profile, check your wallet balance, and manage payout settings.';
}
