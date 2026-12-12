import 'package:etyra/features/roots/presentation/widgets/fixture_widgets.dart';
import 'package:etyra/features/settings/presentation/content_package_views.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _wrapScaffold(Widget child) => CupertinoApp(
  home: FixtureScaffold(title: '词库包管理', children: [child]),
);

void main() {
  testWidgets('管理卡片展示诚实边界、已导入清单、空态与 busy 防重', (tester) async {
    var importTaps = 0;

    // Empty state
    await tester.pumpWidget(
      _wrapScaffold(
        ContentPackageManagementCard(
          onImportFile: () => importTaps++,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text('词库包仅包含经审核的词根、单词、构词与来源信息，导入不会清空或修改任何本地学习进度与 FSRS 记录。'),
      findsOneWidget,
    );
    expect(find.text('当前尚未通过词库包导入任何额外内容包。'), findsOneWidget);
    await tester.tap(find.text('从文件导入词库包'));
    await tester.pumpAndSettle();
    expect(importTaps, 1);

    // Installed list + busy guard
    await tester.pumpWidget(
      _wrapScaffold(
        ContentPackageManagementCard(
          busy: true,
          packages: [
            InstalledContentPackageView(
              packageId: 'etyra-v03-batch3',
              version: 1,
              reviewedBy: 'Etyra Editorial',
              reviewReference: 'review-2026-12',
              reviewedAt: DateTime.utc(2026, 12, 12, 8),
              importedAt: DateTime.utc(2026, 12, 12, 9),
              itemCount: 424,
            ),
          ],
          onImportFile: () => importTaps++,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('etyra-v03-batch3 · v1'), findsOneWidget);
    expect(find.text('条目 424 项 · 审校：Etyra Editorial'), findsOneWidget);
    expect(find.text('正在读取并预检词库包…'), findsOneWidget);
    final importButton = tester.widget<CupertinoButton>(
      find.widgetWithText(CupertinoButton, '从文件导入词库包'),
    );
    expect(importButton.onPressed, isNull);
    await tester.tap(find.text('从文件导入词库包'));
    await tester.pumpAndSettle();
    expect(importTaps, 1);
  });

  testWidgets('预检面板展示增量升级详情、SHA-256诚实说明与来源并触发确认回调', (tester) async {
    var confirmed = 0;
    var cancelled = 0;

    await tester.pumpWidget(
      _wrapScaffold(
        ContentPackageInspectionPanel(
          inspection: ContentPackageInspectionView(
            status: ContentPackageViewStatus.upgrade,
            fileName: 'etyra_v0_3_batch3.etyra',
            packageId: 'etyra-v03-batch3',
            version: 2,
            installedVersion: 1,
            reviewedBy: 'Etyra Editorial',
            reviewReference: 'ET-10C-2026',
            reviewedAt: DateTime.utc(2026, 12, 12, 10, 30),
            payloadSha256:
                'abcdef0123456789abcdef0123456789abcdef0123456789abcdef0123456789',
            diff: const ContentPackageDiffView(
              newRoots: 12,
              unchangedRoots: 50,
              newAffixes: 3,
              unchangedAffixes: 10,
              newWords: 80,
              unchangedWords: 446,
              newComponents: 90,
              unchangedComponents: 300,
              newExamples: 40,
              unchangedExamples: 120,
            ),
            sources: const [
              ContentPackageSourceView(
                sourceName: 'English Wiktionary',
                licenseName: 'CC BY-SA 4.0',
                attributionText: 'Derived from English Wiktionary via Kaikki.org.',
              ),
            ],
          ),
          onConfirmImport: () => confirmed++,
          onCancel: () => cancelled++,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('文件：etyra_v0_3_batch3.etyra'), findsOneWidget);
    expect(find.text('包标识：etyra-v03-batch3'), findsOneWidget);
    expect(find.text('版本：v1 → v2'), findsOneWidget);
    expect(find.text('审校人：Etyra Editorial'), findsOneWidget);
    expect(find.text('审校参考：ET-10C-2026'), findsOneWidget);
    expect(find.text('SHA-256：abcdef012345…'), findsOneWidget);
    expect(
      find.text('SHA-256 仅用于校验文件完整性，不代表发布者身份认证。'),
      findsOneWidget,
    );
    expect(find.text('将新增 225 项 · 已存在跳过 926 项'), findsOneWidget);
    expect(find.text('词根：新增 12 · 跳过 50'), findsOneWidget);
    expect(find.text('English Wiktionary（CC BY-SA 4.0）'), findsOneWidget);

    await tester.scrollUntilVisible(find.text('确认导入词库包'), 250);
    await tester.ensureVisible(find.text('确认导入词库包'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('确认导入词库包'));
    await tester.pumpAndSettle();
    expect(confirmed, 1);

    await tester.scrollUntilVisible(find.text('取消'), 250);
    await tester.ensureVisible(find.text('取消'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(cancelled, 1);
  });

  testWidgets('幂等已导入包提示不重复写入并禁用确认按钮', (tester) async {
    var confirmed = 0;

    await tester.pumpWidget(
      _wrapScaffold(
        ContentPackageInspectionPanel(
          inspection: ContentPackageInspectionView(
            status: ContentPackageViewStatus.alreadyImported,
            packageId: 'etyra-v03-batch3',
            version: 1,
            diff: const ContentPackageDiffView(unchangedRoots: 50, unchangedWords: 446),
          ),
          onConfirmImport: () => confirmed++,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('该词库包版本已导入，本次不会重复写入。'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('确认导入词库包'), 250);
    final confirmButton = tester.widget<CupertinoButton>(
      find.widgetWithText(CupertinoButton, '确认导入词库包'),
    );
    expect(confirmButton.onPressed, isNull);
    expect(confirmed, 0);
  });

  testWidgets('冲突、降级与非法包均禁用确认按钮并展示中文错误原因', (tester) async {
    final cases = <({
      ContentPackageViewStatus status,
      int conflictCount,
      List<ContentPackageIssueView> issues,
      String expectedText,
    })>[
      (
        status: ContentPackageViewStatus.versionPayloadConflict,
        conflictCount: 0,
        issues: const [
          ContentPackageIssueView(
            path: r'$.version',
            code: 'seed.version_payload_changed',
          ),
        ],
        expectedText: '当前文件内容与已安装版本不一致',
      ),
      (
        status: ContentPackageViewStatus.downgradeRejected,
        conflictCount: 0,
        issues: const [
          ContentPackageIssueView(
            path: r'$.version',
            code: 'seed.downgrade_rejected',
          ),
        ],
        expectedText: '不支持降级导入',
      ),
      (
        status: ContentPackageViewStatus.contentConflict,
        conflictCount: 2,
        issues: const [
          ContentPackageIssueView(
            path: 'word:word.act',
            code: 'seed.existing_content_changed',
          ),
        ],
        expectedText: '发现 2 项同 ID 内容冲突',
      ),
      (
        status: ContentPackageViewStatus.invalid,
        conflictCount: 0,
        issues: const [
          ContentPackageIssueView(
            path: 'words[0].reviewStatus',
            code: 'seed.record_not_approved',
          ),
        ],
        expectedText: '词库包未通过格式、审核或来源许可校验',
      ),
    ];

    for (final testCase in cases) {
      await tester.pumpWidget(
        _wrapScaffold(
          ContentPackageInspectionPanel(
            inspection: ContentPackageInspectionView(
              status: testCase.status,
              packageId: 'etyra-test',
              version: 1,
              diff: ContentPackageDiffView(conflictCount: testCase.conflictCount),
              issues: testCase.issues,
            ),
            onConfirmImport: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining(testCase.expectedText), findsWidgets);
      expect(find.textContaining('seed.'), findsNothing);
      await tester.scrollUntilVisible(find.text('确认导入词库包'), 250);
      final confirmButton = tester.widget<CupertinoButton>(
        find.widgetWithText(CupertinoButton, '确认导入词库包'),
      );
      expect(confirmButton.onPressed, isNull);
    }
  });

  testWidgets('导入结果卡片区分首次导入、幂等跳过与失败重试', (tester) async {
    var doneTaps = 0;
    var retryTaps = 0;

    // Success
    await tester.pumpWidget(
      _wrapScaffold(
        ContentPackageImportResultCard(
          result: const ContentPackageImportResultView.success(
            packageId: 'etyra-v03-batch3',
            version: 2,
            payloadSha256: '0123456789abcdef',
            appliedDiff: ContentPackageDiffView(
              newRoots: 5,
              newAffixes: 1,
              newWords: 20,
              unchangedWords: 100,
            ),
            alreadyImported: false,
          ),
          onDone: () => doneTaps++,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('词库包导入已完成'), findsOneWidget);
    expect(find.text('etyra-v03-batch3 v2'), findsOneWidget);
    expect(find.text('新增 26 项（词根 5 · 词缀 1 · 单词 20）· 跳过一致 100 项。'), findsOneWidget);
    await tester.tap(find.text('完成'));
    expect(doneTaps, 1);

    // Idempotent
    await tester.pumpWidget(
      _wrapScaffold(
        const ContentPackageImportResultCard(
          result: ContentPackageImportResultView.success(
            packageId: 'etyra-v03-batch3',
            version: 2,
            payloadSha256: '0123456789abcdef',
            appliedDiff: ContentPackageDiffView(unchangedWords: 120),
            alreadyImported: true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('该词库包此前已导入，本次无新增'), findsOneWidget);
    expect(find.text('已核对跳过 120 项，本机词库与学习进度未受影响。'), findsOneWidget);

    // Failure
    await tester.pumpWidget(
      _wrapScaffold(
        ContentPackageImportResultCard(
          result: ContentPackageImportResultView.failure(
            errorMessage: contentPackageErrorMessage('content_import.invalid_utf8'),
          ),
          onRetry: () => retryTaps++,
          onDone: () => doneTaps++,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('词库包导入未完成'), findsOneWidget);
    expect(
      find.text('所选文件不是有效的 UTF-8 文本（请勿选择压缩包或表格文件）。'),
      findsOneWidget,
    );
    await tester.tap(find.text('重试'));
    await tester.tap(find.text('返回'));
    expect(retryTaps, 1);
    expect(doneTaps, 2);
  });

  testWidgets('深色模式与 2x 动态字体下预检面板可滚动不溢出且具备 VoiceOver 语义', (tester) async {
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

    await tester.pumpWidget(
      _wrapScaffold(
        Column(
          spacing: FixtureTokens.gap,
          children: [
            ContentPackageManagementCard(
              packages: [
                InstalledContentPackageView(
                  packageId: 'etyra-v03-batch3',
                  version: 1,
                  reviewedBy: 'Etyra Editorial',
                  reviewReference: 'ET-10C',
                  reviewedAt: DateTime.utc(2026, 12, 12),
                  importedAt: DateTime.utc(2026, 12, 12),
                  itemCount: 424,
                ),
              ],
              onImportFile: () {},
            ),
            ContentPackageInspectionPanel(
              inspection: ContentPackageInspectionView(
                status: ContentPackageViewStatus.newPackage,
                fileName: 'batch3.json',
                packageId: 'etyra-v03-batch3',
                version: 1,
                payloadSha256: '1234567890abcdef',
                diff: const ContentPackageDiffView(newRoots: 59, newWords: 365),
              ),
              onConfirmImport: () {},
              onCancel: () {},
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.bySemanticsLabel(
        '词库包 etyra-v03-batch3 版本 1，共 424 项，审校人 Etyra Editorial',
      ),
      findsOneWidget,
    );
    await tester.scrollUntilVisible(find.text('确认导入词库包'), 250);
    expect(find.text('确认导入词库包'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('错误码映射不泄露内部键名', () {
    expect(
      contentPackageErrorMessage('content_import.file_too_large'),
      contains('25 MB'),
    );
    expect(
      contentPackageErrorMessage('seed.existing_content_changed'),
      contains('内容冲突'),
    );
    expect(contentPackageErrorMessage('unknown.internal_key'), isNot(contains('unknown')));
  });
}
