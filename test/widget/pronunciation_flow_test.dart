import 'dart:convert';

import 'package:etyra/app/composition/pronunciation_gateway.dart';
import 'package:etyra/app/composition/providers.dart';
import 'package:etyra/database/app_database.dart';
import 'package:etyra/features/content_import/data/drift_content_package_repository.dart';
import 'package:etyra/features/review/data/drift_study_preferences_repository.dart';
import 'package:etyra/features/review/domain/review_models.dart';
import 'package:etyra/features/review/presentation/daily_review_page.dart';
import 'package:etyra/features/settings/presentation/settings_page.dart';
import 'package:etyra/features/shared/domain/content_types.dart';
import 'package:etyra/features/shared/domain/result.dart';
import 'package:etyra/features/study/domain/study_models.dart';
import 'package:etyra/features/study/presentation/study_session_page.dart';
import 'package:etyra/features/words/presentation/pronunciation_views.dart';
import 'package:etyra/features/words/presentation/word_catalog_page.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/drift_widget_test_support.dart';

final class _FakePronunciationGateway implements PronunciationGateway {
  _FakePronunciationGateway({
    this.status = PronunciationStatus.completed,
    this.errorCode,
  });

  PronunciationStatus status;
  String? errorCode;
  final List<(String, String)> spoken = [];
  int stopCalls = 0;

  @override
  Future<PronunciationOutcome> speak({
    required String text,
    required String languageTag,
  }) async {
    spoken.add((text, languageTag));
    return PronunciationOutcome(status: status, errorCode: errorCode);
  }

  @override
  Future<void> stop() async {
    stopCalls++;
  }
}

Future<void> _seedPronunciationCatalog(AppDatabase db) async {
  final json = jsonEncode({
    'format': 'etyra-seed-package',
    'formatVersion': 1,
    'packageId': 'etyra-pronunciation-flow',
    'version': 1,
    'review': {
      'reviewedBy': 'Etyra Editorial',
      'reviewReference': 'ET-12-TEST',
      'reviewedAt': '2026-12-13T10:00:00Z',
      'approvedForRedistribution': true,
    },
    'sources': [
      {
        'id': 'src-cc0',
        'title': 'Core CC0 Lexicon',
        'url': 'https://example.invalid/cc0',
        'licenseName': 'CC0 1.0',
        'redistributionDecision': 'approved_for_redistribution',
      },
    ],
    'roots': [
      {
        'id': 'root.act',
        'lemma': 'act',
        'displayForm': 'act-',
        'language': 'Latin',
        'meaning': 'do, drive',
        'originNote': 'Latin agere',
        'reviewStatus': 'approved',
        'verificationStatus': 'verified',
        'sourceIds': ['src-cc0'],
      },
    ],
    'affixes': const <Map<String, Object?>>[],
    'words': [
      {
        'id': 'word.action',
        'word': 'action',
        'normalizedWord': 'action',
        'partOfSpeech': 'n.',
        'definition': 'the process of doing something',
        'translation': '行动；行为',
        'pronunciationRef': null,
        'reviewStatus': 'approved',
        'sourceIds': ['src-cc0'],
      },
    ],
    'components': [
      {
        'wordId': 'word.action',
        'componentType': 'root',
        'componentId': 'root.act',
        'role': 'root',
        'confidence': 0.98,
        'reviewStatus': 'approved',
        'sourceIds': ['src-cc0'],
      },
    ],
    'examples': const <Map<String, Object?>>[],
  });
  final res = await DriftContentPackageRepository(db).importPackageJson(json);
  expect(res, isA<Success<Object>>());
}

