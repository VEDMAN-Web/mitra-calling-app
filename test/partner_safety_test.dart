import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mitra_user_app/core/network/api_exception.dart';
import 'package:mitra_user_app/core/network/api_response.dart';
import 'package:mitra_user_app/core/network/api_service.dart';
import 'package:mitra_user_app/data/models/report_reason.dart';
import 'package:mitra_user_app/data/repositories/safety_repository.dart';
import 'package:mitra_user_app/features/partner_safety/bloc/block_partner_bloc.dart';
import 'package:mitra_user_app/features/partner_safety/bloc/report_partner_bloc.dart';

/// Records every POST made through it; [error] makes the next one throw.
class _FakeApi extends Fake implements ApiService {
  final List<(String, Object?)> posts = [];
  ApiException? error;

  @override
  Future<ApiResponse<dynamic>> post(
    String path, {
    Object? data,
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
  }) async {
    posts.add((path, data));
    if (error != null) throw error!;
    return const ApiResponse(statusCode: 200, data: {'ok': true});
  }
}

class _FakeSafetyRepository extends Fake implements SafetyRepository {
  final List<(String, ReportReason, String?)> reportCalls = [];
  final List<String> blockCalls = [];
  Object? reportError;
  Object? blockError;

  @override
  Future<void> reportPartner({
    required String partnerId,
    required ReportReason reason,
    String? note,
  }) async {
    reportCalls.add((partnerId, reason, note));
    final e = reportError;
    if (e != null) throw e;
  }

  @override
  Future<void> blockPartner(String partnerId) async {
    blockCalls.add(partnerId);
    final e = blockError;
    if (e != null) throw e;
  }
}

