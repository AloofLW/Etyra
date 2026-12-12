import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/composition/content_package_file_gateway.dart';
import '../../../app/composition/providers.dart';
import '../../content_import/domain/content_package_models.dart';
import '../../roots/presentation/widgets/fixture_widgets.dart';
import '../../shared/domain/result.dart';

/// Maps domain `InstalledContentPackage` to presentation view model.
InstalledContentPackageView installedContentPackageViewFromDomain(
  InstalledContentPackage package,
) => InstalledContentPackageView(
  packageId: package.packageId,
  version: package.version,
  reviewedBy: package.reviewedBy,
  reviewReference: package.reviewReference,
  reviewedAt: package.reviewedAt,
  importedAt: package.importedAt,
  itemCount: package.itemCount,
);

/// Maps domain `ContentPackageDiffSummary` to presentation view model.
ContentPackageDiffView contentPackageDiffViewFromDomain(
  ContentPackageDiffSummary diff,
) => ContentPackageDiffView(
  newRoots: diff.newRoots,
  unchangedRoots: diff.unchangedRoots,
  newAffixes: diff.newAffixes,
  unchangedAffixes: diff.unchangedAffixes,
  newWords: diff.newWords,
  unchangedWords: diff.unchangedWords,
  newComponents: diff.newComponents,
  unchangedComponents: diff.unchangedComponents,
  newExamples: diff.newExamples,
  unchangedExamples: diff.unchangedExamples,
  conflictCount: diff.conflictCount,
);

ContentPackageViewStatus _viewStatusFromDomain(ContentPackageStatus status) =>
    switch (status) {
      ContentPackageStatus.newPackage => ContentPackageViewStatus.newPackage,
      ContentPackageStatus.upgrade => ContentPackageViewStatus.upgrade,
      ContentPackageStatus.alreadyImported =>
        ContentPackageViewStatus.alreadyImported,
      ContentPackageStatus.versionPayloadConflict =>
        ContentPackageViewStatus.versionPayloadConflict,
      ContentPackageStatus.downgradeRejected =>
        ContentPackageViewStatus.downgradeRejected,
      ContentPackageStatus.contentConflict =>
        ContentPackageViewStatus.contentConflict,
      ContentPackageStatus.invalid => ContentPackageViewStatus.invalid,
    };

/// Maps domain `ContentPackageInspection` to presentation view model.
ContentPackageInspectionView contentPackageInspectionViewFromDomain(
  ContentPackageInspection inspection, {
  String? fileName,
}) => ContentPackageInspectionView(
  status: _viewStatusFromDomain(inspection.status),
  diff: contentPackageDiffViewFromDomain(inspection.diff),
  sources: [
    for (final source in inspection.sources)
      ContentPackageSourceView(
        sourceName: source.sourceName,
        licenseName: source.licenseName,
        attributionText: source.attributionText,
      ),
  ],
  issues: [
    for (final issue in inspection.issues)
      ContentPackageIssueView(path: issue.path, code: issue.code),
  ],
  packageId: inspection.packageId,
  version: inspection.version,
  installedVersion: inspection.installedVersion,
  reviewedBy: inspection.reviewedBy,
  reviewReference: inspection.reviewReference,
  reviewedAt: inspection.reviewedAt,
  payloadSha256: inspection.payloadSha256,
  fileName: fileName,
);

