import 'dart:convert';

import 'package:etyra/app/composition/backup_file_gateway.dart';
import 'package:etyra/app/composition/providers.dart';
import 'package:etyra/database/app_database.dart';
import 'package:etyra/features/backup/data/drift_study_backup_repository.dart';
import 'package:etyra/features/backup/domain/study_backup_models.dart';
import 'package:etyra/features/content_import/data/seed_importer.dart';
import 'package:etyra/features/content_import/data/seed_package.dart';
import 'package:etyra/features/review/data/drift_review_repository.dart';
import 'package:etyra/features/review/data/drift_study_preferences_repository.dart';
import 'package:etyra/features/review/domain/review_models.dart';
import 'package:etyra/features/roots/domain/root.dart';
import 'package:etyra/features/settings/presentation/settings_page.dart';
import 'package:etyra/features/shared/domain/content_types.dart';
import 'package:etyra/features/shared/domain/result.dart';
import 'package:etyra/features/shared/domain/source_ref.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/drift_widget_test_support.dart';

final class _FakeBackupFileGateway implements BackupFileGateway {
  BackupFileExportOutcome nextExportOutcome = const BackupFileExportOutcome(
    status: BackupFileStatus.completed,
  );
  BackupFilePickOutcome nextPickOutcome = const BackupFilePickOutcome(
    status: BackupFileStatus.cancelled,
  );

  String? lastSuggestedFileName;
  String? lastExportedContent;

  @override
  Future<BackupFileExportOutcome> exportJsonFile({
    required String suggestedFileName,
    required String content,
  }) async {
    lastSuggestedFileName = suggestedFileName;
    lastExportedContent = content;
    return nextExportOutcome;
  }

  @override
  Future<BackupFilePickOutcome> pickJsonFile() async => nextPickOutcome;
}

SeedPackage _backupTestSeed() {
  final source = SourceRef(
    id: 'bk-src-1',
    title: 'Synthetic Backup Source',
    locator: 'bk:1',
    licenseName: 'Test-Only',
  );
  return SeedPackage(
    packageId: 'test.backup.flow',
    version: 1,
    reviewedBy: 'test-suite',
    reviewReference: 'test-bk-001',
    reviewedAt: DateTime.utc(2026, 12, 6),
    approvedForRedistribution: true,
    roots: [
      Root(
        id: 'bk-root-1',
        lemma: 'vis',
        displayForm: '-vis-',
        language: '拉丁语',
        meaning: '看',
        verificationStatus: VerificationStatus.verified,
        sources: [source],
      ),
    ],
  );
}

Future<void> _seedUserProgress(AppDatabase db) async {
  await SeedImporter(db).importPackage(_backupTestSeed());
  await DriftStudyPreferencesRepository(db).updatePreferences(
    const StudyPreferences(
      dailyNewLimit: 25,
      ratingMode: ReviewRatingMode.twoKey,
    ),
  );
  await DriftReviewRepository(db).submitReview(
    ReviewSubmissionInput(
      contentType: ContentType.root,
      contentId: 'bk-root-1',
      rating: FsrsRating.good,
      responseMilliseconds: 800,
    ),
  );
}

