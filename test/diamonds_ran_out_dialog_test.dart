import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mitra_user_app/core/network/api_response.dart';
import 'package:mitra_user_app/core/network/api_service.dart';
import 'package:mitra_user_app/data/repositories/diamond_repository.dart';
import 'package:mitra_user_app/features/video_call/view/diamonds_ran_out_dialog.dart';

class _Api extends Fake implements ApiService {
  final List<String> paths = [];

  @override
  Future<ApiResponse<dynamic>> get(
    String path, {
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
  }) async {
    paths.add(path);
    return const ApiResponse(
      statusCode: 200,
      data: {
        'packages': [
          {
            'id': 'starter',
            'diamonds': 100,
            'label': 'Starter',
            'priceInr': 49,
          },
        ],
      },
    );
  }
}

void main() {
  const dialog = ValueKey('diamonds-ran-out-dialog');
  const purchase = ValueKey('call-limit-dialog');

  Future<_Api> open(
    WidgetTester tester, {
    Size size = const Size(1080, 2340),
    List<String>? events,
  }) async {
    tester.view.devicePixelRatio = 2.625;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    final api = _Api();
    await tester.pumpWidget(
      RepositoryProvider(
        create: (_) => DiamondRepository(apiService: api),
        child: MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => showDiamondsRanOutDialog(
                context,
                onWatchAd: () => events?.add('watchAd'),
                onDismissed: () => events?.add('dismissed'),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return api;
  }

  testWidgets('shows the dialog content', (tester) async {
    await open(tester);
    expect(find.byKey(dialog), findsOneWidget);
    expect(find.text('Your Diamonds Ran Out!'), findsOneWidget);
    expect(find.text('Buy Diamonds & Continue'), findsOneWidget);
    expect(find.text('Watch Ad to Continue'), findsOneWidget);
    expect(find.text('FREE'), findsOneWidget);
    expect(find.text('Talk Tomorrow'), findsOneWidget);
  });

  testWidgets('Buy Diamonds closes it and opens the purchase dialog', (
    tester,
  ) async {
    final api = await open(tester);
    await tester.tap(find.byKey(const ValueKey('diamonds-ran-out-buy')));
    await tester.pumpAndSettle();
    expect(find.byKey(dialog), findsNothing);
    expect(find.byKey(purchase), findsOneWidget);
    expect(api.paths, ['/api/diamonds/packages']);
  });

  testWidgets('Watch Ad closes it and continues to the call (no ad yet)', (
    tester,
  ) async {
    final events = <String>[];
    final api = await open(tester, events: events);
    await tester.tap(find.byKey(const ValueKey('diamonds-ran-out-ad')));
    await tester.pumpAndSettle();
    expect(find.byKey(dialog), findsNothing);
    expect(find.byKey(purchase), findsNothing);
    expect(events, ['watchAd']);
    expect(api.paths, isEmpty);
  });

  testWidgets('every other way out reports a dismissal', (tester) async {
    final events = <String>[];
    await open(tester, events: events);
    await tester.tap(find.byKey(const ValueKey('diamonds-ran-out-buy')));
    await tester.pumpAndSettle();
    expect(events, ['dismissed']);

    await tester.tap(find.byKey(const ValueKey('call-limit-close')));
    await tester.pumpAndSettle();
    for (final key in ['diamonds-ran-out-later', 'diamonds-ran-out-close']) {
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(5, 5)); // outside the dialog
    await tester.pumpAndSettle();
    expect(events, ['dismissed', 'dismissed', 'dismissed', 'dismissed']);
  });

  testWidgets('Talk Tomorrow and the close button close it', (tester) async {
    final api = await open(tester);
    await tester.tap(find.byKey(const ValueKey('diamonds-ran-out-later')));
    await tester.pumpAndSettle();
    expect(find.byKey(dialog), findsNothing);

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('diamonds-ran-out-close')));
    await tester.pumpAndSettle();
    expect(find.byKey(dialog), findsNothing);
    expect(find.byKey(purchase), findsNothing);
    expect(api.paths, isEmpty);
  });

  testWidgets('fits a small phone without overflow', (tester) async {
    await open(tester, size: const Size(720, 1280)); // 274 x 488 dp
    expect(find.byKey(dialog), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
