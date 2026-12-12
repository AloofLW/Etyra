import 'dart:convert';

import 'package:etyra/app/composition/content_package_file_gateway.dart';
import 'package:etyra/app/composition/providers.dart';
import 'package:etyra/features/content_import/data/drift_content_package_repository.dart';
import 'package:etyra/features/review/data/drift_review_repository.dart';
import 'package:etyra/features/review/domain/review_models.dart';
import 'package:etyra/features/roots/presentation/root_learning_fixture_preview.dart';
import 'package:etyra/features/settings/presentation/settings_page.dart';
import 'package:etyra/features/shared/data/drift_content_repository.dart';
import 'package:etyra/features/shared/domain/catalog_overview.dart';
import 'package:etyra/features/shared/domain/content_types.dart';
import 'package:etyra/features/shared/domain/result.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/drift_widget_test_support.dart';

final class _FakeContentPackageFileGateway
    implements ContentPackageFileGateway {
  ContentPackageFilePickOutcome nextOutcome =
      const ContentPackageFilePickOutcome(
        status: ContentPackageFileStatus.cancelled,
      );

  @override
  Future<ContentPackageFilePickOutcome> pickPackageFile() async => nextOutcome;
}

String _buildSeedJson({
  String packageId = 'etyra-manual-pack',
  int version = 1,
  String rootId = 'root.port',
  String rootForm = 'port-',
  String rootMeaning = 'carry',
  String wordId = 'word.export',
  String wordText = 'export',
  String wordTranslation = '出口；输出',
  String wordReviewStatus = 'approved',
}) => jsonEncode({
  'format': 'etyra-seed-package',
  'formatVersion': 1,
  'packageId': packageId,
  'version': version,
  'review': {
    'reviewedBy': 'Etyra Editorial',
    'reviewReference': 'ET-10C-TEST',
    'reviewedAt': '2026-12-12T10:00:00Z',
    'approvedForRedistribution': true,
  },
  'sources': [
    {
      'id': 'src-cc-by-sa',
      'title': 'Wiktionary Open Etymology',
      'url': 'https://example.invalid/wiktionary',
      'licenseName': 'CC BY-SA 4.0',
      'attributionText': 'Wiktionary Contributors (CC BY-SA 4.0)',
      'redistributionDecision': 'approved_for_redistribution',
    },
  ],
  'roots': [
    {
      'id': rootId,
      'lemma': rootForm.replaceAll('-', ''),
      'displayForm': rootForm,
      'language': 'Latin',
      'meaning': rootMeaning,
      'originNote': 'Latin origin',
      'reviewStatus': 'approved',
      'verificationStatus': 'verified',
      'sourceIds': ['src-cc-by-sa'],
    },
  ],
  'affixes': const <Map<String, Object?>>[],
  'words': [
    {
      'id': wordId,
      'word': wordText,
      'normalizedWord': wordText.toLowerCase(),
      'partOfSpeech': 'v.',
      'definition': 'test definition for $wordText',
      'translation': wordTranslation,
      'pronunciationRef': null,
      'reviewStatus': wordReviewStatus,
      'sourceIds': ['src-cc-by-sa'],
    },
  ],
  'components': [
    {
      'wordId': wordId,
      'componentType': 'root',
      'componentId': rootId,
      'role': 'root',
      'confidence': 0.95,
      'reviewStatus': 'approved',
      'sourceIds': ['src-cc-by-sa'],
    },
  ],
  'examples': const <Map<String, Object?>>[],
});