Future<void> _scrollAndTap(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(finder, 250);
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('设置页切换英音、开启自动朗读并落库，试听触发 speak(action, en-GB)', (
    tester,
  ) async {
    final db = openWidgetTestMemoryDatabase();
    final prefsRepo = DriftStudyPreferencesRepository(db);
    final gateway = _FakePronunciationGateway();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          pronunciationGatewayProvider.overrideWithValue(gateway),
        ],
        child: const CupertinoApp(home: SettingsPage()),
      ),
    );
    await tester.pumpAndSettle();

    await _scrollAndTap(tester, find.text('英音'));
    await _scrollAndTap(tester, find.byType(CupertinoSwitch).last);

    final saved =
        (await prefsRepo.getPreferences() as Success<StudyPreferences>).value;
    expect(saved.pronunciationAccent, PronunciationAccent.enGb);
    expect(saved.autoPlayPronunciation, isTrue);

    await _scrollAndTap(tester, find.text('试听发音'));
    expect(gateway.spoken, [('action', 'en-GB')]);
    expect(find.text('已试听示例单词 action（英音）。'), findsOneWidget);
  });

  testWidgets('单词详情页点读触发首选口音 speak，退出页面触发 stop', (tester) async {
    final db = openWidgetTestMemoryDatabase();
    await _seedPronunciationCatalog(db);
    await DriftStudyPreferencesRepository(db).updatePreferences(
      StudyPreferences.defaults.copyWith(
        pronunciationAccent: PronunciationAccent.enGb,
      ),
    );
    final gateway = _FakePronunciationGateway();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          pronunciationGatewayProvider.overrideWithValue(gateway),
        ],
        child: CupertinoApp(
          home: Builder(
            builder: (context) => CupertinoPageScaffold(
              child: Center(
                child: CupertinoButton(
                  onPressed: () => Navigator.of(context).push<void>(
                    CupertinoPageRoute<void>(
                      builder: (_) =>
                          const WordCatalogDetailPage(wordId: 'word.action'),
                    ),
                  ),
                  child: const Text('打开详情'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('打开详情'));
    await tester.pumpAndSettle();

    await tester.tap(find.byType(WordPronunciationButton));
    await tester.pumpAndSettle();
    expect(gateway.spoken, [('action', 'en-GB')]);

    await tester.tap(find.text('返回'));
    await tester.pumpAndSettle();
    expect(gateway.stopCalls, greaterThanOrEqualTo(1));
  });

  testWidgets('DailyReviewPage 单词卡点读/自动播报、词根卡隐藏发音按钮、切卡与退出 stop', (
    tester,
  ) async {
    final db = openWidgetTestMemoryDatabase();
    await _seedPronunciationCatalog(db);
    final gateway = _FakePronunciationGateway();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          pronunciationGatewayProvider.overrideWithValue(gateway),
        ],
        child: const CupertinoApp(
          home: DailyReviewPage(
            initialItems: [
              PlannedStudyItem(
                contentType: ContentType.word,
                contentId: 'word.action',
                reason: PlannedCardReason.anchoredNewWord,
                anchorRootId: 'root.act',
              ),
              PlannedStudyItem(
                contentType: ContentType.root,
                contentId: 'root.act',
                reason: PlannedCardReason.dueReview,
              ),
            ],
            ratingMode: ReviewRatingMode.threeKey,
            pronunciationAccent: PronunciationAccent.enUs,
            autoPlayPronunciation: true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Word card: tap manual pronunciation button.
    expect(find.byType(WordPronunciationButton), findsOneWidget);
    await tester.tap(find.byType(WordPronunciationButton));
    await tester.pumpAndSettle();
    expect(gateway.spoken.length, 1);
    expect(gateway.spoken.first, ('action', 'en-US'));

    // Reveal answer -> auto-plays pronunciation once.
    await tester.tap(find.text('显示答案'));
    await tester.pumpAndSettle();
    expect(gateway.spoken.length, 2);
    expect(gateway.spoken.last, ('action', 'en-US'));

    // Rate `记得` -> advances to root card & stops previous audio.
    await tester.tap(find.text('记得'));
    await tester.pumpAndSettle();
    expect(gateway.stopCalls, greaterThanOrEqualTo(2));

    // Root card must NOT render WordPronunciationButton.
    expect(find.text('act-'), findsOneWidget);
    expect(find.byType(WordPronunciationButton), findsNothing);
  });

  testWidgets('StudySessionPage 单词卡显示发音按钮、词根卡不显示，unavailable 不阻塞评分', (
    tester,
  ) async {
    final db = openWidgetTestMemoryDatabase();
    await _seedPronunciationCatalog(db);
    final unavailableGateway = _FakePronunciationGateway(
      status: PronunciationStatus.unavailable,
      errorCode: 'pronunciation.unavailable',
    );

    // Word session with unavailable gateway
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          pronunciationGatewayProvider.overrideWithValue(unavailableGateway),
        ],
        child: const CupertinoApp(
          home: StudySessionPage(mode: StudyMode.words),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(WordPronunciationButton), findsOneWidget);
    await tester.tap(find.byType(WordPronunciationButton));
    await tester.pumpAndSettle();
    expect(find.text('当前运行环境暂不支持系统离线语音朗读。'), findsOneWidget);

    // Study flow remains unblocked.
    await tester.tap(find.text('显示答案'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('知道了'));
    await tester.pumpAndSettle();
    expect(find.text('查看总结'), findsOneWidget);

    // Root session must NOT display WordPronunciationButton.
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          pronunciationGatewayProvider.overrideWithValue(unavailableGateway),
        ],
        child: const CupertinoApp(
          home: StudySessionPage(
            key: ValueKey('root-session'),
            mode: StudyMode.roots,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(WordPronunciationButton), findsNothing);
  });
}
