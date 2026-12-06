import 'package:etyra/app/composition/backup_file_gateway.dart';
import 'package:etyra/app/composition/providers.dart';
import 'package:etyra/features/backup/data/drift_study_backup_repository.dart';
import 'package:etyra/features/backup/domain/study_backup_models.dart';
import 'package:etyra/features/content_import/data/seed_importer.dart';
import 'package:etyra/features/content_import/data/seed_package.dart';
import 'package:etyra/features/review/data/drift_review_repository.dart';
import 'package:etyra/features/review/domain/review_models.dart';
import 'package:etyra/features/roots/domain/root.dart';
import 'package:etyra/features/roots/presentation/root_learning_fixture_preview.dart';
import 'package:etyra/features/shared/domain/content_types.dart';
import 'package:etyra/features/shared/domain/result.dart';
import 'package:etyra/features/shared/domain/source_ref.dart';
import 'package:etyra/features/words/domain/word.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/drift_widget_test_support.dart';

final class _InMemoryBackupGateway implements BackupFileGateway {
  _InMemoryBackupGateway(this.backupJson);
  final String backupJson;

  @override
  Future<BackupFileExportOutcome> exportJsonFile({
    required String suggestedFileName,
    required String content,
  }) async => const BackupFileExportOutcome(status: BackupFileStatus.completed);

  @override
  Future<BackupFilePickOutcome> pickJsonFile() async => BackupFilePickOutcome(
    status: BackupFileStatus.completed,
    content: backupJson,
    fileName: 'backup.json',
  );
}

SeedPackage _crossTabSeed() {
  final source = SourceRef(
    id: 'ct-src-1',
    title: 'Synthetic Cross-Tab Source',
    locator: 'ct:1',
    licenseName: 'Test-Only',
  );
  return SeedPackage(
    packageId: 'test.cross_tab.refresh',
    version: 1,
    reviewedBy: 'test-suite',
    reviewReference: 'test-ct-001',
    reviewedAt: DateTime.utc(2026, 12, 6),
    approvedForRedistribution: true,
    roots: [
      Root(
        id: 'ct-root-1',
        lemma: 'vis',
        displayForm: '-vis-',
        language: '拉丁语',
        meaning: '看',
        verificationStatus: VerificationStatus.verified,
        sources: [source],
      ),
    ],
    words: [
      Word(
        id: 'ct-word-1',
        word: 'alpha',
        normalizedWord: 'alpha',
        partOfSpeech: 'n.',
        definition: 'the first letter',
        translation: '开始',
        sources: [source],
      ),
      Word(
        id: 'ct-word-2',
        word: 'beta',
        normalizedWord: 'beta',
        partOfSpeech: 'n.',
        definition: 'the second letter',
        translation: '第二',
        sources: [source],
      ),
    ],
  );
}

void main() {
  testWidgets('Tab 3 导入备份后，已挂载的 Tab 0 切回时自动刷新每日计划', (tester) async {
    // Source DB A has ct-word-1 already reviewed & graduated once.
    final dbA = openWidgetTestMemoryDatabase();
    await SeedImporter(dbA).importPackage(_crossTabSeed());
    final reviewRepoA = DriftReviewRepository(dbA);
    for (var i = 0; i < 3; i++) {
      final res = await reviewRepoA.submitReview(
        ReviewSubmissionInput(
          contentType: ContentType.word,
          contentId: 'ct-word-1',
          rating: FsrsRating.good,
          responseMilliseconds: 500,
        ),
      );
      final state = (res as Success<ReviewSubmissionResult>).value.updatedState;
      if (state.state == FsrsMemoryState.review) break;
    }
    final exported = await DriftStudyBackupRepository(dbA).exportBackup();
    final backupJson = (exported as Success<StudyBackupExportResult>).value.json;

    // Target DB B starts fresh with 2 new roots.
    final dbB = openWidgetTestMemoryDatabase();
    await SeedImporter(dbB).importPackage(_crossTabSeed());

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(dbB),
          backupFileGatewayProvider.overrideWithValue(
            _InMemoryBackupGateway(backupJson),
          ),
        ],
        child: const CupertinoApp(home: RootLearningFixturePreview()),
      ),
    );
    await tester.pumpAndSettle();

    // Tab 0 initially shows 2 new items.
    expect(find.text('待复习 0 · 新学 2'), findsOneWidget);

    // Switch to Tab 3 (Settings) and import the backup from dbA.
    await tester.tap(find.text('设置').last);
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(find.text('从备份文件合并恢复'), 200);
    await tester.ensureVisible(find.text('从备份文件合并恢复'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('从备份文件合并恢复'));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(find.text('确认合并恢复'), 200);
    await tester.tap(find.text('确认合并恢复'));
    await tester.pumpAndSettle();

    // Switch back to mounted Tab 0 -> DailyStudyPlan refreshed automatically.
    await tester.tap(find.text('学习').last);
    await tester.pumpAndSettle();

    expect(find.text('待复习 0 · 新学 1'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Tab 0 完成复习评分后，已挂载的 Tab 3 有效复习计数即时 +1', (tester) async {
    final db = openWidgetTestMemoryDatabase();
    await SeedImporter(db).importPackage(_crossTabSeed());

    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: const CupertinoApp(home: RootLearningFixturePreview()),
      ),
    );
    await tester.pumpAndSettle();

    // Mount Tab 3 (Settings) first so it stays alive in CupertinoTabScaffold.
    await tester.tap(find.text('设置').last);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('已累计有效复习：0 / 400 条'), 200);
    expect(find.text('已累计有效复习：0 / 400 条'), findsOneWidget);

    // Switch to Tab 0, complete a review rating, and return.
    await tester.tap(find.text('学习').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('开始今日学习'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('显示答案'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('记得'));
    await tester.pumpAndSettle();

    // Exit back to Tab 0.
    await tester.tap(find.text('退出'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('结束学习'));
    await tester.pumpAndSettle();

    // Switch back to already-mounted Tab 3 -> valid review count updated to 1.
    await tester.tap(find.text('设置').last);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('已累计有效复习：1 / 400 条'), 200);
    expect(find.text('已累计有效复习：1 / 400 条'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