/// Maps content-import gateway and seed validation error codes to concise
/// user-facing Chinese messages without exposing internal stack traces.
String contentPackageErrorMessage(String? code) => switch (code) {
  'content_import.file_picker_busy' => '文件选择器已打开，请先完成当前选择。',
  'content_import.file_picker_unavailable' => '当前运行环境暂不支持系统文件选择器。',
  'content_import.no_presenter' => '暂时无法打开系统文件选择器，请重试。',
  'content_import.file_too_large' => '词库包文件超过 25 MB 限制，无法安全读取。',
  'content_import.invalid_utf8' => '所选文件不是有效的 UTF-8 文本（请勿选择压缩包或表格文件）。',
  'content_import.file_read_failed' => '无法读取所选词库包文件，请确认文件权限与完整性。',
  'seed.malformed_json' || 'seed.invalid_type' => '词库包不是有效的 JSON 格式。',
  'seed.unsupported_format' => '不支持该文件格式，仅支持 Etyra 词库包。',
  'seed.unsupported_format_version' => '不支持该词库包格式版本，请升级应用后再试。',
  'seed.invalid_package' || 'seed.invalid_manifest' => '词库包清单信息不完整或格式无效。',
  'seed.empty_package' => '词库包不包含任何有效词根或单词内容。',
  'seed.review_required' ||
  'seed.record_not_approved' ||
  'seed.record_not_verified' => '词库包包含未通过审核或未核验的条目，已拒绝导入。',
  'seed.source_or_license_missing' ||
  'seed.unknown_source' ||
  'seed.source_not_redistributable' ||
  'seed.attribution_required' ||
  'seed.duplicate_source_id' => '词库包来源或开放许可署名信息不完整，已拒绝导入。',
  'seed.required_text_missing' ||
  'seed.invalid_timestamp' ||
  'seed.invalid_enum' ||
  'seed.invalid_confidence' ||
  'seed.unknown_field' => '词库包字段格式校验未通过，请确认包文件完整。',
  'seed.invalid_or_duplicate_id' ||
  'seed.duplicate_id' ||
  'seed.dangling_component' ||
  'seed.duplicate_component' ||
  'seed.dangling_example' => '词库包内部编号或构词引用关系不完整，已拒绝导入。',
  'seed.version_payload_changed' => '该词库包版本已安装，但当前文件内容与已安装版本不一致，已阻止导入。',
  'seed.downgrade_rejected' => '当前已安装更新版本的该词库包，不支持降级导入。',
  'seed.existing_content_changed' => '包内条目与本机既有同 ID 词库内容冲突，为避免静默覆盖已阻止导入。',
  'seed.import_failed' ||
  'storage.read_failed' => '词库包写入或读取失败，本机词库与学习进度未被修改。',
  _ => '词库包暂时无法导入，本机词库与学习进度未被修改。',
};

/// Presentation-only inspection status mirroring `ContentPackageStatus`.
enum ContentPackageViewStatus {
  newPackage,
  upgrade,
  alreadyImported,
  versionPayloadConflict,
  downgradeRejected,
  contentConflict,
  invalid,
}

/// Read-only installed content package item for Settings display.
final class InstalledContentPackageView {
  InstalledContentPackageView({
    required this.packageId,
    required this.version,
    required this.reviewedBy,
    required this.reviewReference,
    required DateTime reviewedAt,
    required DateTime importedAt,
    required this.itemCount,
  }) : reviewedAt = reviewedAt.toUtc(),
       importedAt = importedAt.toUtc();

  final String packageId;
  final int version;
  final String reviewedBy;
  final String reviewReference;
  final DateTime reviewedAt;
  final DateTime importedAt;
  final int itemCount;
}

/// Read-only source & license summary inside an inspected content package.
final class ContentPackageSourceView {
  const ContentPackageSourceView({
    required this.sourceName,
    required this.licenseName,
    this.attributionText,
  });

  final String sourceName;
  final String licenseName;
  final String? attributionText;
}

/// Read-only validation issue item inside an inspected content package.
final class ContentPackageIssueView {
  const ContentPackageIssueView({required this.path, required this.code});

  final String path;
  final String code;
}

/// Read-only diff summary for content package pre-import inspection & receipt.
final class ContentPackageDiffView {
  const ContentPackageDiffView({
    this.newRoots = 0,
    this.unchangedRoots = 0,
    this.newAffixes = 0,
    this.unchangedAffixes = 0,
    this.newWords = 0,
    this.unchangedWords = 0,
    this.newComponents = 0,
    this.unchangedComponents = 0,
    this.newExamples = 0,
    this.unchangedExamples = 0,
    this.conflictCount = 0,
  });

