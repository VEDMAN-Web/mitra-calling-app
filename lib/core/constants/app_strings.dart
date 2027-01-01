import '../localization/app_language.dart';

/// Every user-facing string in the app, in English and Hindi. Reading any
/// member here returns text in the current [language] - set once at startup
/// (restored from storage) and again whenever the user picks a language in
/// the language sheet. Works from anywhere, including Blocs and other code
/// with no BuildContext.
class AppStrings {
  AppStrings._();

  static AppLanguage _language = AppLanguage.en;

  static AppLanguage get language => _language;

  static bool get isHindi => _language == AppLanguage.hi;

  /// Set by [LocaleBloc]. Not for use elsewhere.
  static void setLanguage(AppLanguage language) {
    _language = language;
  }

  static String _t(String en, String hi) => isHindi ? hi : en;

  // Brand names stay as written in every language.
  static const String appName = 'Crush Call';
  static String get splashTagline =>
      _t('Say hello. Start a call.', 'नमस्ते कहें। कॉल शुरू करें।');

  static String get quickLogin => _t('Quick Login', 'त्वरित लॉगिन');
  static String get termsCheckbox =>
      _t('I agree to the Terms & Conditions', 'मैं नियम और शर्तों से सहमत हूं');
  static String get agreeTitle => _t(
    'Please read and agree to the following terms',
    'कृपया निम्नलिखित शर्तें पढ़ें और सहमति दें',
  );
  static String get agreeIntro => _t('Before you start', 'शुरू करने से पहले');
  static String get agreeAgeTitle =>
      _t('Only for adults', 'केवल वयस्कों के लिए');
  static String get agreeAgeText => _t(
    'You must be 18 or older to use Crush Call.',
    'Crush Call इस्तेमाल करने के लिए आपकी उम्र 18 साल या ज़्यादा होनी चाहिए।',
  );
  static String get agreeKindTitle => _t('Be respectful', 'सम्मान से पेश आएं');
  static String get agreeKindText => _t(
    'Nudity, abuse or threats get you banned.',
    'नग्नता, गाली-गलौज या धमकी पर आपको बैन किया जाएगा।',
  );
  static String get agreeRecordedTitle =>
      _t('Live and recorded calls', 'लाइव और रिकॉर्ड की गई कॉल');
  static String get agreeRecordedText => _t(
    'Some calls are video messages recorded earlier.',
    'कुछ कॉल पहले से रिकॉर्ड किए गए वीडियो मैसेज हैं।',
  );
  static String get userAgreement => _t('User agreement', 'उपयोगकर्ता समझौता');
  static String get privacyPolicy => _t('Privacy Policy', 'गोपनीयता नीति');
  static String get and => _t('and', 'और');
  static String get agreeAndContinue =>
      _t('Agree and continue', 'सहमत हों और जारी रखें');
  static String get moreLoginOptions =>
      _t('More login options', 'अधिक लॉगिन विकल्प');
  static String get loginHeadline => _t(
    'Meet someone new\nin one tap',
    'एक टैप में\nकिसी नए से मिलें',
  );
  static String get consentNote =>
      _t('18+ · Respect and consent first', '18+ · सम्मान और सहमति पहले');

  static String get permissionsTitle =>
      _t('Permissions needed', 'अनुमतियां आवश्यक हैं');
  static String get continueLabel => _t('Continue', 'जारी रखें');
  static String get notNow => _t('Not now', 'अभी नहीं');

  static String get sayHello => _t('Say hello', 'नमस्ते कहें');
  /// Marks a ringing call whose video was recorded earlier.
  static String get recordedVideo =>
      _t('Video message daily', 'रोज़ का वीडियो मैसेज');
  static String get incomingCall => _t('Incoming call', 'आने वाली कॉल');
  static String recordedCallPrice(int diamonds, int minutes) => _t(
    '$diamonds diamonds for $minutes min',
    '$minutes मिनट के लिए $diamonds डायमंड',
  );
  static String get recordedCallPriceUnavailable => _t(
    'This call uses diamonds. The price is not available right now.',
    'इस कॉल में डायमंड लगते हैं। कीमत अभी उपलब्ध नहीं है।',
  );
  static String get callAccept => _t('Accept', 'स्वीकार करें');
  static String get callDecline => _t('Decline', 'अस्वीकार करें');
  static String get videoCallLabel =>
      _t('Crush Call video call', 'Crush Call वीडियो कॉल');
  static String get videoCallConnectionFailed => _t(
    "Couldn't connect the video call. Try again.",
    'वीडियो कॉल कनेक्ट नहीं हो सकी। फिर से कोशिश करें।',
  );
  static String get videoCallConnecting =>
      _t('Connecting…', 'कनेक्ट हो रहा है…');
  static String get videoCallVideoUnavailable => _t(
    "Partner's video is unavailable",
    'पार्टनर का वीडियो उपलब्ध नहीं है',
  );
  static String get videoCallCameraOff => _t('Camera off', 'कैमरा बंद है');
  static String get callMute => _t('Mute', 'म्यूट करें');
  static String get callUnmute => _t('Unmute', 'अनम्यूट करें');
  static String get callSpeaker => _t('Speaker', 'स्पीकर');
  static String get callFlip => _t('Flip', 'कैमरा बदलें');
  static String get callCameraOff => _t('Cam off', 'कैमरा बंद');
  static String get callCameraOn => _t('Cam on', 'कैमरा चालू');
  static String get callEmoji => _t('Emoji', 'इमोजी');
  static String get callEnd => _t('End', 'समाप्त करें');
  static String get callMicUnavailable => _t(
    "Couldn't turn on the microphone",
    'माइक्रोफ़ोन चालू नहीं हो सका',
  );
  static String get buyDiamondsTitle => _t('Buy Diamonds', 'डायमंड खरीदें');
  static String get buyDiamondsSubtitle => _t(
    'Use them for video calls, chats and gifts.',
    'वीडियो कॉल, चैट और गिफ़्ट के लिए इस्तेमाल करें।',
  );
  /// The button under the packs: what you get and what you pay.
  static String getDiamondsFor(String diamonds, String price) => _t(
    'Get $diamonds diamonds · $price',
    '$diamonds डायमंड लें · $price',
  );
  static String get securePayment => _t(
    'Secure payment. Added to your balance right away.',
    'सुरक्षित भुगतान। तुरंत आपके बैलेंस में जुड़ेंगे।',
  );
  static String get buyDiamondsUnit => _t('Diamonds', 'डायमंड');
  static String get buyDiamondsBestValue =>
      _t('Best value', 'सर्वश्रेष्ठ मूल्य');
  static String get buyDiamondsOffSuffix => _t('% Off', '% छूट');
  static String get buyDiamondsContinue => _t('Continue', 'जारी रखें');

