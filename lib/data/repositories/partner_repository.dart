import '../../core/constants/app_images.dart';
import '../../core/constants/app_strings.dart';
import '../models/application_step.dart';
import '../models/daily_summary.dart';
import '../models/gift_record.dart';
import '../models/id_document_type.dart';
import '../models/partner_profile.dart';

/// Partner profile, onboarding and earnings data.
///
/// The partner backend is not wired into this app yet, so this serves the
/// sample data from the designs. Every method is async so the blocs will not
/// need to change when it is swapped for API calls.
class PartnerRepository {
  PartnerRepository();

  PartnerProfile _profile = const PartnerProfile(
    displayName: 'Riya',
    age: 24,
    languages: ['Hindi', 'English'],
    about: 'Friendly, calm and active every evening ✨',
    photo: AppImages.partnerPortrait,
    partnerId: 'PRT48219',
    isVerified: true,
  );

  bool _isOnline = true;
  IdDocumentType? _document;

  /// Languages a partner can pick on the profile form.
  static const List<String> availableLanguages = [
    'Hindi',
    'English',
    'Gujarati',
  ];

  /// Signs in with a 10-digit Indian mobile number.
  Future<void> quickLogin(String mobile) async {}

  Future<void> googleLogin() async {}

  Future<PartnerProfile> fetchProfile() async => _profile;

  Future<PartnerProfile> saveProfile(PartnerProfile profile) async {
    _profile = profile;
    return _profile;
  }

  Future<void> submitIdDocument(IdDocumentType type) async => _document = type;

  IdDocumentType? get submittedDocument => _document;

  Future<void> submitSelfie() async {}

  Future<List<ApplicationStep>> fetchApplicationSteps() async => const [
    ApplicationStep(title: AppStrings.profileSubmitted, isDone: true),
    ApplicationStep(title: AppStrings.documentsUploaded, isDone: true),
    ApplicationStep(title: AppStrings.underReview, isDone: false),
  ];

  Future<bool> fetchOnlineStatus() async => _isOnline;

  Future<bool> setOnline(bool online) async => _isOnline = online;

  Future<DailySummary> fetchTodaySummary() async => DailySummary(
    date: DateTime(2026, 11, 22),
    fixedPay: 500,
    giftValue: 800,
    giftCount: 9,
    callsCompleted: 12,
    talkMinutes: 96,
    settlementStatus: 'To be paid in person',
  );

  /// Gifts the user sends during a live call with [caller].
  Stream<GiftRecord> liveCallGifts(String caller) => Stream.fromFuture(
    Future.delayed(
      const Duration(seconds: 2),
      () => GiftRecord(
        name: 'Sticker',
        emoji: '🎁',
        from: caller,
        time: '',
        value: 100,
      ),
    ),
  );

  Future<List<GiftRecord>> fetchTodayGifts() async => const [
    GiftRecord(
      name: 'Rose Gift',
      emoji: '🌹',
      from: 'Rahul',
      time: '10:41 PM',
      value: 100,
    ),
    GiftRecord(
      name: 'Umbrella Gift',
      emoji: '☂️',
      from: 'Amit',
      time: '9:58 PM',
      value: 200,
    ),
    GiftRecord(
      name: 'Sticker Gift',
      emoji: '🎀',
      from: 'Vikas',
      time: '9:14 PM',
      value: 100,
    ),
    GiftRecord(
      name: 'Gift Box',
      emoji: '💝',
      from: 'Rohit',
      time: '8:31 PM',
      value: 400,
    ),
  ];
}