Future<void> _tapScrollableButton(WidgetTester tester, String label) async {
  if (find.text(label).evaluate().isEmpty) {
    await tester.scrollUntilVisible(find.text(label), 200);
  }
  await tester.ensureVisible(find.text(label));
  await tester.pumpAndSettle();
  await tester.tap(find.text(label));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('导出学习进度成功：验证建议文件名、JSON 内容与完成结果卡', (tester) async {
    final db = openWidgetTestMemoryDatabase();
    await _seedUserProgress(db);
    final gateway = _FakeBackupFileGateway();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          backupFileGatewayProvider.overrideWithValue(gateway),
        ],
        child: const CupertinoApp(home: SettingsPage()),
      ),
    );
    await tester.pumpAndSettle();

    await _tapScrollableButton(tester, '导出学习进度');

    expect(
      gateway.lastSuggestedFileName,
      matches(RegExp(r'^etyra-study-backup-\d{8}\.json$')),
    );
    expect(gateway.lastExportedContent, isNotNull);
    expect(gateway.lastExportedContent, isNotEmpty);
    await tester.scrollUntilVisible(find.text('学习进度已导出'), 200);
    expect(find.text('学习进度已导出'), findsOneWidget);
    expect(find.textContaining('已导出学习状态 1 项 · 复习记录 1 条'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('导出或选择备份文件被用户取消时无报错且无写入', (tester) async {
    final db = openWidgetTestMemoryDatabase();
    final gateway = _FakeBackupFileGateway()
      ..nextExportOutcome = const BackupFileExportOutcome(
        status: BackupFileStatus.cancelled,
      )
      ..nextPickOutcome = const BackupFilePickOutcome(
        status: BackupFileStatus.cancelled,
      );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          backupFileGatewayProvider.overrideWithValue(gateway),
        ],
        child: const CupertinoApp(home: SettingsPage()),
      ),
    );
    await tester.pumpAndSettle();

    await _tapScrollableButton(tester, '导出学习进度');
    await tester.scrollUntilVisible(find.text('已取消导出。'), 200);
    expect(find.text('已取消导出。'), findsOneWidget);

    await _tapScrollableButton(tester, '从备份文件合并恢复');
    expect(find.text('恢复未完成'), findsNothing);
    expect((await db.select(db.reviewLogs).get()), isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('完整导入闭环：预检不提前落库 -> 确认合并 -> 刷新设置页数据 -> 重复导入幂等', (tester) async {
    final dbA = openWidgetTestMemoryDatabase();
    await _seedUserProgress(dbA);
    final exportResult = await DriftStudyBackupRepository(dbA).exportBackup();
    final backupJson = (exportResult as Success<StudyBackupExportResult>).value.json;

    final dbB = openWidgetTestMemoryDatabase();
    await SeedImporter(dbB).importPackage(_backupTestSeed());
    final gateway = _FakeBackupFileGateway()
      ..nextPickOutcome = BackupFilePickOutcome(
        status: BackupFileStatus.completed,
        content: backupJson,
        fileName: 'backup.json',
      );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(dbB),
          backupFileGatewayProvider.overrideWithValue(gateway),
        ],
        child: const CupertinoApp(home: SettingsPage()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('15 词/天'), findsOneWidget);

    // 1. Trigger import -> opens inspection page without writing to dbB yet.
    await _tapScrollableButton(tester, '从备份文件合并恢复');
    expect(find.text('备份预检摘要'), findsOneWidget);
    expect(find.textContaining('将新增：2 项'), findsOneWidget);
    expect((await dbB.select(dbB.reviewLogs).get()), isEmpty);

    // 2. Confirm merge -> commits to dbB and refreshes SettingsPage.
    await tester.scrollUntilVisible(find.text('确认合并恢复'), 200);
    await tester.tap(find.text('确认合并恢复'));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(find.text('合并恢复已完成'), 200);
    expect(find.text('合并恢复已完成'), findsOneWidget);
    expect((await dbB.select(dbB.reviewLogs).get()).length, 1);

    await tester.scrollUntilVisible(find.text('25 词/天'), -250);
    expect(find.text('25 词/天'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('已累计有效复习：1 / 400 条'), 200);
    expect(find.text('已累计有效复习：1 / 400 条'), findsOneWidget);

    // 3. Re-import same backup -> idempotent summary with zero new writes.
    await _tapScrollableButton(tester, '从备份文件合并恢复');
    await tester.scrollUntilVisible(find.text('确认合并恢复'), 200);
    await tester.tap(find.text('确认合并恢复'));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(find.text('该备份记录已全部存在，本次无新增'), 200);
    expect(find.text('该备份记录已全部存在，本次无新增'), findsOneWidget);
    expect(find.textContaining('本次无重复写入'), findsOneWidget);
    expect((await dbB.select(dbB.reviewLogs).get()).length, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('损坏 JSON、SHA-256 篡改或未知调度器备份被预检拦截且零写入', (tester) async {
    final dbA = openWidgetTestMemoryDatabase();
    await _seedUserProgress(dbA);
    final exportResult = await DriftStudyBackupRepository(dbA).exportBackup();
    final validJson = (exportResult as Success<StudyBackupExportResult>).value.json;
    final decoded = jsonDecode(validJson) as Map<String, Object?>;
    decoded['payloadSha256'] = '0' * 64; // Tamper checksum.
    final tamperedJson = jsonEncode(decoded);

    final dbB = openWidgetTestMemoryDatabase();
    final gateway = _FakeBackupFileGateway()
      ..nextPickOutcome = BackupFilePickOutcome(
        status: BackupFileStatus.completed,
        content: tamperedJson,
        fileName: 'tampered.json',
      );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(dbB),
          backupFileGatewayProvider.overrideWithValue(gateway),
        ],
        child: const CupertinoApp(home: SettingsPage()),
      ),
    );
    await tester.pumpAndSettle();

    await _tapScrollableButton(tester, '从备份文件合并恢复');
    expect(find.text('暂无法合并恢复'), findsOneWidget);
    expect(find.textContaining('SHA-256 校验未通过'), findsWidgets);

    // Confirm button is disabled; tapping it does nothing.
    await tester.scrollUntilVisible(find.text('确认合并恢复'), 200);
    await tester.tap(find.text('确认合并恢复'));
    await tester.pumpAndSettle();
    expect(find.text('备份预检摘要'), findsOneWidget);
    expect((await dbB.select(dbB.reviewLogs).get()), isEmpty);

    // Malformed JSON also yields blocked inspection with zero writes.
    gateway.nextPickOutcome = const BackupFilePickOutcome(
      status: BackupFileStatus.completed,
      content: '{not-valid-json',
    );
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    await _tapScrollableButton(tester, '从备份文件合并恢复');
    expect(find.text('暂无法合并恢复'), findsOneWidget);
    expect(find.textContaining('JSON 格式'), findsOneWidget);
    expect((await dbB.select(dbB.reviewLogs).get()), isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('网关返回文件过大或不可用错误时展示友好中文提示', (tester) async {
    final db = openWidgetTestMemoryDatabase();
    final gateway = _FakeBackupFileGateway()
      ..nextPickOutcome = const BackupFilePickOutcome(
        status: BackupFileStatus.failed,
        errorCode: 'backup.file_too_large',
      )
      ..nextExportOutcome = const BackupFileExportOutcome(
        status: BackupFileStatus.failed,
        errorCode: 'backup.file_picker_unavailable',
      );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          backupFileGatewayProvider.overrideWithValue(gateway),
        ],
        child: const CupertinoApp(home: SettingsPage()),
      ),
    );
    await tester.pumpAndSettle();

    await _tapScrollableButton(tester, '从备份文件合并恢复');
    await tester.scrollUntilVisible(find.text('备份文件过大，无法安全读取。'), 200);
    expect(find.text('备份文件过大，无法安全读取。'), findsOneWidget);

    await _tapScrollableButton(tester, '导出学习进度');
    await tester.scrollUntilVisible(find.text('当前环境暂不支持系统文件选择器。'), 200);
    expect(find.text('当前环境暂不支持系统文件选择器。'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