  // "Diamonds ran out" dialog (after the free video call).
  static String get diamondsRanOutTitle =>
      _t('Your Diamonds Ran Out!', 'आपके डायमंड खत्म हो गए!');
  static String get diamondsRanOutSubtitle => _t(
    "Your call is paused. Choose how you'd like to continue.",
    'आपकी कॉल रोक दी गई है। चुनें कि आप कैसे जारी रखना चाहते हैं।',
  );
  static String get diamondsRanOutBuy =>
      _t('Buy Diamonds & Continue', 'डायमंड खरीदें और जारी रखें');
  static String get diamondsRanOutBuyHint => _t(
    'Recharge to keep chatting without trouble.',
    'बिना किसी परेशानी के चैट जारी रखने के लिए रिचार्ज करें।',
  );
  static String get diamondsRanOutAd =>
      _t('Watch Ad to Continue', 'जारी रखने के लिए विज्ञापन देखें');
  static String get diamondsRanOutAdHint => _t(
    'Get 1 extra minute of call time',
    '1 अतिरिक्त मिनट का कॉल टाइम पाएं',
  );
  static String get diamondsRanOutFree => _t('FREE', 'मुफ़्त');
  static String get diamondsRanOutLater => _t('Talk Tomorrow', 'कल बात करें');
  static String get diamondsRanOutLaterHint => _t(
    'End this call and come back later.',
    'यह कॉल समाप्त करें और बाद में वापस आएं।',
  );

  // Same dialog, shown with the `check-eligibility` API's answer: on
  // accepting an incoming call, or when a call ends / is disconnected and
  // may continue. "Buy Diamonds & Continue" (not enough diamonds) reuses
  // the strings above; "Watch Ad to Continue" above also reuses as "Watch
  // Reward Ad" here.
  static String get eligibilityTitle =>
      _t('Want to continue the call?', 'क्या आप कॉल जारी रखना चाहते हैं?');
  static String get eligibilitySubtitle => _t(
    "Your call paused when your diamonds ran out. Choose how you'd like "
        'to continue.',
    'आपके डायमंड खत्म होने पर आपकी कॉल रुक गई। चुनें कि आप कैसे जारी रखना '
        'चाहते हैं।',
  );
  static String get eligibilitySpend =>
      _t('Spend Diamonds & Continue', 'डायमंड खर्च करें और जारी रखें');
  static String get eligibilitySpendHint => _t(
    'Resume your call using diamonds.',
    'डायमंड का उपयोग करके अपनी कॉल फिर से शुरू करें।',
  );
  static String get eligibilityAd => _t('Watch Reward Ad', 'रिवॉर्ड विज्ञापन देखें');
  static String get eligibilityAdHint => _t(
    'Watch an ad & get 1 extra min of call.',
    'एक विज्ञापन देखें और 1 अतिरिक्त मिनट की कॉल पाएं।',
  );

  // In-call 59-second "Continue Call" dialog (shown on normal calls).
  static String get continueCallTitle =>
      _t('Call Time Limit Reached', 'कॉल समय सीमा पूरी हुई');
  static String get continueCallSubtitle => _t(
    'Your 59-second call limit has been reached. Would you like to continue the call?',
    'आपकी 59 सेकंड की कॉल सीमा पूरी हो गई है। क्या आप कॉल जारी रखना चाहते हैं?',
  );
  static String get continueCallAction => _t('Continue Call', 'कॉल जारी रखें');
  static String get continueCallChecking =>
      _t('Checking balance...', 'बैलेंस जांच रहे हैं...');
  static String get endCallAction => _t('End Call', 'कॉल समाप्त करें');
  static String get continueCallInsufficient => _t(
    'Insufficient diamonds. Please buy diamonds to continue.',
    'पर्याप्त डायमंड नहीं हैं। जारी रखने के लिए डायमंड खरीदें।',
  );
  static String continueCallTimeoutHint(int seconds) => _t(
    'Ending automatically in ${seconds}s',
    '$seconds सेकंड में कॉल अपने आप समाप्त होगी',
  );