  final int newRoots;
  final int unchangedRoots;
  final int newAffixes;
  final int unchangedAffixes;
  final int newWords;
  final int unchangedWords;
  final int newComponents;
  final int unchangedComponents;
  final int newExamples;
  final int unchangedExamples;
  final int conflictCount;

  int get totalNewItems =>
      newRoots + newAffixes + newWords + newComponents + newExamples;

  int get totalUnchangedItems =>
      unchangedRoots +
      unchangedAffixes +
      unchangedWords +
      unchangedComponents +
      unchangedExamples;

  int get totalPackageItems =>
      totalNewItems + totalUnchangedItems + conflictCount;
}

/// Read-only snapshot for pre-import content package inspection.
final class ContentPackageInspectionView {
  ContentPackageInspectionView({
    required this.status,
    required this.diff,
    Iterable<ContentPackageSourceView> sources = const [],
    Iterable<ContentPackageIssueView> issues = const [],
    this.packageId,
    this.version,
    this.installedVersion,
    this.reviewedBy,
    this.reviewReference,
    DateTime? reviewedAt,
    this.payloadSha256,
    this.fileName,
  }) : reviewedAt = reviewedAt?.toUtc(),
       sources = List.unmodifiable(sources),
       issues = List.unmodifiable(issues);

  final ContentPackageViewStatus status;
  final ContentPackageDiffView diff;
  final List<ContentPackageSourceView> sources;
  final List<ContentPackageIssueView> issues;
  final String? packageId;
  final int? version;
  final int? installedVersion;
  final String? reviewedBy;
  final String? reviewReference;
  final DateTime? reviewedAt;
  final String? payloadSha256;
  final String? fileName;

  bool get isRejected =>
      status == ContentPackageViewStatus.versionPayloadConflict ||
      status == ContentPackageViewStatus.downgradeRejected ||
      status == ContentPackageViewStatus.contentConflict ||
      status == ContentPackageViewStatus.invalid ||
      issues.isNotEmpty ||
      diff.conflictCount > 0;

  bool get canConfirmImport =>
      !isRejected &&
      (status == ContentPackageViewStatus.newPackage ||
          status == ContentPackageViewStatus.upgrade);
}

/// Read-only result snapshot for content package import completion or failure.
final class ContentPackageImportResultView {
  const ContentPackageImportResultView.success({
    required this.packageId,
    required this.version,
    required this.payloadSha256,
    required this.appliedDiff,
    required this.alreadyImported,
  }) : isSuccess = true,
       errorMessage = null;

  const ContentPackageImportResultView.failure({required this.errorMessage})
    : isSuccess = false,
      packageId = null,
      version = null,
      payloadSha256 = null,
      appliedDiff = null,
      alreadyImported = false;

  final bool isSuccess;
  final String? packageId;
  final int? version;
  final String? payloadSha256;
  final ContentPackageDiffView? appliedDiff;
  final bool alreadyImported;
  final String? errorMessage;
}

/// Honest content package management card for SettingsPage.
class ContentPackageManagementCard extends StatelessWidget {
  const ContentPackageManagementCard({
    super.key,
    this.packages = const [],
    this.busy = false,
    this.isLoading = false,
    this.errorMessage,
    this.onImportFile,
    this.onRetry,
  });