Future<void> _tapScrollable(WidgetTester tester, String label) async {
  final finder = find.text(label);
  await tester.scrollUntilVisible(finder, 250);
  await tester.ensureVisible(finder.last);
  await tester.pumpAndSettle();
  await tester.tap(finder.last);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('设置 -> 词库包管理完整两步导入闭环与清单/统计即时刷新', (tester) async {
    final db = openWidgetTestMemoryDatabase();
    final gateway = _FakeContentPackageFileGateway();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          contentPackageFileGatewayProvider.overrideWithValue(gateway),
        ],
        child: const CupertinoApp(home: SettingsPage()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('本地词库尚未导入。'), 250);
    expect(find.text('本地词库尚未导入。'), findsOneWidget);

    await _tapScrollable(tester, '词库包管理与手动导入');
    expect(find.text('手动词库包管理'), findsOneWidget);
    expect(find.text('当前尚未通过词库包导入任何额外内容包。'), findsOneWidget);

    // Step 1: Pick valid package -> enters pre-import inspection page with 0 writes.
    gateway.nextOutcome = ContentPackageFilePickOutcome(
      status: ContentPackageFileStatus.completed,
      fileName: 'manual_pack_v1.etyra',
      content: _buildSeedJson(),
    );
    await _tapScrollable(tester, '从文件导入词库包');

    expect(find.text('词库包预检'), findsOneWidget);
    expect(find.text('文件：manual_pack_v1.etyra'), findsOneWidget);
    expect(find.text('包标识：etyra-manual-pack'), findsOneWidget);
    expect(
      find.text('SHA-256 仅用于校验文件完整性，不代表发布者身份认证。'),
      findsOneWidget,
    );

    final beforeOverview =
        await DriftContentRepository(db).getCatalogOverview()
            as Success<CatalogOverview>;
    expect(beforeOverview.value.rootCount, 0);
    expect(beforeOverview.value.wordCount, 0);

    // Step 2: Confirm import -> writes atomically, updates list & Settings overview.
    await _tapScrollable(tester, '确认导入词库包');
    expect(find.text('词库包导入已完成'), findsOneWidget);
    expect(find.text('etyra-manual-pack · v1'), findsOneWidget);

    final afterOverview =
        await DriftContentRepository(db).getCatalogOverview()
            as Success<CatalogOverview>;
    expect(afterOverview.value.rootCount, 1);
    expect(afterOverview.value.wordCount, 1);

    await tester.tap(find.text('返回'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('已导入 1 个词根 · 1 个单词'), 250);
    expect(find.text('已导入 1 个词根 · 1 个单词'), findsOneWidget);
  });

  testWidgets('取消选文件与网关错误(超大/非UTF8)展示诚实中文提示且零写入', (tester) async {
    final db = openWidgetTestMemoryDatabase();
    final gateway = _FakeContentPackageFileGateway();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          contentPackageFileGatewayProvider.overrideWithValue(gateway),
        ],
        child: const CupertinoApp(home: SettingsPage()),
      ),
    );
    await tester.pumpAndSettle();
    await _tapScrollable(tester, '词库包管理与手动导入');

    // Cancelled
    gateway.nextOutcome = const ContentPackageFilePickOutcome(
      status: ContentPackageFileStatus.cancelled,
    );
    await _tapScrollable(tester, '从文件导入词库包');
    expect(find.text('已取消选择词库包。'), findsOneWidget);

    // Too large
    gateway.nextOutcome = const ContentPackageFilePickOutcome(
      status: ContentPackageFileStatus.failed,
      errorCode: 'content_import.file_too_large',
    );
    await _tapScrollable(tester, '从文件导入词库包');
    expect(find.text('词库包导入未完成'), findsOneWidget);
    expect(find.text('词库包文件超过 25 MB 限制，无法安全读取。'), findsOneWidget);

    // Invalid UTF-8
    gateway.nextOutcome = const ContentPackageFilePickOutcome(
      status: ContentPackageFileStatus.failed,
      errorCode: 'content_import.invalid_utf8',
    );
    await _tapScrollable(tester, '从文件导入词库包');
    expect(
      find.text('所选文件不是有效的 UTF-8 文本（请勿选择压缩包或表格文件）。'),
      findsOneWidget,
    );
  });

  testWidgets('幂等重导、篡改载荷、同 ID 冲突与未审核包均在预检阻断且零写入', (tester) async {
    final db = openWidgetTestMemoryDatabase();
    final gateway = _FakeContentPackageFileGateway();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          contentPackageFileGatewayProvider.overrideWithValue(gateway),
        ],
        child: const CupertinoApp(home: SettingsPage()),
      ),
    );
    await tester.pumpAndSettle();
    await _tapScrollable(tester, '词库包管理与手动导入');

    // Seed initial v1 package.
    final v1Json = _buildSeedJson();
    gateway.nextOutcome = ContentPackageFilePickOutcome(
      status: ContentPackageFileStatus.completed,
      fileName: 'pack_v1.json',
      content: v1Json,
    );
    await _tapScrollable(tester, '从文件导入词库包');
    await _tapScrollable(tester, '确认导入词库包');
    expect(find.text('词库包导入已完成'), findsOneWidget);

    // 1. Identical re-import -> alreadyImported, confirm disabled.
    gateway.nextOutcome = ContentPackageFilePickOutcome(
      status: ContentPackageFileStatus.completed,
      fileName: 'pack_v1_copy.json',
      content: v1Json,
    );
    await _tapScrollable(tester, '从文件导入词库包');
    expect(find.text('该词库包版本已导入，本次不会重复写入。'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('确认导入词库包'), 250);
    expect(
      tester
          .widget<CupertinoButton>(
            find.widgetWithText(CupertinoButton, '确认导入词库包'),
          )
          .onPressed,
      isNull,
    );
    await _tapScrollable(tester, '取消');

    // 2. Same (packageId, version) with modified payload -> versionPayloadConflict.
    gateway.nextOutcome = ContentPackageFilePickOutcome(
      status: ContentPackageFileStatus.completed,
      fileName: 'pack_v1_tampered.json',
      content: _buildSeedJson(wordTranslation: '篡改释义'),
    );
    await _tapScrollable(tester, '从文件导入词库包');
    expect(find.textContaining('当前文件内容与已安装版本不一致'), findsWidgets);
    await tester.scrollUntilVisible(find.text('确认导入词库包'), 250);
    expect(
      tester
          .widget<CupertinoButton>(
            find.widgetWithText(CupertinoButton, '确认导入词库包'),
          )
          .onPressed,
      isNull,
    );
    await _tapScrollable(tester, '取消');

    // 3. Different packageId with conflicting content on same word ID -> contentConflict.
    gateway.nextOutcome = ContentPackageFilePickOutcome(
      status: ContentPackageFileStatus.completed,
      fileName: 'pack_conflict.json',
      content: _buildSeedJson(
        packageId: 'etyra-other-pack',
        wordTranslation: '冲突释义',
      ),
    );
    await _tapScrollable(tester, '从文件导入词库包');
    expect(find.textContaining('内容冲突'), findsWidgets);
    await tester.scrollUntilVisible(find.text('确认导入词库包'), 250);
    expect(
      tester
          .widget<CupertinoButton>(
            find.widgetWithText(CupertinoButton, '确认导入词库包'),
          )
          .onPressed,
      isNull,
    );
    await _tapScrollable(tester, '取消');

    // 4. Unapproved record -> invalid.
    gateway.nextOutcome = ContentPackageFilePickOutcome(
      status: ContentPackageFileStatus.completed,
      fileName: 'pack_unapproved.json',
      content: _buildSeedJson(
        packageId: 'etyra-unapproved-pack',
        rootId: 'root.mit',
        rootForm: 'mit-',
        wordId: 'word.emit',
        wordText: 'emit',
        wordReviewStatus: 'pending',
      ),
    );
    await _tapScrollable(tester, '从文件导入词库包');
    expect(find.textContaining('词库包未通过格式、审核或来源许可校验'), findsWidgets);
    await tester.scrollUntilVisible(find.text('确认导入词库包'), 250);
    expect(
      tester
          .widget<CupertinoButton>(
            find.widgetWithText(CupertinoButton, '确认导入词库包'),
          )
          .onPressed,
      isNull,
    );
    await _tapScrollable(tester, '取消');

    // Verify DB still has only the 1 original root & 1 word.
    final overview =
        await DriftContentRepository(db).getCatalogOverview()
            as Success<CatalogOverview>;
    expect(overview.value.rootCount, 1);
    expect(overview.value.wordCount, 1);
  });

  testWidgets('跨 Tab 实时刷新：导入新词库包后已挂载的 Tab 0/1/2 与 A-Z 索引即时更新且不改学习进度', (
    tester,
  ) async {
    final db = openWidgetTestMemoryDatabase();
    final gateway = _FakeContentPackageFileGateway();

    // Pre-seed an initial package (`act-` / `action`) and submit a review
    // so user study progress exists before importing the second package.
    await DriftContentPackageRepository(db).importPackageJson(
      _buildSeedJson(
        packageId: 'etyra-init-pack',
        rootId: 'root.act',
        rootForm: 'act-',
        rootMeaning: 'do, drive',
        wordId: 'word.action',
        wordText: 'action',
        wordTranslation: '行动',
      ),
    );
    final reviewRepo = DriftReviewRepository(db);
    await reviewRepo.submitReview(
      ReviewSubmissionInput(
        contentType: ContentType.root,
        contentId: 'root.act',
        rating: FsrsRating.good,
        responseMilliseconds: 500,
      ),
    );
    final beforeState =
        (await reviewRepo.getCardState(ContentType.root, 'root.act')
                as Success<FsrsCardState>)
            .value;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          contentPackageFileGatewayProvider.overrideWithValue(gateway),
        ],
        child: const CupertinoApp(home: RootLearningFixturePreview()),
      ),
    );
    await tester.pumpAndSettle();

    // Visit Tab 0, Tab 1, and Tab 2 before importing.
    expect(
      find.text('本地词库已就绪 · 1 个词根 · 1 个单词 · 学习记录保存在本机。'),
      findsOneWidget,
    );

    await tester.tap(find.text('词根').last);
    await tester.pumpAndSettle();
    expect(find.text('act-'), findsOneWidget);
    expect(find.text('port-'), findsNothing);

    await tester.tap(find.text('单词').last);
    await tester.pumpAndSettle();
    expect(find.text('action'), findsOneWidget);
    expect(find.text('export'), findsNothing);

    // Switch to Tab 3 and import a new package containing `port-` and `export`.
    await tester.tap(find.text('设置').last);
    await tester.pumpAndSettle();
    await _tapScrollable(tester, '词库包管理与手动导入');

    gateway.nextOutcome = ContentPackageFilePickOutcome(
      status: ContentPackageFileStatus.completed,
      fileName: 'batch_port.etyra',
      content: _buildSeedJson(),
    );
    await _tapScrollable(tester, '从文件导入词库包');
    await _tapScrollable(tester, '确认导入词库包');
    expect(find.text('词库包导入已完成'), findsOneWidget);

    await tester.tap(find.text('返回'));
    await tester.pumpAndSettle();

    // Tab 0 immediately shows updated catalog counts.
    await tester.tap(find.text('学习').last);
    await tester.pumpAndSettle();
    expect(
      find.text('本地词库已就绪 · 2 个词根 · 2 个单词 · 学习记录保存在本机。'),
      findsOneWidget,
    );

    // Tab 1 immediately shows newly imported root `port-`.
    await tester.tap(find.text('词根').last);
    await tester.pumpAndSettle();
    expect(find.text('port-'), findsOneWidget);

    // Tab 2 immediately shows newly imported word `export` and A-Z index `E`.
    await tester.tap(find.text('单词').last);
    await tester.pumpAndSettle();
    expect(find.text('export'), findsOneWidget);
    expect(find.text('E'), findsWidgets);

    // Verify pre-existing FsrsCardState was never altered.
    final afterState =
        (await reviewRepo.getCardState(ContentType.root, 'root.act')
                as Success<FsrsCardState>)
            .value;
    expect(afterState.state, beforeState.state);
    expect(afterState.reps, beforeState.reps);
    expect(afterState.stability, beforeState.stability);
  });
}