  // In-call low diamond warning dialog (real 2-way calls when <= 20 left).
  static String get lowDiamondsTitle =>
      _t('Low Diamond Balance', 'कम डायमंड शेष');
  static String lowDiamondsSubtitle(int balance) => _t(
    'You have $balance diamonds left. Do you want to continue?',
    'आपके पास $balance डायमंड बचे हैं। क्या आप कॉल जारी रखना चाहते हैं?',
  );
  static String lowDiamondsBadge(int balance) =>
      _t('$balance diamonds left', '$balance डायमंड शेष');
  static String get lowDiamondsRechargeAction =>
      _t('Recharge Diamonds', 'डायमंड रिचार्ज करें');

  // "Partner is Busy" dialog (the partner has no video to play).
  static String get hostBusyTitle => _t('Partner is Busy', 'पार्टनर व्यस्त है');
  static String get hostBusySubtitle => _t(
    "The host is currently on another call.\nHere's how you can connect.",
    'होस्ट अभी किसी और कॉल पर है।\nयहां बताया गया है कि आप कैसे जुड़ सकते हैं।',
  );
  static String get hostBusyGet => _t('Get This Host', 'इस होस्ट को पाएं');
  static String get hostBusyGetHint => _t(
    'Use 1,000 diamonds to request access to this host.',
    'इस होस्ट तक पहुंच के लिए 1,000 डायमंड का उपयोग करें।',
  );
  static const String hostBusyPrice = '1,000';
  static String get hostBusyUseDiamonds =>
      _t('Use Diamonds', 'डायमंड का उपयोग करें');
  static String get hostBusyOther => _t('Choose another Host', 'दूसरा होस्ट चुनें');
  static String get hostBusyOtherHint => _t(
    'Explore other hosts who are available now.',
    'अभी उपलब्ध अन्य होस्ट देखें।',
  );
  static String favoriteAdded(String name) =>
      _t('Added $name to favorites', '$name को पसंदीदा में जोड़ा गया');
  static String favoriteRemoved(String name) =>
      _t('Removed $name from favorites', '$name को पसंदीदा से हटाया गया');
  static String get noProfiles => _t('No profiles yet', 'अभी तक कोई प्रोफ़ाइल नहीं');
  static String get noProfilesHint =>
      _t('Pull down to refresh', 'रीफ्रेश करने के लिए नीचे खींचें');
  static String get noPacks =>
      _t('No coin packs available', 'कोई कॉइन पैक उपलब्ध नहीं है');
  static String get noPacksHint =>
      _t('Please check back soon', 'कृपया जल्द ही फिर से देखें');
  static String get tapToRetry =>
      _t('Tap to retry', 'पुनः प्रयास करने के लिए टैप करें');
  static String get purchaseTitle => _t('Get more diamonds', 'और डायमंड प्राप्त करें');
  static String get purchaseBalance => _t('diamonds', 'डायमंड');
  static String get bestValueBadge => _t('BEST VALUE', 'सर्वश्रेष्ठ मूल्य');
  static String get maybeLater => _t('Maybe later', 'शायद बाद में');
  static String get retry => _t('Retry', 'पुनः प्रयास करें');

  // Email login (More login options).
  static String get emailLoginTitle => _t('Login with Email', 'ईमेल से लॉगिन करें');
  static String get emailLoginSubtitle => _t(
    "Enter your email and we'll send you a 6-digit code",
    'अपना ईमेल दर्ज करें और हम आपको 6 अंकों का कोड भेजेंगे',
  );
  static String get emailLabel => _t('Email address', 'ईमेल पता');
  static const String emailHint = 'you@example.com';
  static String get emailRequired =>
      _t('Please enter your email address', 'कृपया अपना ईमेल पता दर्ज करें');
  static String get emailInvalid =>
      _t('Enter a valid email address', 'एक मान्य ईमेल पता दर्ज करें');
  static String get sendOtp => _t('Send OTP', 'ओटीपी भेजें');
  static String get otpTitle => _t('Verify your email', 'अपना ईमेल सत्यापित करें');
  static String otpSubtitle(String email) => _t(
    'Enter the 6-digit code sent to $email',
    '$email पर भेजा गया 6 अंकों का कोड दर्ज करें',
  );
  static String get verifyOtp => _t('Verify OTP', 'ओटीपी सत्यापित करें');
  static String get otpIncomplete => _t('Enter all 6 digits', 'सभी 6 अंक दर्ज करें');
  static String get otpDidntGet => _t("Didn't get the code?", 'कोड नहीं मिला?');
  static String get resendOtp => _t('Resend OTP', 'ओटीपी फिर से भेजें');
  static String get otpResent => _t('A new code was sent', 'एक नया कोड भेजा गया');
  static String get useAnotherEmail =>
      _t('Use a different email', 'एक अलग ईमेल का उपयोग करें');

