import 'package:equatable/equatable.dart';

enum ProfileMenuType {
  editProfile,
  coinsPayments,
  safetyPrivacy,
  helpSupport,
  logout,
}

class ProfileMenuItem extends Equatable {
  const ProfileMenuItem({required this.type, required this.title});

  final ProfileMenuType type;
  final String title;

  @override
  List<Object?> get props => [type, title];
}
