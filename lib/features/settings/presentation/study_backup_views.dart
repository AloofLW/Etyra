import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/composition/providers.dart';
import '../../backup/domain/study_backup_models.dart';
import '../../roots/presentation/widgets/fixture_widgets.dart';
import '../../shared/domain/result.dart';

/// Maps machine error / gateway codes to user-friendly Chinese messages without
/// leaking internal exceptions, file paths, or user data.
String backupErrorMessage(String? code) => switch (code) {
  'backup.file_too_large' => '备份文件过大，无法安全读取。',
  'backup.file_picker_unavailable' => '当前环境暂不支持系统文件选择器。',
  'backup.file_export_failed' => '导出文件写入失败，请重试。',
  'backup.file_read_failed' => '无法读取所选备份文件，请确认文件权限与格式。',
  'backup.malformed_json' || 'backup.invalid_type' => '备份文件不是有效的 JSON 格式。',
  'backup.checksum_mismatch' => '备份文件 SHA-256 校验未通过，文件可能已损坏或被修改。',
  'backup.unsupported_format' => '不支持该备份文件格式。',
  'backup.unsupported_format_version' => '不支持该备份格式版本，请升级应用后再试。',
  'backup.unsupported_schema_version' => '不支持该备份数据结构版本，无法安全合并。',
  'backup.unsupported_checksum' => '不支持该备份的校验算法。',
  'backup.unsupported_scheduler' => '包含当前版本不支持的 FSRS 调度版本或状态。',
  'backup.record_conflict' ||
  'backup.learning_state_conflict' => '发现同 ID 记录内容冲突，为防止覆盖本机记录已阻止恢复。',
  'backup.unknown_field' => '备份包含当前版本无法识别的字段。',
  'backup.duplicate_record' => '备份文件内部存在重复主键记录。',
  'backup.dangling_session_ref' ||
  'backup.dangling_session_item_ref' => '备份中的学习会话引用不完整。',
  'backup.invalid_manifest' ||
  'backup.invalid_timestamp' ||
  'backup.invalid_enum' ||
  'backup.invalid_field' ||
  'backup.invalid_preference' ||
  'backup.invalid' => '备份文件内容校验未通过，请确认文件完整。',
  'backup.export_failed' => '导出学习进度失败，请重试。',
  'backup.inspect_failed' => '预检备份文件失败，请重试。',
  'backup.import_failed' => '合并恢复未完成，本机记录未被修改，请重试。',
  _ => '操作暂时无法完成，本机学习记录未被修改。',
};

/// Maps domain `StudyBackupMergePreview` to presentation summary.
StudyBackupPreviewSummary backupPreviewSummaryFromDomain(
  StudyBackupMergePreview preview,
) => StudyBackupPreviewSummary(
  newLearningStates: preview.newLearningStates,
  updatedLearningStates: preview.updatedLearningStates,
  newReviewLogs: preview.newReviewLogs,
  newStudySessions: preview.newStudySessions,
  newStudySessionItems: preview.newStudySessionItems,
  newStudyLogs: preview.newStudyLogs,
  newProfiles: preview.newProfiles,
  updatedPreferences: preview.updatedPreferences,
  skippedIdentical: preview.skippedIdentical,
  conflictCount: preview.conflictCount,
  missingContentCount: preview.missingContentCount,
  unknownSchedulerCount: preview.unknownSchedulerCount,
);

/// Maps domain `StudyBackupInspection` to presentation inspection snapshot.
StudyBackupInspectionView backupInspectionFromDomain(
  StudyBackupInspection inspection,
) => StudyBackupInspectionView(
  isValid: inspection.isValid,
  payloadSha256: inspection.payloadSha256,
  exportedAtUtc: inspection.exportedAtUtc,
  preview: backupPreviewSummaryFromDomain(inspection.preview),
  issues: [
    for (final issue in inspection.issues)
      StudyBackupIssueView(path: issue.path, code: issue.code),
  ],
);

/// Read-only UI issue item mapped from `StudyBackupIssue`.
final class StudyBackupIssueView {
  const StudyBackupIssueView({required this.path, required this.code});

  final String path;
  final String code;
}

