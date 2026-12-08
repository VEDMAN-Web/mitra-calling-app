import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mitra_user_app/core/constants/app_strings.dart';
import 'package:mitra_user_app/core/localization/app_language.dart';
import 'package:mitra_user_app/data/repositories/locale_repository.dart';
import 'package:mitra_user_app/features/locale/bloc/locale_bloc.dart';
import 'package:mitra_user_app/features/locale/view/language_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  // AppStrings._language is global/static: never let a test here leak into
  // another by leaving it on Hindi.
  tearDown(() => AppStrings.setLanguage(AppLanguage.en));

  group('LocaleRepository', () {
    test('defaults to English when nothing was ever saved', () async {
      SharedPreferences.setMockInitialValues({});
      final repo = LocaleRepository(prefs: await SharedPreferences.getInstance());
      expect(repo.load(), AppLanguage.en);
    });

    test('saves and restores the chosen language', () async {
      SharedPreferences.setMockInitialValues({});
      final repo = LocaleRepository(prefs: await SharedPreferences.getInstance());
      await repo.save(AppLanguage.hi);
      expect(repo.load(), AppLanguage.hi);
      // A fresh repository over the same storage (simulates app restart).
      final restarted = LocaleRepository(
        prefs: await SharedPreferences.getInstance(),
      );
      expect(restarted.load(), AppLanguage.hi);
    });

    test('an unrecognized saved value falls back to English', () async {
      SharedPreferences.setMockInitialValues({'app_language': 'fr'});
      final repo = LocaleRepository(prefs: await SharedPreferences.getInstance());
      expect(repo.load(), AppLanguage.en);
    });
  });

  group('LocaleBloc', () {
    late LocaleRepository repo;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      repo = LocaleRepository(prefs: await SharedPreferences.getInstance());
    });

    test('starts from the repository and syncs AppStrings at once', () {
      final bloc = LocaleBloc(repository: repo);
      expect(bloc.state.language, AppLanguage.en);
      expect(AppStrings.language, AppLanguage.en);
      bloc.close();
    });

    test('LocaleChanged updates state, AppStrings and persists it', () async {
      final bloc = LocaleBloc(repository: repo);
      bloc.add(const LocaleChanged(AppLanguage.hi));
      await Future<void>.delayed(Duration.zero);
      expect(bloc.state.language, AppLanguage.hi);
      expect(AppStrings.language, AppLanguage.hi);
      expect(AppStrings.callMe, 'मुझे कॉल करें');
      expect(repo.load(), AppLanguage.hi);
      await bloc.close();
    });

    test('picking the same language again is a no-op', () async {
      final bloc = LocaleBloc(repository: repo);
      final emitted = <AppLanguage>[];
      final sub = bloc.stream.listen((s) => emitted.add(s.language));
      bloc.add(const LocaleChanged(AppLanguage.en));
      await Future<void>.delayed(Duration.zero);
      expect(emitted, isEmpty);
      await sub.cancel();
      await bloc.close();
    });
  });

  group('Language sheet', () {
    late LocaleRepository repo;
    late LocaleBloc bloc;

    Future<void> open(WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      repo = LocaleRepository(prefs: await SharedPreferences.getInstance());
      bloc = LocaleBloc(repository: repo);
      addTearDown(bloc.close);
      await tester.pumpWidget(
        BlocProvider<LocaleBloc>.value(
          value: bloc,
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () => showLanguageSheet(context),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    testWidgets('shows both languages, English selected by default', (
      tester,
    ) async {
      await open(tester);
      expect(find.byKey(const ValueKey('language-sheet')), findsOneWidget);
      expect(find.byKey(const ValueKey('language-option-en')), findsOneWidget);
      expect(find.byKey(const ValueKey('language-option-hi')), findsOneWidget);
      expect(find.text('English'), findsOneWidget);
      expect(find.text('हिन्दी'), findsOneWidget);
    });

    testWidgets('picking Hindi updates the bloc, AppStrings, and toasts', (
      tester,
    ) async {
      await open(tester);
      await tester.tap(find.byKey(const ValueKey('language-option-hi')));
      // Not pumpAndSettle: the toast auto-dismisses itself via animation, and
      // pumpAndSettle would run the clock through that whole animation
      // before returning, leaving no toast to find. Pump just enough for the
      // sheet to close, the bloc update to land, and the toast to appear.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(bloc.state.language, AppLanguage.hi);
      expect(AppStrings.language, AppLanguage.hi);
      expect(repo.load(), AppLanguage.hi);
      expect(find.text(AppStrings.languageChanged), findsOneWidget);
    });

    testWidgets('picking the already-selected language just closes', (
      tester,
    ) async {
      await open(tester);
      await tester.tap(find.byKey(const ValueKey('language-option-en')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('language-sheet')), findsNothing);
      expect(bloc.state.language, AppLanguage.en);
    });
  });
}
