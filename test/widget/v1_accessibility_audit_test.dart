import 'dart:convert';

import 'package:etyra/app/composition/providers.dart';
import 'package:etyra/database/app_database.dart';
import 'package:etyra/features/content_import/data/drift_content_package_repository.dart';
import 'package:etyra/features/review/domain/review_models.dart';
import 'package:etyra/features/review/presentation/daily_review_page.dart';
import 'package:etyra/features/review/presentation/review_stats_views.dart';
import 'package:etyra/features/roots/presentation/affix_views.dart';
import 'package:etyra/features/roots/presentation/learner_home_view.dart';
import 'package:etyra/features/roots/presentation/root_catalog_page.dart';
import 'package:etyra/features/roots/presentation/widgets/fixture_widgets.dart';
import 'package:etyra/features/settings/presentation/content_package_views.dart';
import 'package:etyra/features/settings/presentation/settings_page.dart';
import 'package:etyra/features/shared/domain/content_types.dart';
import 'package:etyra/features/shared/domain/result.dart';
import 'package:etyra/features/study/domain/study_models.dart';
import 'package:etyra/features/study/presentation/study_session_page.dart';
import 'package:etyra/features/words/presentation/word_catalog_page.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/drift_widget_test_support.dart';

double _contrastRatio(Color a, Color b) {
  final l1 = a.computeLuminance();
  final l2 = b.computeLuminance();
  final lighter = l1 > l2 ? l1 : l2;
  final darker = l1 > l2 ? l2 : l1;
  return (lighter + 0.05) / (darker + 0.05);
}

Future<AppDatabase> _seedAuditDatabase() async {
  final db = openWidgetTestMemoryDatabase();
  final json = jsonEncode({
    'format': 'etyra-seed-package',
    'formatVersion': 1,
    'packageId': 'etyra-a11y-audit-pack',
    'version': 1,
    'review': {
      'reviewedBy': 'Etyra Editorial',
      'reviewReference': 'ET-17-AUDIT',
      'reviewedAt': '2026-12-19T10:00:00Z',
      'approvedForRedistribution': true,
    },
    'sources': [
      {
        'id': 'src-wikt',
        'title': 'English Wiktionary',
        'url': 'https://en.wiktionary.org/wiki/react',
        'licenseName': 'CC BY-SA 4.0',
        'attributionText': 'Wiktionary Contributors (CC BY-SA 4.0)',
        'redistributionDecision': 'approved_for_redistribution',
      },
    ],
    'roots': [
      {
        'id': 'root.act',
        'lemma': 'act',
        'displayForm': 'act- / ag-',
        'language': 'Latin',
        'meaning': 'do, drive; 行动，驱使',
        'originNote': 'Latin agere',
        'reviewStatus': 'approved',
        'verificationStatus': 'verified',
        'sourceIds': ['src-wikt'],
      },
    ],
    'affixes': [
      {
        'id': 'affix.prefix.re',
        'form': 're-',
        'kind': 'prefix',
        'meaning': '再；重新；回',
        'reviewStatus': 'approved',
        'verificationStatus': 'verified',
        'sourceIds': ['src-wikt'],
      },
    ],
    'words': [
      {
        'id': 'word.react',
        'word': 'react',
        'normalizedWord': 'react',
        'partOfSpeech': 'v.',
        'definition': 'respond or behave in a particular way',
        'translation': '反应；回应',
        'pronunciationRef': null,
        'reviewStatus': 'approved',
        'sourceIds': ['src-wikt'],
      },
    ],
    'components': [
      {
        'wordId': 'word.react',
        'componentType': 'root',
        'componentId': 'root.act',
        'role': 'root',
        'confidence': 0.96,
        'reviewStatus': 'approved',
        'sourceIds': ['src-wikt'],
      },
      {
        'wordId': 'word.react',
        'componentType': 'affix',
        'componentId': 'affix.prefix.re',
        'role': 'prefix',
        'confidence': 0.95,
        'reviewStatus': 'approved',
        'sourceIds': ['src-wikt'],
      },
    ],
    'examples': const <Map<String, Object?>>[],
  });
  final res = await DriftContentPackageRepository(db).importPackageJson(json);
  expect(res, isA<Success<Object>>());
  return db;
}

Widget _appShell(
  AppDatabase db,
  Widget page, {
  required Brightness brightness,
}) => ProviderScope(
  overrides: [appDatabaseProvider.overrideWithValue(db)],
  child: MediaQuery(
    data: MediaQueryData(
      size: const Size(390, 844),
      textScaler: const TextScaler.linear(2.0),
      platformBrightness: brightness,
    ),
    child: CupertinoApp(
      theme: CupertinoThemeData(brightness: brightness),
      home: page,
    ),
  ),
);

