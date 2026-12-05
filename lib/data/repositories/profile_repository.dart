import '../../core/constants/app_strings.dart';

import 'package:dio/dio.dart';

import '../../core/network/api_endpoints.dart';
import '../../core/network/api_service.dart';
import '../models/my_profile_response.dart';
import '../models/profile_menu_item.dart';
import '../models/update_profile_request.dart';
import '../models/update_profile_response.dart';

class ProfileRepository {
  ProfileRepository({required ApiService apiService}) : _api = apiService;

  final ApiService _api;

  List<ProfileMenuItem> getMenuItems() => const [
    ProfileMenuItem(
      type: ProfileMenuType.editProfile,
      title: 'Edit my profile',
    ),
    ProfileMenuItem(
      type: ProfileMenuType.coinsPayments,
      title: 'Diamonds & payments',
    ),
    ProfileMenuItem(
      type: ProfileMenuType.safetyPrivacy,
      title: 'Safety & privacy',
    ),
    ProfileMenuItem(
      type: ProfileMenuType.privacyPolicy,
      title: AppStrings.privacyPolicy,
    ),
    ProfileMenuItem(
      type: ProfileMenuType.termsConditions,
      title: 'Terms & Conditions',
    ),
    ProfileMenuItem(type: ProfileMenuType.helpSupport, title: 'Help & support'),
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
      options: Options(contentType: Headers.multipartFormDataContentType),
    );
    return UpdateProfileResponse.fromJson(response.data);
  }
}
