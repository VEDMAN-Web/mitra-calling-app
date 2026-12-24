import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mitra_user_app/core/config/force_update_service.dart';
import 'package:mitra_user_app/core/widgets/force_update_dialog.dart';

void main() {
  group('ForceUpdateConfig & version comparison', () {
    test('semantic version comparison handles multi-digit and build suffix', () {
      expect(ForceUpdateService.isVersionLower('1.0.5', '1.0.10'), isTrue);
      expect(ForceUpdateService.isVersionLower('1.0.5+5', '1.0.5'), isFalse);
      expect(ForceUpdateService.isVersionLower('v1.0.4', '1.0.5'), isTrue);
      expect(ForceUpdateService.isVersionLower('1.2.0', '1.1.9'), isFalse);
      expect(ForceUpdateService.isVersionLower('2.0', '2.0.1'), isTrue);
      expect(ForceUpdateService.isVersionLower('invalid', '1.0.5'), isFalse);
    });

    test('tryParse handles valid, empty, and malformed JSON', () {
      expect(ForceUpdateConfig.tryParse(''), isNull);
      expect(ForceUpdateConfig.tryParse('not json'), isNull);

      final parsed = ForceUpdateConfig.tryParse('''
      {
        "facebook_app_id": "3043099462711553",
        "facebook_client_token": "8fe0ed0ec513f85f6b72abbe01b1106a",
        "force_update": {
          "enabled": true,
          "force_update": true,
          "min_version": "1.0.6",
          "latest_version": "1.0.7",
          "title": "New Update",
          "message": "Please update.",
          "button_text": "Update",
          "android_store_url": "https://play.google.com/store/apps/details?id=com.crushcall.realvideo.com"
        }
      }
      ''');
      expect(parsed, isNotNull);
      expect(parsed!.enabled, isTrue);
      expect(parsed.forceUpdate, isTrue);
      expect(parsed.minVersion, '1.0.6');
      expect(parsed.latestVersion, '1.0.7');
      expect(parsed.title, 'New Update');
    });

    test('evaluate returns forced, optional, or null appropriately', () {
      const disabled = ForceUpdateConfig(enabled: false, minVersion: '2.0.0');
      expect(
        ForceUpdateService.evaluate(
          config: disabled,
          currentVersion: '1.0.5',
          packageName: 'com.crushcall.realvideo.com',
        ),
        isNull,
      );

      const forced = ForceUpdateConfig(
        enabled: true,
        forceUpdate: true,
        minVersion: '1.0.6',
      );
      final forcedDecision = ForceUpdateService.evaluate(
        config: forced,
        currentVersion: '1.0.5',
        packageName: 'com.crushcall.realvideo.com',
      );
      expect(forcedDecision, isNotNull);
      expect(forcedDecision!.isForced, isTrue);
      expect(forcedDecision.targetVersion, '1.0.6');
      expect(
        forcedDecision.storeUrl,
        'https://play.google.com/store/apps/details?id=com.crushcall.realvideo.com',
      );

      const optional = ForceUpdateConfig(
        enabled: true,
        forceUpdate: false,
        latestVersion: '1.0.8',
      );
      final optDecision = ForceUpdateService.evaluate(
        config: optional,
        currentVersion: '1.0.5',
        packageName: 'com.crushcall.realvideo.com',
      );
      expect(optDecision, isNotNull);
      expect(optDecision!.isForced, isFalse);
      expect(optDecision.targetVersion, '1.0.8');

      expect(
        ForceUpdateService.evaluate(
          config: forced,
          currentVersion: '1.0.6',
          packageName: 'com.crushcall.realvideo.com',
        ),
        isNull,
      );
    });
  });

  group('showForceUpdateDialog', () {
    testWidgets('forced update hides Later button and blocks barrier dismiss', (
      tester,
    ) async {
      var updated = 0;
      const decision = ForceUpdateDecision(
        config: ForceUpdateConfig(
          enabled: true,
          forceUpdate: true,
          minVersion: '1.0.6',
          title: 'Update Required',
          message: 'Please update to continue.',
          buttonText: 'Update Now',
        ),
        currentVersion: '1.0.5',
        targetVersion: '1.0.6',
        isForced: true,
        storeUrl: 'https://play.google.com/store/apps/details?id=com.crushcall.realvideo.com',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: ElevatedButton(
                onPressed: () => showForceUpdateDialog(
                  context,
                  decision: decision,
                  onUpdatePressed: () async {
                    updated++;
                    return true;
                  },
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('force-update-dialog')), findsOneWidget);
      expect(find.text('Update Required'), findsOneWidget);
      expect(find.text('v1.0.5'), findsOneWidget);
      expect(find.text('v1.0.6'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('force-update-later-button')),
        findsNothing,
      );

      // Tapping outside must not close forced dialog.
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('force-update-dialog')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('force-update-button')));
      await tester.pumpAndSettle();
      expect(updated, 1);
    });

    testWidgets('optional update allows tapping Later to dismiss', (
      tester,
    ) async {
      bool? dismissed;
      const decision = ForceUpdateDecision(
        config: ForceUpdateConfig(
          enabled: true,
          forceUpdate: false,
          latestVersion: '1.0.6',
          title: 'Update Available',
          message: 'New features are ready.',
          buttonText: 'Update Now',
          laterButtonText: 'Later',
        ),
        currentVersion: '1.0.5',
        targetVersion: '1.0.6',
        isForced: false,
        storeUrl: 'https://play.google.com/store/apps/details?id=com.crushcall.realvideo.com',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: ElevatedButton(
                onPressed: () async {
                  dismissed = await showForceUpdateDialog(
                    context,
                    decision: decision,
                    onUpdatePressed: () async => true,
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('force-update-later-button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('force-update-dialog')), findsNothing);
      expect(dismissed, isTrue);
    });
  });
}