/// Read-only UI merge summary mapped from `StudyBackupMergePreview`.
final class StudyBackupPreviewSummary {
  const StudyBackupPreviewSummary({
    this.newLearningStates = 0,
    this.updatedLearningStates = 0,
    this.newReviewLogs = 0,
    this.newStudySessions = 0,
    this.newStudySessionItems = 0,
    this.newStudyLogs = 0,
    this.newProfiles = 0,
    this.updatedPreferences = 0,
    this.skippedIdentical = 0,
    this.conflictCount = 0,
    this.missingContentCount = 0,
    this.unknownSchedulerCount = 0,
  });

  final int newLearningStates;
  final int updatedLearningStates;
  final int newReviewLogs;
  final int newStudySessions;
  final int newStudySessionItems;
  final int newStudyLogs;
  final int newProfiles;
  final int updatedPreferences;
  final int skippedIdentical;
  final int conflictCount;
  final int missingContentCount;
  final int unknownSchedulerCount;

  int get totalNewRecords =>
      newLearningStates +
      newReviewLogs +
      newStudySessions +
      newStudySessionItems +
      newStudyLogs +
      newProfiles;

  int get totalUpdatedRecords => updatedLearningStates + updatedPreferences;
}

/// Read-only UI inspection snapshot mapped from `StudyBackupInspection`.
final class StudyBackupInspectionView {
  const StudyBackupInspectionView({
    required this.isValid,
    this.payloadSha256,
    this.exportedAtUtc,
    this.preview = const StudyBackupPreviewSummary(),
    this.issues = const [],
  });

  final bool isValid;
  final String? payloadSha256;
  final DateTime? exportedAtUtc;
  final StudyBackupPreviewSummary preview;
  final List<StudyBackupIssueView> issues;

  bool get canConfirmImport =>
      isValid &&
      issues.isEmpty &&
      preview.conflictCount == 0 &&
      preview.unknownSchedulerCount == 0;
}

/// Read-only UI result snapshot for export or import completion / failure.
final class StudyBackupResultView {
  const StudyBackupResultView.exportSuccess({
    required this.payloadSha256,
    this.exportedLearningStates = 0,
    this.exportedReviewLogs = 0,
  }) : isExport = true,
       isSuccess = true,
       alreadyApplied = false,
       applied = null,
       errorMessage = null;

  const StudyBackupResultView.importSuccess({
    required this.payloadSha256,
    required this.applied,
    required this.alreadyApplied,
  }) : isExport = false,
       isSuccess = true,
       exportedLearningStates = 0,
       exportedReviewLogs = 0,
       errorMessage = null;

  const StudyBackupResultView.failure({
    required this.isExport,
    required this.errorMessage,
  }) : isSuccess = false,
       alreadyApplied = false,
       payloadSha256 = null,
       applied = null,
       exportedLearningStates = 0,
       exportedReviewLogs = 0;

  final bool isExport;
  final bool isSuccess;
  final bool alreadyApplied;
  final String? payloadSha256;
  final StudyBackupPreviewSummary? applied;
  final int exportedLearningStates;
  final int exportedReviewLogs;
  final String? errorMessage;
}

/// Honest backup & merge-restore entry card (embeddable in SettingsPage).
class StudyBackupIntroCard extends StatelessWidget {
  const StudyBackupIntroCard({
    super.key,
    this.busy = false,
    this.onExport,
    this.onPickImportFile,
  });

  final bool busy;
  final VoidCallback? onExport;
  final VoidCallback? onPickImportFile;

  @override
  Widget build(BuildContext context) {
    final secondary = FixtureTokens.secondary(context);
    return FixturePanel(
      children: [
        const FixtureHeading('学习进度备份与恢复'),
        Text(
          '仅导出学习进度、FSRS 记忆状态与偏好设置，不含词库正文。',
          style: TextStyle(color: secondary),
        ),
        Text(
          '采用明文 JSON 与 SHA-256 完整性校验（不加密），请妥善保管备份文件。',
          style: TextStyle(color: secondary),
        ),
        Text(
          '导入仅执行只合并恢复，不会清空本机已有学习记录。',
          style: TextStyle(color: secondary),
        ),
        if (busy)
          Semantics(
            liveRegion: true,
            child: Text('正在处理备份文件…', style: TextStyle(color: secondary)),
          ),
        FixtureAction(
          label: '导出学习进度',
          primary: true,
          onPressed: busy ? null : onExport,
        ),
        FixtureAction(
          label: '从备份文件合并恢复',
          onPressed: busy ? null : onPickImportFile,
        ),
      ],
    );
  }
}

