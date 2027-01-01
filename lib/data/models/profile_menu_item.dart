import 'package:equatable/equatable.dart';

enum ProfileMenuType {
  editProfile,
  coinsPayments,
  walletHistory,
  blockedPartners,
  safetyPrivacy,
  language,
  privacyPolicy,
  termsConditions,
  helpSupport,
  logout,
  deleteAccount,
}

class ProfileMenuItem extends Equatable {
  const ProfileMenuItem({required this.type, required this.title});

  final ProfileMenuType type;
  final String title;

  @override
  List<Object?> get props => [type, title];
}