  // Real video calls (Agora).
  static String get realCallCalling => _t('Calling…', 'कॉल हो रही है…');
  static String get realCallWaiting =>
      _t('Waiting for an answer', 'जवाब का इंतज़ार है');
  static String get realCallConnecting => _t('Connecting…', 'कनेक्ट हो रहा है…');
  static String get realCallEnded => _t('Call ended', 'कॉल समाप्त हुई');
  static String get realCallCancelled => _t('Call cancelled', 'कॉल रद्द की गई');
  static String get realCallDeclined =>
      _t('The host declined the call', 'होस्ट ने कॉल अस्वीकार कर दी');
  static String get realCallNoAnswer =>
      _t('The host did not answer', 'होस्ट ने जवाब नहीं दिया');
  static String get realCallFailed => _t(
    "Couldn't start the call. Try again.",
    'कॉल शुरू नहीं हो सकी। फिर से प्रयास करें।',
  );
  static String get realCallPermissionNeeded => _t(
    'Camera and microphone permission is needed for video calls',
    'वीडियो कॉल के लिए कैमरा और माइक्रोफ़ोन की अनुमति आवश्यक है',
  );
  static String get realCallOutOfDiamonds => _t(
    'Your diamonds ran out. The call ended.',
    'आपके डायमंड खत्म हो गए। कॉल समाप्त हो गई।',
  );
  static String keepTalkingTitle(String name) => name.isEmpty
      ? _t('Keep talking', 'बात जारी रखें')
      : _t('Keep talking to $name', '$name से बात जारी रखें');
  static String get keepTalkingHint => _t(
    'Your free call is over. Add diamonds to call again.',
    'आपकी मुफ़्त कॉल पूरी हो गई। फिर से कॉल करने के लिए डायमंड जोड़ें।',
  );
  static String freeTrialBanner([int seconds = 30]) =>
      _t('${seconds}s Free Call', '$seconds सेकंड मुफ़्त कॉल');
  static String freeTrialEndedPrompt([int seconds = 30]) => _t(
    'Free ${seconds}s trial ended — Recharge diamonds to continue calling.',
    '$seconds सेकंड का मुफ़्त ट्रायल समाप्त हुआ — कॉल जारी रखने के लिए डायमंड रिचार्ज करें।',
  );
  static String get realCallConnectionLost =>
      _t('Call ended: connection lost', 'कॉल समाप्त हुई: कनेक्शन टूट गया');

  // Logout (Profile menu).
  static String get logoutMenu => _t('Logout', 'लॉगआउट');
  static String get logoutTitle => _t('Logout?', 'लॉगआउट करें?');
  static String get logoutMessage => _t(
    'Are you sure you want to logout? You will need to log in again to '
        'continue.',
    'क्या आप वाकई लॉगआउट करना चाहते हैं? जारी रखने के लिए आपको फिर से '
        'लॉगिन करना होगा।',
  );
  static String get logoutCancel => _t('Cancel', 'रद्द करें');
  static String get logoutConfirm => _t('Logout', 'लॉगआउट');
  static String get logoutFailed => _t(
    'Could not log out. Please try again.',
    'लॉगआउट नहीं हो सका। कृपया फिर से प्रयास करें।',
  );

  // Delete account (Profile menu).
  static String get deleteAccountMenu => _t('Delete account', 'खाता हटाएं');
  static String get deleteAccountTitle => _t('Delete account?', 'खाता हटाएं?');
  static String get deleteAccountMessage => _t(
    'This will permanently delete your account and all its data. This '
        'action cannot be undone.',
    'इससे आपका खाता और उसका सारा डेटा स्थायी रूप से हट जाएगा। यह क्रिया '
        'पूर्ववत नहीं की जा सकती।',
  );
  static String get deleteAccountCancel => _t('Cancel', 'रद्द करें');
  static String get deleteAccountConfirm => _t('Delete', 'हटाएं');
  static String get deleteAccountFailed => _t(
    'Could not delete your account. Please try again.',
    'आपका खाता हटाया नहीं जा सका। कृपया फिर से प्रयास करें।',
  );

  // Exit App dialog (back pressed on Home).
  static String get exitAppMessage =>
      _t('Are you sure you want to exit the app?', 'क्या आप वाकई ऐप से बाहर निकलना चाहते हैं?');
  static String get exitAppYes => _t('Yes', 'हां');
  static String get exitAppNo => _t('No', 'नहीं');

  // Partner Offline dialog (isOnline == false or ack.error == "Partner is offline").
  static String get partnerOfflineTitle =>
      _t('Partner is Offline', 'पार्टनर ऑफ़लाइन है');
  static String get partnerOfflineMessage =>
      _t('Partner is currently offline.', 'पार्टनर अभी ऑफ़लाइन है।');
  static String get partnerOfflineSubtitle => _t(
    'This partner is currently offline. Please try again later or explore other online hosts.',
    'यह पार्टनर अभी ऑफ़लाइन है। कृपया बाद में पुनः प्रयास करें या अन्य ऑनलाइन होस्ट देखें।',
  );
  static String get partnerOfflineOk => _t('OK', 'ठीक है');

  // Partner Busy dialog (call:declined or 404 "No unwatched videos remaining").
  static String get partnerBusyTitle =>
      _t('Partner is Busy', 'पार्टनर व्यस्त है');
  static String get partnerBusySubtitle => _t(
    'This partner is currently on another call or unavailable right now.',
    'यह पार्टनर अभी किसी अन्य कॉल पर है या उपलब्ध नहीं है।',
  );
  static String get partnerBusyNoVideosSubtitle => _t(
    'This partner is busy right now. Choose another host who is ready to connect!',
    'यह पार्टनर अभी व्यस्त है। जुड़ने के लिए किसी अन्य उपलब्ध होस्ट को चुनें!',
  );
  static String get partnerBusyNoDiamondsDeducted => _t(
    'No diamonds were deducted',
    'कोई डायमंड नहीं काटा गया',
  );
  static String get partnerBusyOk =>
      _t('Choose Another Host', 'दूसरा होस्ट चुनें');

