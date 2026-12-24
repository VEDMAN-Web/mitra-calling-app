import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mitra_partner_app/app.dart';
import 'package:mitra_partner_app/core/config/force_update_service.dart';
import 'package:mitra_partner_app/core/config/remote_app_config_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/fake_api.dart';

RemoteAppConfigSnapshot _snapshotFromJson(Map<String, dynamic> map) =>
    RemoteAppConfigSnapshot(
      appConfigRaw: jsonEncode(map),
      appConfigJson: map,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    RemoteAppConfigService.resetForTest();
    ForceUpdateService.resetForTest();
  });

  group('ForceUpdateService version comparison', () {
    test('detects when installed version is lower than minimum supported', () {
      expect(
        ForceUpdateService.isUpdateRequired(
          installedVersion: '1.0.1',
          minSupportedVersion: '1.0.2',
        ),
        isTrue,
      );
      expect(
        ForceUpdateService.isUpdateRequired(
          installedVersion: '1.0.9',
          minSupportedVersion: '1.1.0',
        ),
        isTrue,
      );
      expect(
        ForceUpdateService.isUpdateRequired(
          installedVersion: 'v1.0',
          minSupportedVersion: '1.0.1',
        ),
        isTrue,
      );
      expect(
        ForceUpdateService.isUpdateRequired(
          installedVersion: '1.0.1+2',
          minSupportedVersion: '1.0.1+5',
          installedBuildNumber: 2,
          minBuildNumber: 5,
        ),
        isTrue,
      );
    });

    test('allows equal or newer versions', () {
      expect(
        ForceUpdateService.isUpdateRequired(
          installedVersion: '1.0.1',
          minSupportedVersion: '1.0.1',
        ),
        isFalse,
      );
      expect(
        ForceUpdateService.isUpdateRequired(
          installedVersion: '1.2.0',
          minSupportedVersion: '1.0.9',
        ),
        isFalse,
      );
      expect(
        ForceUpdateService.isUpdateRequired(
          installedVersion: '2.0',
          minSupportedVersion: '1.9.9',
        ),
        isFalse,
      );
      expect(
        ForceUpdateService.isUpdateRequired(
          installedVersion: '1.0.1',
          minSupportedVersion: '1.0.1',
          installedBuildNumber: 5,
          minBuildNumber: 3,
        ),
        isFalse,
      );
    });

    test('fails safely on malformed versions', () {
      expect(
        ForceUpdateService.isUpdateRequired(
          installedVersion: 'invalid',
          minSupportedVersion: '1.0.2',
        ),
        isFalse,
      );
      expect(
        ForceUpdateService.isUpdateRequired(
          installedVersion: '1.0.1',
          minSupportedVersion: '',
        ),
        isFalse,
      );
    });
  });

  group('ForceUpdateService Remote Config & caching', () {
    test('parses nested force_update from shared app_config JSON', () {
      final snap = _snapshotFromJson({
        'facebook_app_id': '123456789012',
        'facebook_client_token': 'abcdef1234567890abcd',
        'force_update': {
          'min_version': '1.0.5',
          'latest_version': '1.1.0',
          'min_build_number': 10,
          'force': true,
          'title': 'Update Required',
          'message': 'A new version is required to continue using the app.',
          'play_store_url':
              'https://play.google.com/store/apps/details?id=com.crushcall.partner.com',
        },
      });

      final req = ForceUpdateService.evaluate(
        config: snap,
        installed: const AppVersionInfo(versionName: '1.0.1', buildNumber: 2),
      );
      expect(req, isNotNull);
      expect(req!.minVersion, '1.0.5');
      expect(req.latestVersion, '1.1.0');
      expect(
        req.message,
        'A new version is required to continue using the app.',
      );
      expect(
        req.playStoreUrl,
        'https://play.google.com/store/apps/details?id=com.crushcall.partner.com',
      );
    });

    test('respects force: false even when min_version is higher', () {
      final snap = _snapshotFromJson({
        'force_update': {
          'min_version': '2.0.0',
          'force': false,
        },
      });

      final req = ForceUpdateService.evaluate(
        config: snap,
        installed: const AppVersionInfo(versionName: '1.0.1', buildNumber: 2),
      );
      expect(req, isNull);
    });

    test('checkOnce executes only once and fails open when config throws', () async {
      var calls = 0;
      final first = await ForceUpdateService.checkOnce(
        configLoader: () async {
          calls++;
          throw Exception('network timeout');
        },
        versionLoader: () async =>
            const AppVersionInfo(versionName: '1.0.1', buildNumber: 2),
      );
      final second = await ForceUpdateService.checkOnce(
        configLoader: () async {
          calls++;
          return _snapshotFromJson({
            'force_update': {'min_version': '9.9.9'},
          });
        },
      );
      expect(first, isNull);
      expect(second, isNull);
      expect(calls, 1);
    });
  });

  group('ForceUpdate UI barrier', () {
    testWidgets(
      'blocks app navigation, cannot be dismissed by back, and opens Play Store on Update tap',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final launchedUrls = <String>[];
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(ForceUpdateService.channel, (call) async {
              if (call.method == 'openUrl') {
                final args = call.arguments as Map<Object?, Object?>;
                launchedUrls.add('${args['url']}');
                return true;
              }
              return null;
            });
        addTearDown(
          () => TestDefaultBinaryMessengerBinding
              .instance
              .defaultBinaryMessenger
              .setMockMethodCallHandler(ForceUpdateService.channel, null),
        );

        final deps = await fakeDependencies(FakeApi(), token: null);
        await tester.pumpWidget(
          MitraPartnerApp(
            dependencies: deps,
            splashDuration: Duration.zero,
            forceUpdateCheck: () async => const ForceUpdateRequirement(
              installedVersion: '1.0.1',
              minVersion: '1.0.5',
              latestVersion: '1.1.0',
              title: ForceUpdateService.defaultTitle,
              message: ForceUpdateService.defaultMessage,
              playStoreUrl: ForceUpdateService.defaultPlayStoreUrl,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('force-update-barrier')), findsOneWidget);
        expect(
          find.text('A new version is required to continue using the app.'),
          findsOneWidget,
        );
        expect(find.text('Update'), findsOneWidget);

        // Simulated Android system back press must not dismiss the barrier.
        await tester.binding.handlePopRoute();
        await tester.pump();
        expect(find.byKey(const Key('force-update-barrier')), findsOneWidget);

        await tester.tap(find.byKey(const Key('force-update-button')));
        await tester.pump();
        expect(launchedUrls, [
          'https://play.google.com/store/apps/details?id=com.crushcall.partner.com',
        ]);
      },
    );
  });
}
