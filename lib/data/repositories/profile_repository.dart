import '../../core/constants/app_strings.dart';

import 'package:dio/dio.dart';

import '../../core/network/api_config.dart';
import '../../core/network/api_endpoints.dart';
import '../../core/network/api_service.dart';
import '../models/my_profile_response.dart';
import '../models/profile_menu_item.dart';
import '../models/update_profile_request.dart';
import '../models/update_profile_response.dart';

class ProfileRepository {
  ProfileRepository({required ApiService apiService}) : _api = apiService;

  final ApiService _api;

  List<ProfileMenuItem> getMenuItems() => [
    ProfileMenuItem(
      type: ProfileMenuType.editProfile,
      title: AppStrings.menuEditProfile,
    ),
    ProfileMenuItem(
      type: ProfileMenuType.coinsPayments,
      title: AppStrings.menuDiamondsPayments,
    ),
    const ProfileMenuItem(
      type: ProfileMenuType.walletHistory,
      title: 'Wallet History',
    ),
    ProfileMenuItem(
      type: ProfileMenuType.blockedPartners,
      title: AppStrings.menuBlockedPartners,
    ),
    ProfileMenuItem(
      type: ProfileMenuType.safetyPrivacy,
      title: AppStrings.menuSafetyPrivacy,
    ),
    ProfileMenuItem(
      type: ProfileMenuType.language,
      title: AppStrings.languageMenu,
    ),
    ProfileMenuItem(
      type: ProfileMenuType.privacyPolicy,
      title: AppStrings.privacyPolicy,
    ),
    ProfileMenuItem(
      type: ProfileMenuType.termsConditions,
      title: AppStrings.menuTermsConditions,
    ),
    ProfileMenuItem(
      type: ProfileMenuType.helpSupport,
      title: AppStrings.menuHelpSupport,
    ),
    ProfileMenuItem(type: ProfileMenuType.logout, title: AppStrings.logoutMenu),
    ProfileMenuItem(
      type: ProfileMenuType.deleteAccount,
      title: AppStrings.deleteAccountMenu,
    ),
  ];

  /// `GET /api/users/me`. Throws `ApiException` on failure.
  Future<MyProfileResponse> getMyProfile() async {
    final response = await _api.get(ApiEndpoints.myProfile);
    return MyProfileResponse.fromJson(response.data);
  }

  /// `PATCH /api/users/me` as multipart/form-data; the picture goes in the
  /// `image` field. Throws `ApiException` on failure.
  Future<UpdateProfileResponse> updateProfile(
    UpdateProfileRequest request,
  ) async {
    final form = FormData.fromMap(request.fields);
    final path = request.imagePath;
    if (path != null) {
      form.files.add(MapEntry('image', await MultipartFile.fromFile(path)));
    }
    final response = await _api.patch(
      ApiEndpoints.myProfile,
      data: form,
      options: Options(
        contentType: Headers.multipartFormDataContentType,
        sendTimeout: ApiConfig.uploadTimeout,
        receiveTimeout: ApiConfig.uploadTimeout,
      ),
    );
    return UpdateProfileResponse.fromJson(response.data);
  }
}