  /// Message on Profile Details could not find the chat (network/API).
  static String get chatOpenFailed => _t(
    'Could not open the chat. Please try again.',
    'चैट खोली नहीं जा सकी। कृपया फिर से प्रयास करें।',
  );
  static String get videoUnavailable =>
      _t('Video unavailable', 'वीडियो उपलब्ध नहीं है');
  static String get chatImageUnavailable =>
      _t('Image unavailable', 'इमेज उपलब्ध नहीं है');
  static String get imageNotAllowed => _t(
    'This photo is not allowed. Please choose another photo.',
    'यह फ़ोटो अस्वीकार्य है। कृपया कोई दूसरी फ़ोटो चुनें।',
  );
  static String get serverBusyRetryLater => _t(
    'Server is busy, please try again in a minute.',
    'सर्वर व्यस्त है, कृपया एक मिनट बाद फिर से प्रयास करें।',
  );
  static String chatImageTooLarge(String maxMb) => _t(
    'Image must be under $maxMb MB',
    'इमेज $maxMb MB से कम होनी चाहिए',
  );
  static String get loadMoreFailed => _t(
    "Couldn't load more. Tap to retry",
    'और लोड नहीं हो सका। पुनः प्रयास करने के लिए टैप करें',
  );

  static String get online => _t('Online', 'ऑनलाइन');
  static String get offline => _t('Offline', 'ऑफ़लाइन');
  static String get message => _t('Message', 'मैसेज');
  static String get callMe => _t('Call Me', 'मुझे कॉल करें');
  static String get giftButtonLabel => _t('Gift', 'गिफ्ट');
  static String get sendGiftTitle => _t('Send a Gift', 'गिफ्ट भेजें');
  static String get sendGiftSubtitle => _t(
    'Surprise them with a special gift',
    'उन्हें एक खास गिफ्ट से सरप्राइज दें',
  );
  static String get sendGiftAction => _t('Send Gift', 'गिफ्ट भेजें');
  static String giftSentToast(String emoji, String label) =>
      _t('$emoji $label — Gift sent!', '$emoji $label — गिफ्ट भेजा गया!');
  static String get callAvailability => _t('Available for a call', 'कॉल के लिए उपलब्ध');
  static String get languages => _t('Languages', 'भाषाएं');
  static String get aboutMe => _t('About Me', 'मेरे बारे में');
  static String get minutesUnit => _t('minutes', 'मिनट');
  static String get forLabel => _t('for', 'के लिए');
  static String get diamonds => _t('diamonds', 'डायमंड');

  static String get messagesTitle => _t('Messages 💌', 'मैसेज 💌');
  static String get messagesSubtitle =>
      _t('Good conversations begin here', 'अच्छी बातचीत यहीं से शुरू होती है');
  static String get sampleChats =>
      _t('Sample chat conversations only', 'केवल नमूना चैट बातचीत');
  static String get noChats => _t('No chats yet', 'अभी तक कोई चैट नहीं');
  static String get noChatsHint =>
      _t('Pull down to refresh', 'रीफ्रेश करने के लिए नीचे खींचें');
  static String get noMessages => _t('No messages yet', 'अभी तक कोई मैसेज नहीं');
  static String get noMessagesHint => _t(
    'Your calls and messages appear here',
    'आपकी कॉल और मैसेज यहां दिखाई देंगे',
  );
  static String get callRejected => _t('Rejected', 'अस्वीकृत');
  static String get callMissed => _t('Missed', 'मिस्ड');
  static String get callVideo => _t('Video call', 'वीडियो कॉल');
  static String get newMessage => _t('New message', 'नया मैसेज');
  static String get messageJustNow => _t('now', 'अभी');
  static String get reply => _t('Reply', 'जवाब दें');
  static String get chatPhotoMessageHint =>
      _t('Add a message (optional)', 'मैसेज जोड़ें (वैकल्पिक)');
  static String get removePhoto => _t('Remove photo', 'फ़ोटो हटाएं');
  static String get chatInputHint => _t('Type a message…', 'एक मैसेज लिखें…');
  static String get chatCallRate => _t('2,100 / Min', '2,100 / मिनट');
  static String get attachImage => _t('Attach a photo', 'एक फ़ोटो संलग्न करें');

  /// Sending an image before any message has created the conversation yet
  /// (the image API needs an existing conversation; unlike text, there is
  /// no "create by partnerId" variant for images).
  static String get chatImageNeedsConversation => _t(
    'Send a text message first to start this chat.',
    'इस चैट को शुरू करने के लिए पहले एक टेक्स्ट मैसेज भेजें।',
  );

