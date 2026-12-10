import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mitra_partner_app/core/network/api_exception.dart';
import 'package:mitra_partner_app/core/router/app_router.dart';
import 'package:mitra_partner_app/data/models/id_document_type.dart';
import 'package:mitra_partner_app/data/models/partner_profile.dart';
import 'package:mitra_partner_app/data/models/wallet_models.dart';
import 'package:mitra_partner_app/features/selfie_verification/bloc/selfie_bloc.dart';

import 'helpers/fake_api.dart';

void main() {
  group('ApiClient', () {
    test('attaches the Bearer token to partner calls only', () async {
      final api = FakeApi();
      final deps = await fakeDependencies(api);
      await deps.auth.requestEmailOtp('partner@example.com');
      await deps.partners.fetchProfile();
      expect(api.requests[0].headers['Authorization'], isNull);
      expect(api.requests[1].headers['Authorization'], 'Bearer test-token');
      expect(api.requests[0].data, {'email': 'partner@example.com'});
    });

    test('surfaces the server message', () async {
      final api = FakeApi();
      api.routes['PUT /partners/payout-account'] = (_) =>
          const FakeReply({'message': 'upiId is required'}, status: 400);
      final deps = await fakeDependencies(api);
      await expectLater(
        deps.wallet.savePayoutAccount(
          const PayoutAccountInput(method: PayoutMethod.upi, upiId: 'a@b'),
        ),
        throwsA(
          isA<ApiException>()
              .having((e) => e.message, 'message', 'upiId is required')
              .having((e) => e.type, 'type', ApiErrorType.badRequest),
        ),
      );
    });

    test('a 401 clears the session and notifies the app', () async {
      final api = FakeApi();
      api.routes['GET /partners/dashboard'] = (_) =>
          const FakeReply({'message': 'Invalid or expired token'}, status: 401);
      final deps = await fakeDependencies(api);
      final expired = expectLater(deps.client.onUnauthorized, emits(null));
      await expectLater(
        deps.partners.fetchDashboard(),
        throwsA(
          isA<ApiException>().having(
            (e) => e.type,
            'type',
            ApiErrorType.unauthorized,
          ),
        ),
      );
      await expired;
      expect(deps.storage.hasSession, isFalse);
    });

    test('a network failure becomes a friendly message', () {
      final e = ApiException.fromDio(
        DioException.connectionError(
          requestOptions: RequestOptions(),
          reason: 'offline',
        ),
      );
      expect(e.type, ApiErrorType.network);
      expect(e.message, contains('internet'));
    });
  });

  group('session', () {
    test('verifying the OTP stores the token and partner', () async {
      final deps = await fakeDependencies(FakeApi(), token: null);
      expect(deps.auth.isLoggedIn, isFalse);
      final session = await deps.auth.verifyEmailOtp(
        'partner@example.com',
        '123456',
      );
      expect(session.token, 'test-token');
      expect(deps.auth.isLoggedIn, isTrue);
      expect(deps.auth.cachedPartner?.displayName, 'Riya');
      expect(AppRoutes.forPartner(session.partner), AppRoutes.home);

      await deps.auth.logout();
      expect(deps.auth.isLoggedIn, isFalse);
      expect(deps.auth.cachedPartner, isNull);
    });

    test('a failed logout request keeps the session', () async {
      final api = FakeApi();
      api.routes['POST /partners/auth/logout'] = (_) =>
          const FakeReply({'message': 'Server unavailable'}, status: 500);
      final deps = await fakeDependencies(api);
      await expectLater(deps.auth.logout(), throwsA(isA<ApiException>()));
      expect(deps.auth.isLoggedIn, isTrue);
    });

    test('routes partners by verification status', () {
      PartnerProfile p(VerificationStatus s) =>
          PartnerProfile(id: '1', displayName: 'A', verificationStatus: s);
      expect(
        AppRoutes.forPartner(p(VerificationStatus.notSubmitted)),
        AppRoutes.becomePartner,
      );
      expect(
        AppRoutes.forPartner(p(VerificationStatus.inReview)),
        AppRoutes.applicationStatus,
      );
      expect(
        AppRoutes.forPartner(p(VerificationStatus.rejected)),
        AppRoutes.becomePartner,
      );
    });
  });

  group('verification upload', () {
    test('sends the ID type and both photos as multipart', () async {
      final api = FakeApi();
      final deps = await fakeDependencies(api);
      final image = createTempImage();
      await deps.partners.submitVerification(
        idType: IdDocumentType.drivingLicence,
        idImagePath: image.path,
        selfieImagePath: image.path,
      );
      final request = api.requests.single;
      expect(request.path, '/partners/verification');
      final form = request.data as FormData;
      expect(Map.fromEntries(form.fields), {'idType': 'driving_licence'});
      expect(form.files.map((f) => f.key), ['idImage', 'selfieImage']);
    });

    test('the selfie step submits and reports success', () async {
      final deps = await fakeDependencies(FakeApi());
      final image = createTempImage();
      final bloc = SelfieBloc(
        repository: deps.partners,
        args: SelfieArgs(
          idType: IdDocumentType.aadhaar,
          idImagePath: image.path,
        ),
      );
      bloc.add(SelfieTaken(image.path));
      await expectLater(
        bloc.stream.map((s) => s.status),
        emitsInOrder([SelfieStatus.submitting, SelfieStatus.submitted]),
      );
      await bloc.close();
    });

    test('the selfie step reports a missing ID', () async {
      final deps = await fakeDependencies(FakeApi());
      final bloc = SelfieBloc(repository: deps.partners);
      bloc.add(const SelfieTaken('x.jpg'));
      final state = await bloc.stream.first;
      expect(state.status, SelfieStatus.failure);
      await bloc.close();
    });
  });
}
