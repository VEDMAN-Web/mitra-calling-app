import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mitra_user_app/core/network/api_response.dart';
import 'package:mitra_user_app/core/network/api_service.dart';
import 'package:mitra_user_app/data/models/gift_model.dart';
import 'package:mitra_user_app/data/repositories/diamond_repository.dart';
import 'package:mitra_user_app/features/wallet/bloc/diamond_bloc.dart';

class _ControlledDiamondApi extends Fake implements ApiService {
  int balanceToReturn = 500;
  Completer<void>? balanceGate;

  @override
  Future<ApiResponse<dynamic>> get(
    String path, {
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
  }) async {
    if (path == '/api/diamonds/balance') {
      final gate = balanceGate;
      if (gate != null) await gate.future;
      return ApiResponse(
        statusCode: 200,
        data: {'diamondBalance': balanceToReturn},
      );
    }
    return const ApiResponse(statusCode: 200, data: {});
  }

  @override
  Future<ApiResponse<dynamic>> post(
    String path, {
    Object? data,
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
  }) async {
    if (path == '/api/diamonds/razorpay/verify' ||
        path == '/api/diamonds/purchase') {
      return ApiResponse(
        statusCode: 200,
        data: {'diamondBalance': balanceToReturn, 'diamondsAdded': 100},
      );
    }
    return const ApiResponse(statusCode: 200, data: {});
  }
}

void main() {
  test('all active DiamondBlocs sync instantly on deduction and purchase', () async {
    final api = _ControlledDiamondApi()..balanceToReturn = 500;
    final repo = DiamondRepository(apiService: api);
    addTearDown(repo.dispose);

    final homeBloc = DiamondBloc(repository: repo);
    final profileDetailsBloc = DiamondBloc(repository: repo);
    final chatDetailsBloc = DiamondBloc(repository: repo);
    addTearDown(() async {
      await homeBloc.close();
      await profileDetailsBloc.close();
      await chatDetailsBloc.close();
    });

    homeBloc.add(const DiamondBalanceRequested());
    await Future<void>.delayed(Duration.zero);

    expect(homeBloc.state.balance, 500);
    expect(profileDetailsBloc.state.balance, 500);
    expect(chatDetailsBloc.state.balance, 500);

    // Live deduction pushed from one bloc updates every other bloc immediately.
    homeBloc.add(const DiamondBalanceUpdated(420));
    await Future<void>.delayed(Duration.zero);

    expect(homeBloc.state.balance, 420);
    expect(profileDetailsBloc.state.balance, 420);
    expect(chatDetailsBloc.state.balance, 420);

    // A newly created bloc starts immediately with the latest balance.
    final lateBloc = DiamondBloc(repository: repo);
    addTearDown(lateBloc.close);
    expect(lateBloc.state.balance, 420);
    expect(lateBloc.state.balanceStatus, DiamondBalanceStatus.success);

    // Purchase verify broadcasts immediately across all screens.
    api.balanceToReturn = 920;
    await repo.verifyRazorpayPayment(
      orderId: 'order_1',
      paymentId: 'pay_1',
      signature: 'sig_1',
    );
    await Future<void>.delayed(Duration.zero);

    expect(homeBloc.state.balance, 920);
    expect(profileDetailsBloc.state.balance, 920);
    expect(chatDetailsBloc.state.balance, 920);
    expect(lateBloc.state.balance, 920);
  });

  test('stale in-flight GET does not overwrite newer deduction', () async {
    final gate = Completer<void>();
    final api = _ControlledDiamondApi()
      ..balanceToReturn = 500
      ..balanceGate = gate;
    final repo = DiamondRepository(apiService: api);
    addTearDown(repo.dispose);

    final bloc = DiamondBloc(repository: repo);
    addTearDown(bloc.close);

    // Start slow GET that will eventually return 500.
    bloc.add(const DiamondBalanceRequested());
    await Future<void>.delayed(Duration.zero);

    // Meanwhile a live deduction brings balance to 380.
    repo.publishBalance(380);
    await Future<void>.delayed(Duration.zero);
    expect(bloc.state.balance, 380);

    // Now the stale GET resolves with 500 — must NOT overwrite 380.
    gate.complete();
    await Future<void>.delayed(Duration.zero);
    expect(repo.latestBalance, 380);
    expect(bloc.state.balance, 380);

    // Resetting clears the cached balance on logout/delete account.
    repo.resetBalance();
    expect(repo.latestBalance, isNull);
  });

  test('SendGiftResponse handles nested/string balance and missing balance safely', () {
    final nested = SendGiftResponse.fromJson({
      'data': {'diamondBalance': '275'},
    });
    expect(nested.hasDiamondBalance, isTrue);
    expect(nested.diamondBalance, 275);

    final missing = SendGiftResponse.fromJson({
      'gift': {'id': 'rose', 'label': 'Rose', 'emoji': '🌹', 'diamonds': 100},
    });
    expect(missing.hasDiamondBalance, isFalse);
  });
}