  final List<InstalledContentPackageView> packages;
  final bool busy;
  final bool isLoading;
  final String? errorMessage;
  final VoidCallback? onImportFile;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final secondary = FixtureTokens.secondary(context);
    return FixturePanel(
      children: [
        const FixtureHeading('手动词库包管理'),
        Text(
          '词库包仅包含经审核的词根、单词、构词与来源信息，导入不会清空或修改任何本地学习进度与 FSRS 记录。',
          style: TextStyle(color: secondary),
        ),
        if (isLoading)
          Semantics(
            liveRegion: true,
            child: Text('正在读取已导入词库包…', style: TextStyle(color: secondary)),
          )
        else if (errorMessage != null) ...[
          Semantics(
            liveRegion: true,
            child: Text(
              errorMessage!,
              style: TextStyle(
                color: CupertinoColors.systemRed.resolveFrom(context),
              ),
            ),
          ),
          if (onRetry != null)
            FixtureAction(label: '重新加载清单', onPressed: busy ? null : onRetry),
        ] else if (packages.isEmpty)
          Text(
            '当前尚未通过词库包导入任何额外内容包。',
            style: TextStyle(color: secondary),
          )
        else
          for (final pkg in packages) _InstalledPackageRow(package: pkg),
        if (busy)
          Semantics(
            liveRegion: true,
            child: Text('正在读取并预检词库包…', style: TextStyle(color: secondary)),
          ),
        FixtureAction(
          label: '从文件导入词库包',
          primary: true,
          onPressed: busy ? null : onImportFile,
        ),
      ],
    );
  }
}

class _InstalledPackageRow extends StatelessWidget {
  const _InstalledPackageRow({required this.package});

  final InstalledContentPackageView package;

  @override
  Widget build(BuildContext context) {
    final secondary = FixtureTokens.secondary(context);
    return Semantics(
      container: true,
      label:
          '词库包 ${package.packageId} 版本 ${package.version}，共 ${package.itemCount} 项，审校人 ${package.reviewedBy}',
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 2,
          children: [
            Text(
              '${package.packageId} · v${package.version}',
              style: const TextStyle(fontWeight: FixtureTypography.headingWeight),
            ),
            Text(
              '条目 ${package.itemCount} 项 · 审校：${package.reviewedBy}',
              style: TextStyle(color: secondary),
            ),
            Text(
              '导入时间：${_formatLocalTimestamp(package.importedAt)}',
              style: TextStyle(color: secondary),
            ),
          ],
        ),
      ),
    );
  }
}

/// Pre-import read-only inspection & fail-closed confirmation panel.
class ContentPackageInspectionPanel extends StatelessWidget {
  const ContentPackageInspectionPanel({
    super.key,
    required this.inspection,
    this.busy = false,
    this.onConfirmImport,
    this.onCancel,
  });