  static String get walletTitle => _t('My wallet ✨', 'मेरा वॉलेट ✨');
  static String get walletSubtitle =>
      _t('Make every connection count', 'हर कनेक्शन को मायने रखने दें');
  static String get balanceLabel => _t('Available coin balance', 'उपलब्ध कॉइन बैलेंस');
  static String get balanceHint => _t(
    'Coins can unlock premium video calls',
    'कॉइन से प्रीमियम वीडियो कॉल अनलॉक हो सकती हैं',
  );
  static String get getMoreCoins => _t('Get more coins', 'और कॉइन प्राप्त करें');
  static String get demoPurchases => _t('Demo purchases only', 'केवल डेमो खरीदारी');
  static String get myWalletTitle => _t('Balance', 'बैलेंस');
  static String get yourDiamonds => _t('Your Diamonds', 'आपके डायमंड');
  static String get diamondsBalanceHint => _t(
    'Use them for video calls, chats and gifts.',
    'वीडियो कॉल, चैट और गिफ़्ट के लिए इस्तेमाल करें।',
  );
  static String get chooseDiamondPack => _t('Add diamonds', 'डायमंड जोड़ें');
  static String get noDiamondPacks =>
      _t('No diamond packs available', 'कोई डायमंड पैक उपलब्ध नहीं है');
  static String percentOff(int percent) => _t('$percent% Off', '$percent% छूट');
  static String get pricingNote => _t(
    'Indicative product pricing: video calling 20 coins/min, text chat free. '
        'Tapping a price adds demo coins only; no money is charged.',
    'सांकेतिक उत्पाद मूल्य: वीडियो कॉलिंग 20 कॉइन/मिनट, टेक्स्ट चैट मुफ़्त। '
        'किसी कीमत पर टैप करने से केवल डेमो कॉइन जुड़ते हैं; कोई पैसा नहीं लिया जाता।',
  );

  static String get profileTitle => _t('My space ✨', 'मेरी जगह ✨');
  static String get profileSubtitle => _t('Your account, your comfort', 'आपका खाता, आपकी सुविधा');
  static String get guestName => _t('Guest explorer', 'गेस्ट एक्सप्लोरर');
  static String get guestMeta => _t('Demo account • Age 18+', 'डेमो खाता • आयु 18+');
  static String get guestBadge => _t('Guest account', 'गेस्ट खाता');
  static String get memberBadge => _t('Member', 'सदस्य');
  static String get coinBalanceLabel => _t('Diamond balance', 'डायमंड बैलेंस');
  static String get favoritesLabel => _t('Favorites', 'पसंदीदा');
  static String get accountDetails => _t('Account details', 'खाता विवरण');
  static String get userIdLabel => _t('User ID', 'यूज़र आईडी');
  static String get accountTypeLabel => _t('Account type', 'खाता प्रकार');
  static String get memberSinceLabel => _t('Member since', 'सदस्य बने');
  static String get idCopied => _t('User ID copied', 'यूज़र आईडी कॉपी हुई');
  static String get noFavorites => _t('No favorites yet', 'अभी तक कोई पसंदीदा नहीं');
  static String get noFavoritesHint => _t(
    'Tap the heart on a profile in Discover to save it here.',
    'इसे यहां सेव करने के लिए Discover में किसी प्रोफ़ाइल पर दिल को टैप करें।',
  );
  static String get profileLoadFailed =>
      _t("Couldn't load your account", 'आपका खाता लोड नहीं हो सका');
  static String get editProfileTitle => _t('Edit profile', 'प्रोफ़ाइल संपादित करें');
  static String get saveChanges => _t('Save changes', 'बदलाव सहेजें');
  static String get changePhoto => _t(
    'Tap to choose a photo from your gallery',
    'अपनी गैलरी से एक फ़ोटो चुनने के लिए टैप करें',
  );
  static String get nameLabel => _t('Name', 'नाम');
  static String get ageLabel => _t('Age (optional)', 'आयु (वैकल्पिक)');
  static String get nameRequired => _t('Please enter your name', 'कृपया अपना नाम दर्ज करें');
  static String get nameTooLong =>
      _t('Name can be up to 40 characters', 'नाम अधिकतम 40 वर्णों का हो सकता है');
  static String get ageInvalid =>
      _t('Enter an age between 18 and 99', '18 और 99 के बीच की आयु दर्ज करें');
  static String get profileUpdated => _t('Profile updated', 'प्रोफ़ाइल अपडेट हुई');
  static String get ageShort => _t('Age', 'आयु');
  static String get favoritesTitle => _t('My favorites', 'मेरे पसंदीदा');
  static String get favoritesLoadFailed =>
      _t("Couldn't load your favorites", 'आपके पसंदीदा लोड नहीं हो सके');
  static String get partnerDetailsLoadFailed =>
      _t("Couldn't load this profile", 'यह प्रोफ़ाइल लोड नहीं हो सकी');
  static String get viewFavorites => _t('View all', 'सभी देखें');
  static String get profileFootnote => _t(
    'Crush Call © UI concept • Interactions are simulations',
    'Crush Call © UI कॉन्सेप्ट • इंटरैक्शन केवल सिमुलेशन हैं',
  );