Future<void> _settle() async {
  for (var i = 0; i < 4; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  group('ReportReason', () {
    test('every value has the exact API string', () {
      expect(ReportReason.underage.apiValue, 'underage');
      expect(ReportReason.sexualHarassment.apiValue, 'sexual_harassment');
      expect(ReportReason.abusive.apiValue, 'abusive');
      expect(ReportReason.spam.apiValue, 'spam');
      expect(ReportReason.fakeProfile.apiValue, 'fake_profile');
      expect(ReportReason.other.apiValue, 'other');
    });

    test('labels are user-friendly, never the raw API value', () {
      for (final reason in ReportReason.values) {
        expect(reason.label, isNot(reason.apiValue));
      }
      expect(ReportReason.underage.label, 'Underage User');
      expect(ReportReason.sexualHarassment.label, 'Sexual Harassment');
      expect(ReportReason.abusive.label, 'Abusive Behavior');
      expect(ReportReason.spam.label, 'Spam');
      expect(ReportReason.fakeProfile.label, 'Fake Profile');
      expect(ReportReason.other.label, 'Other');
    });
  });

  group('SafetyRepository', () {
    test('reportPartner posts partnerId, reason and a trimmed note', () async {
      final api = _FakeApi();
      final repo = SafetyRepository(apiService: api);
      await repo.reportPartner(
        partnerId: 'p1',
        reason: ReportReason.spam,
        note: '  spammy messages  ',
      );
      final (path, data) = api.posts.single;
      expect(path, '/api/users/reports');
      expect(data, {
        'partnerId': 'p1',
        'reason': 'spam',
        'note': 'spammy messages',
      });
    });

    test('reportPartner omits note when blank', () async {
      final api = _FakeApi();
      final repo = SafetyRepository(apiService: api);
      await repo.reportPartner(
        partnerId: 'p1',
        reason: ReportReason.other,
        note: '   ',
      );
      expect(api.posts.single.$2, {'partnerId': 'p1', 'reason': 'other'});
    });

    test('reportPartner lets a 409 ApiException through', () async {
      final api = _FakeApi()
        ..error = const ApiException(
          'You already have an open report against this partner',
          type: ApiErrorType.client,
          statusCode: 409,
        );
      final repo = SafetyRepository(apiService: api);
      await expectLater(
        repo.reportPartner(partnerId: 'p1', reason: ReportReason.abusive),
        throwsA(
          isA<ApiException>().having((e) => e.statusCode, 'statusCode', 409),
        ),
      );
    });

    test('blockPartner posts to /api/users/blocks/{id}, no body', () async {
      final api = _FakeApi();
      final repo = SafetyRepository(apiService: api);
      await repo.blockPartner('p1');
      final (path, data) = api.posts.single;
      expect(path, '/api/users/blocks/p1');
      expect(data, isNull);
    });
  });

  group('ReportPartnerBloc', () {
    test('submit with no reason selected does nothing', () async {
      final repo = _FakeSafetyRepository();
      final bloc = ReportPartnerBloc(partnerId: 'p1', repository: repo);
      bloc.add(const ReportSubmitted());
      await _settle();
      expect(repo.reportCalls, isEmpty);
      expect(bloc.state.status, ReportPartnerStatus.initial);
      await bloc.close();
    });

    test('selecting a non-Other reason then submitting succeeds', () async {
      final repo = _FakeSafetyRepository();
      final bloc = ReportPartnerBloc(partnerId: 'p1', repository: repo)
        ..add(const ReportReasonSelected(ReportReason.fakeProfile))
        ..add(const ReportSubmitted());
      await _settle();
      expect(repo.reportCalls, [('p1', ReportReason.fakeProfile, '')]);
      expect(bloc.state.status, ReportPartnerStatus.success);
      await bloc.close();
    });

    test(
      'a note typed while a non-Other reason is selected is ignored',
      () async {
        final repo = _FakeSafetyRepository();
        final bloc = ReportPartnerBloc(partnerId: 'p1', repository: repo)
          ..add(const ReportReasonSelected(ReportReason.fakeProfile))
          ..add(const ReportNoteChanged('looks fake'));
        await _settle();
        expect(bloc.state.note, '');
        await bloc.close();
      },
    );

    test('Other requires a non-blank custom reason to submit', () async {
      final repo = _FakeSafetyRepository();
      final bloc = ReportPartnerBloc(partnerId: 'p1', repository: repo)
        ..add(const ReportReasonSelected(ReportReason.other));
      await _settle();
      expect(bloc.state.canSubmit, isFalse);

      bloc.add(const ReportSubmitted());
      await _settle();
      expect(repo.reportCalls, isEmpty);
      expect(bloc.state.status, ReportPartnerStatus.initial);

      bloc
        ..add(const ReportNoteChanged('  '))
        ..add(const ReportSubmitted());
      await _settle();
      expect(repo.reportCalls, isEmpty);

      bloc
        ..add(const ReportNoteChanged('Profile photo is a stock image'))
        ..add(const ReportSubmitted());
      await _settle();
      expect(repo.reportCalls, [
        ('p1', ReportReason.other, 'Profile photo is a stock image'),
      ]);
      expect(bloc.state.status, ReportPartnerStatus.success);
      await bloc.close();
    });

    test('switching away from Other clears the custom reason', () async {
      final repo = _FakeSafetyRepository();
      final bloc = ReportPartnerBloc(partnerId: 'p1', repository: repo)
        ..add(const ReportReasonSelected(ReportReason.other))
        ..add(const ReportNoteChanged('Profile photo is a stock image'));
      await _settle();
      expect(bloc.state.note, 'Profile photo is a stock image');

      bloc.add(const ReportReasonSelected(ReportReason.spam));
      await _settle();
      expect(bloc.state.note, '');
      await bloc.close();
    });

    test('a 409 becomes alreadyReported with the server message', () async {
      final repo = _FakeSafetyRepository()
        ..reportError = const ApiException(
          'You already have an open report against this partner',
          type: ApiErrorType.client,
          statusCode: 409,
        );
      final bloc = ReportPartnerBloc(partnerId: 'p1', repository: repo)
        ..add(const ReportReasonSelected(ReportReason.spam))
        ..add(const ReportSubmitted());
      await _settle();
      expect(bloc.state.status, ReportPartnerStatus.alreadyReported);
      expect(
        bloc.state.errorMessage,
        'You already have an open report against this partner',
      );
      await bloc.close();
    });

    test('a non-409 failure keeps the form usable, with an error', () async {
      final repo = _FakeSafetyRepository()
        ..reportError = const ApiException(
          'No internet connection. Please check your network.',
          type: ApiErrorType.noConnection,
        );
      final bloc = ReportPartnerBloc(partnerId: 'p1', repository: repo)
        ..add(const ReportReasonSelected(ReportReason.spam))
        ..add(const ReportSubmitted());
      await _settle();
      expect(bloc.state.status, ReportPartnerStatus.failure);
      expect(
        bloc.state.errorMessage,
        'No internet connection. Please check your network.',
      );
      // Retry after fixing the reason stays possible.
      expect(bloc.state.canSubmit, isTrue);
      await bloc.close();
    });

    test('a second submit while loading or after success is ignored', () async {
      final repo = _FakeSafetyRepository();
      final bloc = ReportPartnerBloc(partnerId: 'p1', repository: repo)
        ..add(const ReportReasonSelected(ReportReason.spam));
      bloc.add(const ReportSubmitted());
      bloc.add(const ReportSubmitted()); // while loading: ignored
      await _settle();
      bloc.add(const ReportSubmitted()); // after success: ignored
      await _settle();
      expect(repo.reportCalls, hasLength(1));
      await bloc.close();
    });
  });

  group('BlockPartnerBloc', () {
    test('requesting succeeds', () async {
      final repo = _FakeSafetyRepository();
      final bloc = BlockPartnerBloc(partnerId: 'p1', repository: repo)
        ..add(const BlockPartnerRequested());
      await _settle();
      expect(repo.blockCalls, ['p1']);
      expect(bloc.state.status, BlockPartnerStatus.success);
      await bloc.close();
    });

    test('a failure is reported with the server message', () async {
      final repo = _FakeSafetyRepository()
        ..blockError = const ApiException('Partner not found', statusCode: 404);
      final bloc = BlockPartnerBloc(partnerId: 'p1', repository: repo)
        ..add(const BlockPartnerRequested());
      await _settle();
      expect(bloc.state.status, BlockPartnerStatus.failure);
      expect(bloc.state.errorMessage, 'Partner not found');
      await bloc.close();
    });

    test(
      'a second request while loading or after success is ignored',
      () async {
        final repo = _FakeSafetyRepository();
        final bloc = BlockPartnerBloc(partnerId: 'p1', repository: repo);
        bloc.add(const BlockPartnerRequested());
        bloc.add(const BlockPartnerRequested());
        await _settle();
        bloc.add(const BlockPartnerRequested());
        await _settle();
        expect(repo.blockCalls, hasLength(1));
        await bloc.close();
      },
    );
  });
}