/// Pre-import dry-run diff and fail-closed validation panel.
class StudyBackupInspectionPanel extends StatelessWidget {
  const StudyBackupInspectionPanel({
    super.key,
    required this.inspection,
    this.busy = false,
    this.onConfirmImport,
    this.onCancel,
  });

  final StudyBackupInspectionView inspection;
  final bool busy;
  final VoidCallback? onConfirmImport;
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) {
    final secondary = FixtureTokens.secondary(context);
    final preview = inspection.preview;
    final canConfirm = !busy && inspection.canConfirmImport;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: FixtureTokens.gap,
      children: [
        FixturePanel(
          children: [
            const FixtureHeading('备份预检摘要'),
            if (inspection.exportedAtUtc != null)
              Text(
                '备份时间：${_formatLocalTimestamp(inspection.exportedAtUtc!)}',
                style: TextStyle(color: secondary),
              ),
            if (inspection.payloadSha256 != null &&
                inspection.payloadSha256!.isNotEmpty)
              Text(
                'SHA-256：${_shortChecksum(inspection.payloadSha256!)}',
                style: TextStyle(color: secondary),
              ),
            Text(
              '将新增：${preview.totalNewRecords} 项（学习状态 ${preview.newLearningStates} · 复习记录 ${preview.newReviewLogs} · 会话 ${preview.newStudySessions}）',
              style: const TextStyle(fontWeight: FixtureTypography.bodyWeight),
            ),
            Text(
              '将合并更新：${preview.totalUpdatedRecords} 项（学习状态 ${preview.updatedLearningStates} · 偏好 ${preview.updatedPreferences}）',
            ),
            Text(
              '完全一致将跳过：${preview.skippedIdentical} 项',
              style: TextStyle(color: secondary),
            ),
            if (preview.missingContentCount > 0)
              Semantics(
                liveRegion: true,
                child: Text(
                  '提示：本机尚未安装其中 ${preview.missingContentCount} 项词库内容，合并后仍会完整保留这些学习进度。',
                  style: TextStyle(
                    color: FixtureTokens.accent(context),
                    fontWeight: FixtureTypography.bodyWeight,
                  ),
                ),
              ),
          ],
        ),
        if (!inspection.canConfirmImport)
          Semantics(
            liveRegion: true,
            child: FixturePanel(
              children: [
                const FixtureHeading('暂无法合并恢复'),
                if (preview.conflictCount > 0)
                  Text(
                    '发现 ${preview.conflictCount} 项记录冲突（同 ID 内容不一致），为防止覆盖本机记录已阻止导入。',
                    style: TextStyle(
                      color: CupertinoColors.systemRed.resolveFrom(context),
                    ),
                  ),
                if (preview.unknownSchedulerCount > 0)
                  Text(
                    '包含 ${preview.unknownSchedulerCount} 项当前版本不支持的 FSRS 调度版本或状态，无法安全合并。',
                    style: TextStyle(
                      color: CupertinoColors.systemRed.resolveFrom(context),
                    ),
                  ),
                if (!inspection.isValid || inspection.issues.isNotEmpty)
                  Text(
                    '备份文件格式无效或 SHA-256 校验未通过，请确认文件完整。',
                    style: TextStyle(
                      color: CupertinoColors.systemRed.resolveFrom(context),
                    ),
                  ),
                for (final issue in inspection.issues.take(5))
                  Text(
                    '${backupErrorMessage(issue.code)}（${issue.path}）',
                    style: TextStyle(color: secondary),
                  ),
              ],
            ),
          ),
        if (busy)
          Semantics(
            liveRegion: true,
            child: Text('正在合并恢复学习进度…', style: TextStyle(color: secondary)),
          ),
        FixtureAction(
          label: '确认合并恢复',
          primary: true,
          onPressed: canConfirm ? onConfirmImport : null,
        ),
        FixtureAction(label: '取消', onPressed: busy ? null : onCancel),
      ],
    );
  }
}