  // Report & Block a partner (profile details header menu, and after a
  // call ends).
  static String get reportAction => _t('Report', 'रिपोर्ट करें');
  static String get blockAction => _t('Block', 'ब्लॉक करें');
  static String get reportOrBlockAction => _t('Report / Block', 'रिपोर्ट / ब्लॉक');
  static String reportPartnerTitle(String name) =>
      _t('Report $name?', '$name को रिपोर्ट करें?');
  static String get reportPartnerSubtitle => _t(
    "Tell us what happened. Our team will review it; this doesn't block "
        'them.',
    'हमें बताएं क्या हुआ। हमारी टीम इसकी समीक्षा करेगी; इससे वे ब्लॉक नहीं होंगे।',
  );
  static String get reportReasonLabel => _t('Reason', 'कारण');
  static String get reportReasonHint => _t('Select a reason', 'एक कारण चुनें');
  static String get reportOtherReasonLabel =>
      _t('Please specify (required)', 'कृपया स्पष्ट करें (आवश्यक)');
  static String get reportOtherReasonHint => _t('Tell us what happened…', 'हमें बताएं क्या हुआ…');
  static String get reportPartnerCancel => _t('Cancel', 'रद्द करें');
  static String get reportPartnerSubmit => _t('Submit', 'सबमिट करें');
  static String get reportPartnerSuccess =>
      _t('Thanks, our team will review this.', 'धन्यवाद, हमारी टीम इसकी समीक्षा करेगी।');
  static String get reportPartnerAlreadyTitle =>
      _t('Already reported', 'पहले से रिपोर्ट किया गया');
  static String get reportPartnerAlreadyMessage => _t(
    "You've already reported this user and it's under review.",
    'आप इस यूज़र को पहले ही रिपोर्ट कर चुके हैं और यह समीक्षा में है।',
  );
  static String get reportPartnerFailed => _t(
    'Could not submit your report. Please try again.',
    'आपकी रिपोर्ट सबमिट नहीं हो सकी। कृपया फिर से प्रयास करें।',
  );
  static String get reportPartnerClose => _t('Got it', 'समझ गया');

  static String blockPartnerTitle(String name) =>
      _t('Block $name?', '$name को ब्लॉक करें?');
  static String get blockPartnerMessage => _t(
    "They won't be able to call or message you, gift you, or say hello "
        "to you again, and they won't appear in Discover or Reels. You can "
        'unblock them anytime.',
    'वे अब आपको कॉल या मैसेज नहीं कर पाएंगे, गिफ्ट नहीं दे पाएंगे, या दोबारा '
        'नमस्ते नहीं कह पाएंगे, और वे Discover या Reels में भी नहीं दिखेंगे। आप '
        'उन्हें कभी भी अनब्लॉक कर सकते हैं।',
  );
  static String get blockPartnerCancel => _t('Cancel', 'रद्द करें');
  static String get blockPartnerConfirm => _t('Block', 'ब्लॉक करें');
  static String blockPartnerSuccess(String name) =>
      _t('$name is blocked', '$name को ब्लॉक कर दिया गया है');
  static String get blockPartnerFailed => _t(
    'Could not block this partner. Please try again.',
    'इस पार्टनर को ब्लॉक नहीं किया जा सका। कृपया फिर से प्रयास करें।',
  );
  static String get blockedBadge => _t('Blocked', 'ब्लॉक किया गया');
  static String get unblockAction => _t('Unblock', 'अनब्लॉक करें');
  static String unblockPartnerTitle(String name) =>
      _t('Unblock $name?', '$name को अनब्लॉक करें?');
  static String get unblockPartnerMessage => _t(
    'They will be able to appear in Discover and Reels again, and you can '
        'call or message each other.',
    'वे फिर से Discover और Reels में दिखेंगे, और आप एक-दूसरे को कॉल या मैसेज '
        'कर पाएंगे।',
  );
  static String unblockPartnerSuccess(String name) =>
      _t('$name is unblocked', '$name को अनब्लॉक कर दिया गया है');
  static String get unblockPartnerFailed => _t(
    'Could not unblock this partner. Please try again.',
    'इस पार्टनर को अनब्लॉक नहीं किया जा सका। कृपया फिर से प्रयास करें।',
  );
  static String get youBlockedPartner =>
      _t('You blocked this partner', 'आपने इस पार्टनर को ब्लॉक किया है');
  static String get blockedPartnerCannotContact => _t(
    'Unblock to message or call this partner.',
    'मैसेज या कॉल करने के लिए इस पार्टनर को अनब्लॉक करें।',
  );
  static String get menuBlockedPartners =>
      _t('Blocked Users', 'ब्लॉक किए गए उपयोगकर्ता');
  static String get blockedPartnersTitle =>
      _t('Blocked Users', 'ब्लॉक किए गए उपयोगकर्ता');
  static String get noBlockedPartners =>
      _t('No blocked users', 'कोई ब्लॉक किया गया उपयोगकर्ता नहीं');
  static String get noBlockedPartnersHint => _t(
    'Partners you block will appear here so you can unblock them anytime.',
    'जिन पार्टनर को आप ब्लॉक करेंगे वे यहाँ दिखेंगे और आप उन्हें कभी भी '
        'अनब्लॉक कर सकते हैं।',
  );
  static String get deletedPartnerName => _t('Unknown User', 'अज्ञात उपयोगकर्ता');
  static String blockedOnDate(String date) =>
      _t('Blocked $date', '$date को ब्लॉक किया');

  // Generic / shared fallbacks, used by bloc error handlers across features.
  static String get somethingWentWrong => _t(
    'Something went wrong. Please try again.',
    'कुछ गलत हो गया। कृपया फिर से प्रयास करें।',
  );
  static String get paymentPending => _t(
    'Your payment is being confirmed. Diamonds will be added soon.',
    'आपके भुगतान की पुष्टि हो रही है। डायमंड जल्द ही जोड़ दिए जाएंगे।',
  );
  static String get loginFailed => _t('Login failed', 'लॉगिन विफल रहा');