  final ContentPackageInspectionView inspection;
  final bool busy;
  final VoidCallback? onConfirmImport;
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) {
    final secondary = FixtureTokens.secondary(context);
    final diff = inspection.diff;
    final canConfirm = !busy && inspection.canConfirmImport;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: FixtureTokens.gap,
      children: [
        FixturePanel(
          children: [
            const FixtureHeading('词库包预检摘要'),
            if (inspection.fileName != null && inspection.fileName!.isNotEmpty)
              Text('文件：${inspection.fileName}', style: TextStyle(color: secondary)),
            if (inspection.packageId != null && inspection.packageId!.isNotEmpty)
              Text(
                '包标识：${inspection.packageId}',
                style: const TextStyle(fontWeight: FixtureTypography.bodyWeight),
              ),
            if (inspection.version != null)
              Text(
                _versionLabel(inspection),
                style: const TextStyle(fontWeight: FixtureTypography.bodyWeight),
              ),
            if (inspection.reviewedBy != null && inspection.reviewedBy!.isNotEmpty)
              Text(
                '审校人：${inspection.reviewedBy}',
                style: TextStyle(color: secondary),
              ),
            if (inspection.reviewReference != null &&
                inspection.reviewReference!.isNotEmpty)
              Text(
                '审校参考：${inspection.reviewReference}',
                style: TextStyle(color: secondary),
              ),
            if (inspection.reviewedAt != null)
              Text(
                '审校时间：${_formatLocalTimestamp(inspection.reviewedAt!)}',
                style: TextStyle(color: secondary),
              ),
            if (inspection.payloadSha256 != null &&
                inspection.payloadSha256!.isNotEmpty) ...[
              Text(
                'SHA-256：${_shortChecksum(inspection.payloadSha256!)}',
                style: TextStyle(color: secondary),
              ),
              Text(
                'SHA-256 仅用于校验文件完整性，不代表发布者身份认证。',
                style: TextStyle(color: secondary),
              ),
            ],
          ],
        ),
        FixturePanel(
          children: [
            const FixtureHeading('变更明细（预检）'),
            Text(
              '将新增 ${diff.totalNewItems} 项 · 已存在跳过 ${diff.totalUnchangedItems} 项',
              style: const TextStyle(fontWeight: FixtureTypography.bodyWeight),
            ),
            _DiffLine('词根', diff.newRoots, diff.unchangedRoots, secondary),
            _DiffLine('词缀', diff.newAffixes, diff.unchangedAffixes, secondary),
            _DiffLine('单词', diff.newWords, diff.unchangedWords, secondary),
            _DiffLine(
              '构词关系',
              diff.newComponents,
              diff.unchangedComponents,
              secondary,
            ),
            _DiffLine('例句', diff.newExamples, diff.unchangedExamples, secondary),
          ],
        ),
        if (inspection.sources.isNotEmpty)
          FixturePanel(
            children: [
              const FixtureHeading('来源与开放许可'),
              for (final source in inspection.sources)
                _SourceSummaryRow(source: source),
            ],
          ),
        if (inspection.status == ContentPackageViewStatus.alreadyImported &&
            !inspection.isRejected)
          Semantics(
            liveRegion: true,
            child: FixturePanel(
              children: [
                const FixtureHeading('无需重复导入'),
                Text(
                  '该词库包版本已导入，本次不会重复写入。',
                  style: TextStyle(
                    color: FixtureTokens.accent(context),
                    fontWeight: FixtureTypography.bodyWeight,
                  ),
                ),
              ],
            ),
          ),
        if (inspection.isRejected)
          _InspectionRejectionPanel(inspection: inspection),
        if (busy)
          Semantics(
            liveRegion: true,
            child: Text('正在导入词库包…', style: TextStyle(color: secondary)),
          ),
        FixtureAction(
          label: '确认导入词库包',
          primary: true,
          onPressed: canConfirm ? onConfirmImport : null,
        ),
        FixtureAction(label: '取消', onPressed: busy ? null : onCancel),
      ],
    );
  }
}

class _DiffLine extends StatelessWidget {
  const _DiffLine(this.label, this.added, this.unchanged, this.secondary);

  final String label;
  final int added;
  final int unchanged;
  final Color secondary;

  @override
  Widget build(BuildContext context) {
    return Text(
      '$label：新增 $added · 跳过 $unchanged',
      style: TextStyle(color: secondary),
    );
  }
}

class _SourceSummaryRow extends StatelessWidget {
  const _SourceSummaryRow({required this.source});

  final ContentPackageSourceView source;

  @override
  Widget build(BuildContext context) {
    final secondary = FixtureTokens.secondary(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 2,
      children: [
        Text(
          '${source.sourceName}（${source.licenseName}）',
          style: const TextStyle(fontWeight: FixtureTypography.bodyWeight),
        ),
        if (source.attributionText != null && source.attributionText!.isNotEmpty)
          Text(source.attributionText!, style: TextStyle(color: secondary)),
      ],
    );
  }
}

class _InspectionRejectionPanel extends StatelessWidget {
  const _InspectionRejectionPanel({required this.inspection});

  final ContentPackageInspectionView inspection;