/// Interactive Cupertino pre-import confirmation page backed by
/// `importStudyBackupProvider`.
class StudyBackupInspectionPage extends ConsumerStatefulWidget {
  const StudyBackupInspectionPage({
    super.key,
    required this.rawJson,
    required this.inspection,
  });

  final String rawJson;
  final StudyBackupInspection inspection;

  @override
  ConsumerState<StudyBackupInspectionPage> createState() =>
      _StudyBackupInspectionPageState();
}

class _StudyBackupInspectionPageState
    extends ConsumerState<StudyBackupInspectionPage> {
  bool _busy = false;
  String? _importError;

  Future<void> _confirmImport() async {
    if (_busy || !widget.inspection.isValid) return;
    setState(() {
      _busy = true;
      _importError = null;
    });

    try {
      final result = await ref.read(importStudyBackupProvider)(widget.rawJson);
      if (!mounted) return;
      switch (result) {
        case Success<StudyBackupImportReceipt>(:final value):
          Navigator.of(context).pop(value);
        case Failure<StudyBackupImportReceipt>(:final error):
          setState(() {
            _busy = false;
            _importError = backupErrorMessage(error.messageKey);
          });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _importError = backupErrorMessage('backup.import_failed');
      });
    }
  }

  @override
  Widget build(BuildContext context) => FixtureScaffold(
    title: '备份预检',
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
      StudyBackupInspectionPanel(
        inspection: backupInspectionFromDomain(widget.inspection),
        busy: _busy,
        onConfirmImport: _confirmImport,
        onCancel: () => Navigator.of(context).pop(null),
      ),
    ],
  );
}

/// Completion receipt or error feedback card for export and import operations.
class StudyBackupResultCard extends StatelessWidget {
  const StudyBackupResultCard({
    super.key,
    required this.result,
    this.onDone,
    this.onRetry,
  });

  final StudyBackupResultView result;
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
            child: FixtureHeading(result.isExport ? '导出未完成' : '恢复未完成'),
          ),
          Text(
            result.errorMessage ?? '操作暂时无法完成，本机学习记录未被修改。',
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

    if (result.isExport) {
      return FixturePanel(
        children: [
          Semantics(
            liveRegion: true,
            child: const FixtureHeading('学习进度已导出'),
          ),
          Text(
            '已导出学习状态 ${result.exportedLearningStates} 项 · 复习记录 ${result.exportedReviewLogs} 条。',
            style: const TextStyle(fontWeight: FixtureTypography.bodyWeight),
          ),
          Text(
            '文件采用明文 JSON + SHA-256 校验，请妥善保存。',
            style: TextStyle(color: secondary),
          ),
          if (result.payloadSha256 != null)
            Text(
              'SHA-256：${_shortChecksum(result.payloadSha256!)}',
              style: TextStyle(color: secondary),
            ),
          if (onDone != null)
            FixtureAction(label: '完成', primary: true, onPressed: onDone),
        ],
      );
    }

    final applied = result.applied ?? const StudyBackupPreviewSummary();
    return FixturePanel(
      children: [
        Semantics(
          liveRegion: true,
          child: FixtureHeading(
            result.alreadyApplied ? '该备份记录已全部存在，本次无新增' : '合并恢复已完成',
          ),
        ),
        if (!result.alreadyApplied)
          Text(
            '新增 ${applied.totalNewRecords} 项 · 合并更新 ${applied.totalUpdatedRecords} 项 · 跳过一致 ${applied.skippedIdentical} 项。',
            style: const TextStyle(fontWeight: FixtureTypography.bodyWeight),
          )
        else
          Text(
            '该备份此前已合入，本次无重复写入（已核对跳过 ${applied.skippedIdentical} 项）。',
            style: TextStyle(color: secondary),
          ),
        if (applied.missingContentCount > 0)
          Text(
            '其中 ${applied.missingContentCount} 项尚未安装对应词库，进度已安全保留。',
            style: TextStyle(color: secondary),
          ),
        if (onDone != null)
          FixtureAction(label: '完成', primary: true, onPressed: onDone),
      ],
    );
  }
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