  // Network layer: ApiException messages (interceptors, sockets, JSON
  // parsing guards) - these surface to the user as errorMessage/toast text.
  static String get networkTimeout => _t(
    'The request timed out. Please try again.',
    'अनुरोध का समय समाप्त हो गया। कृपया फिर से प्रयास करें।',
  );
  static String get noInternetConnection => _t(
    'No internet connection. Please check your network.',
    'इंटरनेट कनेक्शन नहीं है। कृपया अपना नेटवर्क जांचें।',
  );
  static String get requestCancelled => _t('Request was cancelled.', 'अनुरोध रद्द कर दिया गया।');
  static String get sessionExpired => _t(
    'Your session has expired. Please log in again.',
    'आपका सत्र समाप्त हो गया है। कृपया फिर से लॉगिन करें।',
  );
  static String get serverError => _t(
    'Server error. Please try again later.',
    'सर्वर में त्रुटि हुई। कृपया बाद में फिर से प्रयास करें।',
  );
  static String requestFailed(int? status) => _t(
    'Request failed${status == null ? '' : ' ($status)'}.',
    'अनुरोध विफल रहा${status == null ? '' : ' ($status)'}।',
  );
  static String get unexpectedServerResponse =>
      _t('Unexpected server response.', 'सर्वर से अप्रत्याशित प्रतिक्रिया मिली।');
  static String get socketNoConnection => _t(
    'No connection. Please try again.',
    'कोई कनेक्शन नहीं है। कृपया फिर से प्रयास करें।',
  );
  static String get socketNoResponse => _t(
    'No response from the server. Please try again.',
    'सर्वर से कोई प्रतिक्रिया नहीं मिली। कृपया फिर से प्रयास करें।',
  );
  static String get messageNotSent =>
      _t('Message not sent. Please try again.', 'मैसेज नहीं भेजा जा सका। कृपया फिर से प्रयास करें।');
  static String get loginFailedNoToken => _t(
    'Login failed: no token received.',
    'लॉगिन विफल रहा: कोई टोकन नहीं मिला।',
  );
  static String get galleryOpenFailed => _t(
    "Couldn't open your gallery. Please try again.",
    'आपकी गैलरी नहीं खुल सकी। कृपया फिर से प्रयास करें।',
  );
  static String coinsAddedToBalance(int coins) => _t(
    'Added $coins coins to your balance',
    '$coins कॉइन आपके बैलेंस में जोड़े गए',
  );
  static String get getFree => _t('Get Free', 'मुफ़्त पाएं');
  static String comingSoon(String action, String name) =>
      _t('$action $name coming soon', '$action $name जल्द आ रहा है');
  static String get callingAction => _t('Calling', 'कॉलिंग');

  // Report reasons dropdown (report_reason.dart).
  static String get reasonUnderageUser => _t('Underage User', 'नाबालिग उपयोगकर्ता');
  static String get reasonSexualHarassment =>
      _t('Sexual Harassment', 'यौन उत्पीड़न');
  static String get reasonAbusiveBehavior => _t('Abusive Behavior', 'अपमानजनक व्यवहार');
  static String get reasonSpam => _t('Spam', 'स्पैम');
  static String get reasonFakeProfile => _t('Fake Profile', 'फर्जी प्रोफ़ाइल');
  static String get reasonOther => _t('Other', 'अन्य');

  // Permissions sheet (permission_repository.dart).
  static String get permissionCamera => _t('Camera', 'कैमरा');
  static String get permissionCameraDesc => _t('For video calls', 'वीडियो कॉल के लिए');
  static String get permissionMicrophone => _t('Microphone', 'माइक्रोफ़ोन');
  static String get permissionMicrophoneDesc => _t('For voice calls', 'वॉइस कॉल के लिए');
  static String get permissionNotifications => _t('Notifications', 'सूचनाएं');
  static String get permissionNotificationsDesc =>
      _t('Chat and call updates', 'चैट और कॉल अपडेट');

  // Profile menu titles (profile_repository.dart).
  static String get menuEditProfile => _t('Edit my profile', 'अपनी प्रोफ़ाइल संपादित करें');
  static String get menuDiamondsPayments => _t('Diamonds & payments', 'डायमंड और भुगतान');
  static String get menuSafetyPrivacy => _t('Safety & privacy', 'सुरक्षा और गोपनीयता');
  static String get menuTermsConditions => _t('Terms & Conditions', 'नियम और शर्तें');
  static String get menuHelpSupport => _t('Help & support', 'सहायता और समर्थन');

  // Simulated "new message" notifications (message_notification_bloc.dart).
  static List<String> get simulatedPartnerMessages => isHindi
      ? const [
          'Hello, kaise ho?',
          'Kya aap free ho? Mujhse baat karo.',
          'Aapki yaad aa rahi hai.',
          'Aap abhi kya kar rahe ho?',
          'Mujhe aapse baat karni hai.',
          'Kab miloge mujhse?',
          'Aap online ho kya?',
        ]
      : const [
          'Hello, how are you?',
          'Are you free? Talk to me.',
          'I miss you.',
          'What are you doing right now?',
          'I need to talk to you.',
          'When will we meet?',
          'Are you online?',
        ];

  // Language picker (Profile menu).
  static String get languageMenu => _t('Language', 'भाषा');
  static String get languageSheetTitle => _t('Choose your language', 'अपनी भाषा चुनें');
  static String get languageChanged => _t('Language updated', 'भाषा अपडेट की गई');
}