  @override
  Widget build(BuildContext context) {
    final errorColor = CupertinoColors.systemRed.resolveFrom(context);
    final secondary = FixtureTokens.secondary(context);
    final headlineReason = switch (inspection.status) {
      ContentPackageViewStatus.versionPayloadConflict =>
        contentPackageErrorMessage('seed.version_payload_changed'),
      ContentPackageViewStatus.downgradeRejected =>
        contentPackageErrorMessage('seed.downgrade_rejected'),
      ContentPackageViewStatus.contentConflict =>
        '发现 ${inspection.diff.conflictCount} 项同 ID 内容冲突，为防止静默覆盖已阻止导入。',
      ContentPackageViewStatus.invalid => '词库包未通过格式、审核或来源许可校验，已阻止导入。',
      _ when inspection.diff.conflictCount > 0 =>
        '发现 ${inspection.diff.conflictCount} 项内容冲突，已阻止导入。',
      _ => '词库包校验未通过，已阻止导入。',
    };

    return Semantics(
      liveRegion: true,
      child: FixturePanel(
        children: [
          const FixtureHeading('暂无法导入此词库包'),
          Text(headlineReason, style: TextStyle(color: errorColor)),
          for (final issue in inspection.issues.take(5))
            Text(
              '${contentPackageErrorMessage(issue.code)}（${issue.path}）',
              style: TextStyle(color: secondary),
            ),
        ],
      ),
    );
  }
}

/// Completion receipt or error feedback card for content package import.
class ContentPackageImportResultCard extends StatelessWidget {
  const ContentPackageImportResultCard({
    super.key,
    required this.result,
    this.onDone,
    this.onRetry,
  });

  final ContentPackageImportResultView result;
  final VoidCallback? onDone;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final secondary = FixtureTokens.secondary(context);
    if (!result.isSuccess) {
      return FixturePanel(
        children: [
          Semantics(
            liveRegion: true,
            child: const FixtureHeading('词库包导入未完成'),
          ),
          Text(
            result.errorMessage ?? contentPackageErrorMessage(null),
            style: TextStyle(
              color: CupertinoColors.systemRed.resolveFrom(context),
            ),
          ),
          if (onRetry != null)
            FixtureAction(label: '重试', primary: true, onPressed: onRetry),
          if (onDone != null) FixtureAction(label: '返回', onPressed: onDone),
        ],
      );
    }

    final diff = result.appliedDiff ?? const ContentPackageDiffView();
    final versionText = result.version != null ? ' v${result.version}' : '';

    return FixturePanel(
      children: [
        Semantics(
          liveRegion: true,
          child: FixtureHeading(
            result.alreadyImported ? '该词库包此前已导入，本次无新增' : '词库包导入已完成',
          ),
        ),
        if (result.packageId != null)
          Text(
            '${result.packageId}$versionText',
            style: const TextStyle(fontWeight: FixtureTypography.headingWeight),
          ),
        if (!result.alreadyImported)
          Text(
            '新增 ${diff.totalNewItems} 项（词根 ${diff.newRoots} · 词缀 ${diff.newAffixes} · 单词 ${diff.newWords}）· 跳过一致 ${diff.totalUnchangedItems} 项。',
            style: const TextStyle(fontWeight: FixtureTypography.bodyWeight),
          )
        else
          Text(
            '已核对跳过 ${diff.totalUnchangedItems} 项，本机词库与学习进度未受影响。',
            style: TextStyle(color: secondary),
          ),
        if (result.payloadSha256 != null && result.payloadSha256!.isNotEmpty)
          Text(
            'SHA-256：${_shortChecksum(result.payloadSha256!)}',
            style: TextStyle(color: secondary),
          ),
        if (onDone != null)
          FixtureAction(label: '完成', primary: true, onPressed: onDone),
      ],
    );
  }
}

/// Interactive Cupertino pre-import confirmation page backed by
/// `importContentPackageProvider`.
class ContentPackageInspectionPage extends ConsumerStatefulWidget {
  const ContentPackageInspectionPage({
    super.key,
    required this.rawJson,
    required this.inspection,
    this.fileName,
  });

  final String rawJson;
  final ContentPackageInspection inspection;
  final String? fileName;

  @override
  ConsumerState<ContentPackageInspectionPage> createState() =>
      _ContentPackageInspectionPageState();
}

