import 'package:flutter_test/flutter_test.dart';
import 'package:mitra_user_app/data/models/guest_user_model.dart';
import 'package:mitra_user_app/features/profile/bloc/profile_bloc.dart';

void main() {
  group('ProfileState.vipAccess (from GET /api/users/me)', () {
    test('a fresh state (new app session) is verifying, not unlocked', () {
      expect(const ProfileState().vipAccess, VipAccess.verifying);
      expect(
        const ProfileState(status: ProfileStatus.loading).vipAccess,
        VipAccess.verifying,
      );
    });

    test('isVipUnlock true / false decide unlocked / locked', () {
      expect(
        const ProfileState(
          status: ProfileStatus.success,
          user: GuestUserModel(isVipUnlock: true),
        ).vipAccess,
        VipAccess.unlocked,
      );
      expect(
        const ProfileState(
          status: ProfileStatus.success,
          user: GuestUserModel(isVipUnlock: false),
        ).vipAccess,
        VipAccess.locked,
      );
    });

    test('a failed request with no answer is locked (no access)', () {
      expect(
        const ProfileState(status: ProfileStatus.failure).vipAccess,
        VipAccess.locked,
      );
    });

    test('isVipUnlock is read from the user object, exactly', () {
      expect(
        GuestUserModel.fromJson({'isVipUnlock': true}).isVipUnlock,
        isTrue,
      );
      expect(
        GuestUserModel.fromJson({'isVipUnlock': false}).isVipUnlock,
        isFalse,
      );
      // Only a real boolean true unlocks: not 1, 'true' or a missing field.
      for (final v in [1, 'true', null]) {
        expect(
          GuestUserModel.fromJson({'isVipUnlock': v}).isVipUnlock,
          isFalse,
          reason: '$v',
        );
      }
      expect(GuestUserModel.fromJson({}).isVipUnlock, isFalse);
    });
  });
}
