import 'package:etyra/features/roots/presentation/widgets/fixture_widgets.dart';
import 'package:etyra/features/settings/presentation/study_backup_views.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('说明卡片展示诚实边界说明、触发回调且 busy 时防重复点击', (tester) async {
    var exportCalls = 0;
    var importCalls = 0;

    await tester.pumpWidget(
      CupertinoApp(
        home: FixtureScaffold(
          title: '设置',
          children: [
            StudyBackupIntroCard(
              onExport: () => exportCalls++,
              onPickImportFile: () => importCalls++,
            ),
          ],
        ),
      ),
    );

    expect(find.textContaining('不含词库正文'), findsOneWidget);
    expect(find.textContaining('SHA-256 完整性校验（不加密）'), findsOneWidget);
    expect(find.textContaining('只合并恢复'), findsOneWidget);

    await tester.tap(find.text('导出学习进度'));
    await tester.tap(find.text('从备份文件合并恢复'));
    await tester.pump();
    expect(exportCalls, 1);
    expect(importCalls, 1);

    await tester.pumpWidget(
      CupertinoApp(
        home: FixtureScaffold(
          title: '设置',
          children: [
            StudyBackupIntroCard(
              busy: true,
              onExport: () => exportCalls++,
              onPickImportFile: () => importCalls++,
            ),
          ],
        ),
      ),
    );
    await tester.tap(find.text('导出学习进度'));
    await tester.tap(find.text('从备份文件合并恢复'));
    await tester.pump();
    expect(exportCalls, 1);
    expect(importCalls, 1);
    expect(find.text('正在处理备份文件…'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('预检差异面板展示新增/更新/跳过与缺失词库提示，并支持确认与取消', (tester) async {
    var confirmed = 0;
    var cancelled = 0;

    final inspection = StudyBackupInspectionView(
      isValid: true,
      payloadSha256: 'abcdef1234567890abcdef',
      exportedAtUtc: DateTime.utc(2026, 12, 6, 5, 0),
      preview: const StudyBackupPreviewSummary(
        newLearningStates: 4,
        updatedLearningStates: 2,
        newReviewLogs: 12,
        newStudySessions: 1,
        updatedPreferences: 1,
        skippedIdentical: 5,
        missingContentCount: 3,
      ),
    );

    await tester.pumpWidget(
      CupertinoApp(
        home: FixtureScaffold(
          title: '备份预检',
          children: [
            StudyBackupInspectionPanel(
              inspection: inspection,
              onConfirmImport: () => confirmed++,
              onCancel: () => cancelled++,
            ),
          ],
        ),
      ),
    );

    expect(find.textContaining('将新增：17 项'), findsOneWidget);
    expect(find.textContaining('将合并更新：3 项'), findsOneWidget);
    expect(find.text('完全一致将跳过：5 项'), findsOneWidget);
    expect(find.textContaining('尚未安装其中 3 项词库内容'), findsOneWidget);

    await tester.tap(find.text('确认合并恢复'));
    await tester.tap(find.text('取消'));
    await tester.pump();
    expect(confirmed, 1);
    expect(cancelled, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('冲突、未知 FSRS 版本与校验失败时禁用确认合并恢复并展示原因', (tester) async {
    var confirmed = 0;
    const blockedInspection = StudyBackupInspectionView(
      isValid: false,
      preview: StudyBackupPreviewSummary(
        conflictCount: 2,
        unknownSchedulerCount: 1,
      ),
      issues: [
        StudyBackupIssueView(
          path: r'$.payloadSha256',
          code: 'backup.checksum_mismatch',
        ),
      ],
    );

    await tester.pumpWidget(
      CupertinoApp(
        home: FixtureScaffold(
          title: '备份预检',
          children: [
            StudyBackupInspectionPanel(
              inspection: blockedInspection,
              onConfirmImport: () => confirmed++,
              onCancel: () {},
            ),
          ],
        ),
      ),
    );

    expect(find.text('暂无法合并恢复'), findsOneWidget);
    expect(find.textContaining('2 项记录冲突'), findsOneWidget);
    expect(find.textContaining('1 项当前版本不支持的 FSRS 调度版本或状态'), findsOneWidget);
    expect(find.textContaining('SHA-256 校验未通过'), findsOneWidget);

    await tester.scrollUntilVisible(find.text('确认合并恢复'), 200);
    await tester.tap(find.text('确认合并恢复'));
    await tester.pump();
    expect(confirmed, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('结果卡片区分首次合入、重复幂等与失败重试', (tester) async {
    var retried = 0;
    var doneCalls = 0;

    // 1. Idempotent repeat import
    await tester.pumpWidget(
      CupertinoApp(
        home: FixtureScaffold(
          title: '恢复结果',
          children: [
            StudyBackupResultCard(
              result: const StudyBackupResultView.importSuccess(
                payloadSha256: '1234567890abcdef',
                applied: StudyBackupPreviewSummary(skippedIdentical: 9),
                alreadyApplied: true,
              ),
              onDone: () => doneCalls++,
            ),
          ],
        ),
      ),
    );
    expect(find.text('该备份记录已全部存在，本次无新增'), findsOneWidget);
    expect(find.textContaining('跳过 9 项'), findsOneWidget);
    await tester.tap(find.text('完成'));
    await tester.pump();
    expect(doneCalls, 1);

    // 2. Failure with retry
    await tester.pumpWidget(
      CupertinoApp(
        home: FixtureScaffold(
          title: '恢复结果',
          children: [
            StudyBackupResultCard(
              result: const StudyBackupResultView.failure(
                isExport: false,
                errorMessage: '备份文件校验失败，本机学习记录未被修改。',
              ),
              onRetry: () => retried++,
              onDone: () => doneCalls++,
            ),
          ],
        ),
      ),
    );
    expect(find.text('恢复未完成'), findsOneWidget);
    expect(find.text('备份文件校验失败，本机学习记录未被修改。'), findsOneWidget);
    await tester.tap(find.text('重试'));
    await tester.pump();
    expect(retried, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('深色模式、2x 动态字体与 VoiceOver 语义下备份视图可滚动', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      tester.platformDispatcher.clearTextScaleFactorTestValue();
      tester.platformDispatcher.clearPlatformBrightnessTestValue();
    });

    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      CupertinoApp(
        home: FixtureScaffold(
          title: '备份预检',
          children: [
            StudyBackupInspectionPanel(
              inspection: StudyBackupInspectionView(
                isValid: true,
                payloadSha256: 'abcdef1234567890',
                exportedAtUtc: DateTime.utc(2026, 12, 6, 5, 0),
                preview: const StudyBackupPreviewSummary(
                  newLearningStates: 3,
                  missingContentCount: 1,
                ),
              ),
              onConfirmImport: () {},
              onCancel: () {},
            ),
          ],
        ),
      ),
    );

    expect(
      tester.getSemantics(find.text('备份预检摘要')).label,
      contains('备份预检摘要'),
    );
    await tester.scrollUntilVisible(find.text('取消'), 250);
    expect(find.text('取消'), findsOneWidget);
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });
}