class _ContentPackageInspectionPageState
    extends ConsumerState<ContentPackageInspectionPage> {
  bool _busy = false;
  String? _importError;

  Future<void> _confirmImport() async {
    final view = contentPackageInspectionViewFromDomain(
      widget.inspection,
      fileName: widget.fileName,
    );
    if (_busy || !view.canConfirmImport) return;
    setState(() {
      _busy = true;
      _importError = null;
    });

    try {
      final result = await ref.read(importContentPackageProvider)(
        widget.rawJson,
      );
      if (!mounted) return;
      switch (result) {
        case Success<ContentPackageImportReceipt>(:final value):
          Navigator.of(context).pop(value);
        case Failure<ContentPackageImportReceipt>(:final error):
          setState(() {
            _busy = false;
            _importError = contentPackageErrorMessage(error.messageKey);
          });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _importError = contentPackageErrorMessage('seed.import_failed');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final view = contentPackageInspectionViewFromDomain(
      widget.inspection,
      fileName: widget.fileName,
    );
    return FixtureScaffold(
      title: '词库包预检',
      leading: Semantics(
        button: true,
        label: '返回',
        child: CupertinoButton(
          padding: EdgeInsets.zero,
          onPressed: _busy ? null : () => Navigator.of(context).pop(null),
          child: ExcludeSemantics(
            child: Text(
              '返回',
              style: TextStyle(color: FixtureTokens.accent(context)),
            ),
          ),
        ),
      ),
      children: [
        if (_importError != null)
          Semantics(
            liveRegion: true,
            child: FixturePanel(
              children: [
                Text(
                  _importError!,
                  style: TextStyle(
                    color: CupertinoColors.systemRed.resolveFrom(context),
                  ),
                ),
              ],
            ),
          ),
        ContentPackageInspectionPanel(
          inspection: view,
          busy: _busy,
          onConfirmImport: _confirmImport,
          onCancel: () => Navigator.of(context).pop(null),
        ),
      ],
    );
  }
}

/// Pushed Settings subpage for viewing installed content packages and
/// importing local `etyra-seed-package` files without affecting study progress.
class ContentPackageManagementPage extends ConsumerStatefulWidget {
  const ContentPackageManagementPage({super.key});

  @override
  ConsumerState<ContentPackageManagementPage> createState() =>
      _ContentPackageManagementPageState();
}

class _ContentPackageManagementPageState
    extends ConsumerState<ContentPackageManagementPage> {
  bool _loadingPackages = true;
  String? _listError;
  List<InstalledContentPackageView> _packages = const [];

  bool _importBusy = false;
  String? _notice;
  ContentPackageImportResultView? _result;

  @override
  void initState() {
    super.initState();
    _loadPackages();
  }

  Future<void> _loadPackages() async {
    setState(() {
      _loadingPackages = true;
      _listError = null;
    });
    try {
      final result = await ref.read(listInstalledContentPackagesProvider)();
      if (!mounted) return;
      setState(() {
        _loadingPackages = false;
        switch (result) {
          case Success<List<InstalledContentPackage>>(:final value):
            _packages = [
              for (final pkg in value)
                installedContentPackageViewFromDomain(pkg),
            ];
          case Failure<List<InstalledContentPackage>>(:final error):
            _listError = contentPackageErrorMessage(error.messageKey);
        }
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loadingPackages = false;
        _listError = contentPackageErrorMessage('storage.read_failed');
      });
    }
  }

  Future<void> _handlePickImportFile() async {
    if (_importBusy) return;
    setState(() {
      _importBusy = true;
      _notice = null;
      _result = null;
    });

    try {
      final outcome = await ref
          .read(contentPackageFileGatewayProvider)
          .pickPackageFile();
      if (!mounted) return;
      switch (outcome.status) {
        case ContentPackageFileStatus.cancelled:
          setState(() {
            _importBusy = false;
            _notice = '已取消选择词库包。';
          });
          return;
        case ContentPackageFileStatus.failed:
          setState(() {
            _importBusy = false;
            _result = ContentPackageImportResultView.failure(
              errorMessage: contentPackageErrorMessage(outcome.errorCode),
            );
          });
          return;
        case ContentPackageFileStatus.completed:
          final rawJson = outcome.content ?? '';
          final inspectResult = await ref.read(inspectContentPackageProvider)(
            rawJson,
          );
          if (!mounted) return;
          switch (inspectResult) {
            case Failure<ContentPackageInspection>(:final error):
              setState(() {
                _importBusy = false;
                _result = ContentPackageImportResultView.failure(
                  errorMessage: contentPackageErrorMessage(error.messageKey),
                );
              });
            case Success<ContentPackageInspection>(:final value):
              setState(() => _importBusy = false);
              final receipt = await Navigator.of(context)
                  .push<ContentPackageImportReceipt?>(
                    FixturePageRoute<ContentPackageImportReceipt?>(
                      context: context,
                      builder: (_) => ContentPackageInspectionPage(
                        rawJson: rawJson,
                        inspection: value,
                        fileName: outcome.fileName,
                      ),
                    ),
                  );
              if (!mounted || receipt == null) return;
              setState(() {
                _result = ContentPackageImportResultView.success(
                  packageId: receipt.packageId,
                  version: receipt.version,
                  payloadSha256: receipt.payloadSha256,
                  appliedDiff: contentPackageDiffViewFromDomain(
                    receipt.appliedDiff,
                  ),
                  alreadyImported: receipt.alreadyImported,
                );
              });
              await _loadPackages();
              if (!receipt.alreadyImported ||
                  receipt.appliedDiff.totalNewItems > 0) {
                ref.read(studyDataRevisionProvider.notifier).bump();
              }
          }
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _importBusy = false;
        _result = ContentPackageImportResultView.failure(
          errorMessage: contentPackageErrorMessage('content_import.file_read_failed'),
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final secondary = FixtureTokens.secondary(context);
    return FixtureScaffold(
      title: '词库包管理',
      leading: Semantics(
        button: true,
        label: '返回',
        child: CupertinoButton(
          padding: EdgeInsets.zero,
          onPressed: _importBusy ? null : () => Navigator.of(context).pop(),
          child: ExcludeSemantics(
            child: Text(
              '返回',
              style: TextStyle(color: FixtureTokens.accent(context)),
            ),
          ),
        ),
      ),
      children: [
        ContentPackageManagementCard(
          packages: _packages,
          busy: _importBusy,
          isLoading: _loadingPackages,
          errorMessage: _listError,
          onImportFile: _handlePickImportFile,
          onRetry: _loadPackages,
        ),
        if (_notice != null)
          Semantics(
            liveRegion: true,
            child: FixturePanel(
              children: [
                Text(_notice!, style: TextStyle(color: secondary)),
              ],
            ),
          ),
        if (_result != null)
          ContentPackageImportResultCard(
            result: _result!,
            onDone: () => setState(() => _result = null),
            onRetry: _handlePickImportFile,
          ),
      ],
    );
  }
}

String _versionLabel(ContentPackageInspectionView inspection) {
  final version = inspection.version!;
  final installed = inspection.installedVersion;
  if (inspection.status == ContentPackageViewStatus.upgrade &&
      installed != null) {
    return '版本：v$installed → v$version';
  }
  return '版本：v$version';
}

String _shortChecksum(String sha256) =>
    sha256.length <= 12 ? sha256 : '${sha256.substring(0, 12)}…';

String _formatLocalTimestamp(DateTime utc) {
  final local = utc.toLocal();
  final y = local.year.toString().padLeft(4, '0');
  final m = local.month.toString().padLeft(2, '0');
  final d = local.day.toString().padLeft(2, '0');
  final hh = local.hour.toString().padLeft(2, '0');
  final mm = local.minute.toString().padLeft(2, '0');
  return '$y-$m-$d $hh:$mm';
}