void main() {
  for (final brightness in [Brightness.light, Brightness.dark]) {
    final modeName = brightness == Brightness.light ? '浅色' : '深色';

    testWidgets('$modeName + 2x 动态字体：核心配色满足 WCAG AA 4.5:1 对比度', (tester) async {
      await tester.pumpWidget(
        CupertinoApp(
          theme: CupertinoThemeData(brightness: brightness),
          home: Builder(
            builder: (context) {
              final bg = FixtureTokens.background(context);
              final surface = FixtureTokens.surface(context);
              final secondary = FixtureTokens.secondary(context);
              final accent = FixtureTokens.accent(context);
              final action = FixtureTokens.warmAction.resolveFrom(context);

              expect(_contrastRatio(secondary, bg), greaterThanOrEqualTo(4.5));
              expect(
                _contrastRatio(secondary, surface),
                greaterThanOrEqualTo(4.5),
              );
              expect(_contrastRatio(accent, bg), greaterThanOrEqualTo(4.5));
              expect(
                _contrastRatio(accent, surface),
                greaterThanOrEqualTo(4.5),
              );
              expect(
                _contrastRatio(CupertinoColors.white, action),
                greaterThanOrEqualTo(4.5),
              );
              return const SizedBox.shrink();
            },
          ),
        ),
      );
      await tester.pump();
    });

    testWidgets('$modeName + 2x 动态字体：全部核心页面零溢出与关键按钮 >=44pt', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2.0;
      tester.platformDispatcher.platformBrightnessTestValue = brightness;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
        tester.platformDispatcher.clearTextScaleFactorTestValue();
        tester.platformDispatcher.clearPlatformBrightnessTestValue();
      });

      final db = await _seedAuditDatabase();

      // 1. Tab 0 CatalogHomePage
      await tester.pumpWidget(
        _appShell(
          db,
          const CatalogHomePage(key: ValueKey('home')),
          brightness: brightness,
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final ctaSize = tester.getSize(
        find.widgetWithText(CupertinoButton, '开始今日学习'),
      );
      expect(ctaSize.height, greaterThanOrEqualTo(44));

      // 2. ReviewStatsPage
      await tester.pumpWidget(
        _appShell(
          db,
          const ReviewStatsPage(key: ValueKey('stats')),
          brightness: brightness,
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // 3. Tab 1 RootCatalogPage (roots & affixes) + AffixCatalogDetailPage
      await tester.pumpWidget(
        _appShell(
          db,
          const RootCatalogPage(key: ValueKey('roots')),
          brightness: brightness,
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('词缀'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(
        _appShell(
          db,
          const AffixCatalogDetailPage(
            key: ValueKey('affix-detail'),
            affixId: 'affix.prefix.re',
          ),
          brightness: brightness,
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // 4. Tab 2 WordCatalogPage (with A-Z bar) + WordCatalogDetailPage
      await tester.pumpWidget(
        _appShell(
          db,
          const WordCatalogPage(key: ValueKey('words')),
          brightness: brightness,
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(
        _appShell(
          db,
          const WordCatalogDetailPage(
            key: ValueKey('word-detail'),
            wordId: 'word.react',
          ),
          brightness: brightness,
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // 5. DailyReviewPage (front & revealed) + StudySessionPage
      await tester.pumpWidget(
        _appShell(
          db,
          const DailyReviewPage(
            key: ValueKey('daily-review'),
            initialItems: [
              PlannedStudyItem(
                contentType: ContentType.word,
                contentId: 'word.react',
                reason: PlannedCardReason.anchoredNewWord,
                anchorRootId: 'root.act',
              ),
            ],
            ratingMode: ReviewRatingMode.threeKey,
          ),
          brightness: brightness,
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.scrollUntilVisible(find.text('显示答案'), 250);
      await tester.ensureVisible(find.text('显示答案'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('显示答案'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.scrollUntilVisible(find.text('记得'), 250);
      expect(find.text('记得'), findsOneWidget);

      await tester.pumpWidget(
        _appShell(
          db,
          const StudySessionPage(
            key: ValueKey('study-session'),
            mode: StudyMode.words,
          ),
          brightness: brightness,
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // 6. Tab 3 SettingsPage + ContentPackageManagementPage
      await tester.pumpWidget(
        _appShell(
          db,
          const SettingsPage(key: ValueKey('settings')),
          brightness: brightness,
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(
        _appShell(
          db,
          const ContentPackageManagementPage(key: ValueKey('pkg-mgmt')),
          brightness: brightness,
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }
}
