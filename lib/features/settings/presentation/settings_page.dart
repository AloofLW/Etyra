import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/composition/backup_file_gateway.dart';
import '../../../app/composition/providers.dart';
import '../../backup/domain/study_backup_models.dart';
import '../../review/domain/review_models.dart';
import '../../roots/presentation/widgets/fixture_widgets.dart';
import '../../shared/domain/catalog_overview.dart';
import '../../shared/domain/result.dart';
import 'study_backup_views.dart';

/// Honest v0.2 settings, memory model preferences, FSRS status, and
/// open-license attribution page.
class SettingsPage extends ConsumerStatefulWidget {
  const SettingsPage({super.key});

  @override
  ConsumerState<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends ConsumerState<SettingsPage> {
  static const _retentionOptions = [0.85, 0.88, 0.90, 0.92];

  bool _loadingOverview = true;
  bool _overviewFailed = false;
  CatalogOverview? _overview;

  bool _loadingMemory = true;
  bool _savingPreferences = false;
  String? _preferencesError;
  StudyPreferences _preferences = StudyPreferences.defaults;
  FsrsParameters? _activeProfile;
  int? _validReviewCount;

  bool _backupBusy = false;
  String? _backupNotice;
  StudyBackupResultView? _backupResult;
  int? _lastOwnRevision;

  void _bumpStudyDataRevision() {
    _lastOwnRevision = ref.read(studyDataRevisionProvider) + 1;
    ref.read(studyDataRevisionProvider.notifier).bump();
  }

  @override
  void initState() {
    super.initState();
    _loadAll();
  }

  Future<void> _loadAll() async {
    await Future.wait([_loadOverview(), _loadMemoryStatus()]);
  }

  Future<void> _loadOverview() async {
    setState(() {
      _loadingOverview = true;
      _overviewFailed = false;
    });
    try {
      final result = await ref.read(getCatalogOverviewProvider)();
      if (!mounted) return;
      setState(() {
        _loadingOverview = false;
        switch (result) {
          case Success<CatalogOverview>(:final value):
            _overview = value;
          case Failure<CatalogOverview>():
            _overviewFailed = true;
        }
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loadingOverview = false;
        _overviewFailed = true;
      });
    }
  }

  Future<void> _loadMemoryStatus() async {
    setState(() {
      _loadingMemory = true;
      _preferencesError = null;
    });
    try {
      final results = await Future.wait<Object>([
        ref.read(getStudyPreferencesProvider)(),
        ref.read(getActiveFsrsProfileProvider)(),
        ref.read(getValidReviewLogCountProvider)(),
      ]);
      if (!mounted) return;
      final prefsResult = results[0] as Result<StudyPreferences>;
      final profileResult = results[1] as Result<FsrsParameters>;
      final countResult = results[2] as Result<int>;
      setState(() {
        _loadingMemory = false;
        if (prefsResult is Success<StudyPreferences>) {
          _preferences = prefsResult.value;
        }
        if (profileResult is Success<FsrsParameters>) {
          _activeProfile = profileResult.value;
        }
        if (countResult is Success<int>) {
          _validReviewCount = countResult.value;
        }
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loadingMemory = false;
      });
    }
  }

  Future<void> _savePreferences(StudyPreferences next) async {
    if (_savingPreferences || next == _preferences) return;
    final previous = _preferences;
    setState(() {
      _savingPreferences = true;
      _preferencesError = null;
      _preferences = next;
    });

    try {
      final result = await ref.read(updateStudyPreferencesProvider)(next);
      if (!mounted) return;
      setState(() {
        _savingPreferences = false;
        switch (result) {
          case Success<StudyPreferences>(:final value):
            _preferences = value;
            _bumpStudyDataRevision();
          case Failure<StudyPreferences>():
            _preferences = previous;
            _preferencesError = '学习偏好未成功保存，请重试。';
        }
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _savingPreferences = false;
        _preferences = previous;
        _preferencesError = '学习偏好未成功保存，请重试。';
      });
    }
  }

  double _nearestRetention(double value) {
    var best = _retentionOptions.first;
    var minDiff = (value - best).abs();
    for (final candidate in _retentionOptions) {
      final diff = (value - candidate).abs();
      if (diff < minDiff) {
        minDiff = diff;
        best = candidate;
      }
    }
    return best;
  }

  String _suggestedBackupFileName() {
    final now = DateTime.now();
    final y = now.year.toString().padLeft(4, '0');
    final m = now.month.toString().padLeft(2, '0');
    final d = now.day.toString().padLeft(2, '0');
    return 'etyra-study-backup-$y$m$d.json';
  }

  Future<void> _handleExportBackup() async {
    if (_backupBusy) return;
    setState(() {
      _backupBusy = true;
      _backupNotice = null;
      _backupResult = null;
    });

    try {
      final exportResult = await ref.read(exportStudyBackupProvider)();
      if (!mounted) return;
      switch (exportResult) {
        case Failure<StudyBackupExportResult>(:final error):
          setState(() {
            _backupBusy = false;
            _backupResult = StudyBackupResultView.failure(
              isExport: true,
              errorMessage: backupErrorMessage(error.messageKey),
            );
          });
        case Success<StudyBackupExportResult>(:final value):
          final gatewayOutcome = await ref
              .read(backupFileGatewayProvider)
              .exportJsonFile(
                suggestedFileName: _suggestedBackupFileName(),
                content: value.json,
              );
          if (!mounted) return;
          setState(() {
            _backupBusy = false;
            switch (gatewayOutcome.status) {
              case BackupFileStatus.completed:
                _backupResult = StudyBackupResultView.exportSuccess(
                  payloadSha256: value.payloadSha256,
                  exportedLearningStates: value.counts.learningStates,
                  exportedReviewLogs: value.counts.reviewLogs,
                );
              case BackupFileStatus.cancelled:
                _backupNotice = '已取消导出。';
              case BackupFileStatus.failed:
                _backupResult = StudyBackupResultView.failure(
                  isExport: true,
                  errorMessage: backupErrorMessage(gatewayOutcome.errorCode),
                );
            }
          });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _backupBusy = false;
        _backupResult = StudyBackupResultView.failure(
          isExport: true,
          errorMessage: backupErrorMessage('backup.export_failed'),
        );
      });
    }
  }

  Future<void> _handlePickImportBackup() async {
    if (_backupBusy) return;
    setState(() {
      _backupBusy = true;
      _backupNotice = null;
      _backupResult = null;
    });

    try {
      final pickOutcome = await ref
          .read(backupFileGatewayProvider)
          .pickJsonFile();
      if (!mounted) return;
      switch (pickOutcome.status) {
        case BackupFileStatus.cancelled:
          setState(() => _backupBusy = false);
          return;
        case BackupFileStatus.failed:
          setState(() {
            _backupBusy = false;
            _backupResult = StudyBackupResultView.failure(
              isExport: false,
              errorMessage: backupErrorMessage(pickOutcome.errorCode),
            );
          });
          return;
        case BackupFileStatus.completed:
          final rawJson = pickOutcome.content ?? '';
          final inspectResult = await ref.read(inspectStudyBackupProvider)(
            rawJson,
          );
          if (!mounted) return;
          switch (inspectResult) {
            case Failure<StudyBackupInspection>(:final error):
              setState(() {
                _backupBusy = false;
                _backupResult = StudyBackupResultView.failure(
                  isExport: false,
                  errorMessage: backupErrorMessage(error.messageKey),
                );
              });
            case Success<StudyBackupInspection>(:final value):
              setState(() => _backupBusy = false);
              final receipt = await Navigator.of(context)
                  .push<StudyBackupImportReceipt?>(
                    FixturePageRoute<StudyBackupImportReceipt?>(
                      context: context,
                      builder: (_) => StudyBackupInspectionPage(
                        rawJson: rawJson,
                        inspection: value,
                      ),
                    ),
                  );
              if (!mounted || receipt == null) return;
              setState(() {
                _backupResult = StudyBackupResultView.importSuccess(
                  payloadSha256: receipt.payloadSha256,
                  applied: backupPreviewSummaryFromDomain(receipt.applied),
                  alreadyApplied: receipt.alreadyApplied,
                );
              });
              if (!receipt.alreadyApplied || receipt.applied.totalChanges > 0) {
                _bumpStudyDataRevision();
              }
              await _loadAll();
          }
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _backupBusy = false;
        _backupResult = StudyBackupResultView.failure(
          isExport: false,
          errorMessage: backupErrorMessage('backup.inspect_failed'),
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<int>(studyDataRevisionProvider, (_, next) {
      if (next == _lastOwnRevision) return;
      _loadMemoryStatus();
    });
    final secondary = FixtureTokens.secondary(context);
    final optimizer = ref.watch(localFsrsOptimizerAdapterProvider);
    final selectedRetention = _nearestRetention(_preferences.desiredRetention);

    return FixtureScaffold(
      title: '设置',
      children: [
        const FixtureHeading('记忆模型与学习偏好'),
        FixturePanel(
          children: [
            if (_loadingMemory)
              Semantics(
                liveRegion: true,
                child: Text('正在读取学习偏好…', style: TextStyle(color: secondary)),
              ),
            if (_preferencesError != null)
              Semantics(
                liveRegion: true,
                child: Text(
                  _preferencesError!,
                  style: TextStyle(
                    color: CupertinoColors.systemRed.resolveFrom(context),
                  ),
                ),
              ),
            const Text(
              '评分键模式',
              style: TextStyle(fontWeight: FixtureTypography.headingWeight),
            ),
            CupertinoSlidingSegmentedControl<ReviewRatingMode>(
              groupValue: _preferences.ratingMode,
              onValueChanged: _savingPreferences
                  ? (_) {}
                  : (mode) {
                      if (mode != null) {
                        _savePreferences(
                          _preferences.copyWith(ratingMode: mode),
                        );
                      }
                    },
              children: const {
                ReviewRatingMode.threeKey: Padding(
                  padding: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  child: Text('3 键'),
                ),
                ReviewRatingMode.twoKey: Padding(
                  padding: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  child: Text('2 键'),
                ),
              },
            ),
            Text(
              '3 键：忘了 / 模糊 / 记得；2 键：需巩固 / 记得。',
              style: TextStyle(color: secondary),
            ),
            _StepperRow(
              label: '每日新词上限',
              valueText: '${_preferences.dailyNewLimit} 词/天',
              canDecrement:
                  !_savingPreferences &&
                  _preferences.dailyNewLimit >
                      StudyPreferences.minDailyNewLimit,
              canIncrement:
                  !_savingPreferences &&
                  _preferences.dailyNewLimit <
                      StudyPreferences.maxDailyNewLimit,
              onDecrement: () => _savePreferences(
                _preferences.copyWith(
                  dailyNewLimit: (_preferences.dailyNewLimit - 5).clamp(
                    StudyPreferences.minDailyNewLimit,
                    StudyPreferences.maxDailyNewLimit,
                  ),
                ),
              ),
              onIncrement: () => _savePreferences(
                _preferences.copyWith(
                  dailyNewLimit: (_preferences.dailyNewLimit + 5).clamp(
                    StudyPreferences.minDailyNewLimit,
                    StudyPreferences.maxDailyNewLimit,
                  ),
                ),
              ),
            ),
            _StepperRow(
              label: '每日复习软上限',
              valueText: '${_preferences.dailyReviewSoftCap} 词/天',
              canDecrement:
                  !_savingPreferences &&
                  _preferences.dailyReviewSoftCap >
                      StudyPreferences.minDailyReviewSoftCap,
              canIncrement:
                  !_savingPreferences &&
                  _preferences.dailyReviewSoftCap <
                      StudyPreferences.maxDailyReviewSoftCap,
              onDecrement: () => _savePreferences(
                _preferences.copyWith(
                  dailyReviewSoftCap: (_preferences.dailyReviewSoftCap - 20)
                      .clamp(
                        StudyPreferences.minDailyReviewSoftCap,
                        StudyPreferences.maxDailyReviewSoftCap,
                      ),
                ),
              ),
              onIncrement: () => _savePreferences(
                _preferences.copyWith(
                  dailyReviewSoftCap: (_preferences.dailyReviewSoftCap + 20)
                      .clamp(
                        StudyPreferences.minDailyReviewSoftCap,
                        StudyPreferences.maxDailyReviewSoftCap,
                      ),
                ),
              ),
            ),
            const Text(
              '目标保留率',
              style: TextStyle(fontWeight: FixtureTypography.headingWeight),
            ),
            CupertinoSlidingSegmentedControl<double>(
              groupValue: selectedRetention,
              onValueChanged: _savingPreferences
                  ? (_) {}
                  : (value) {
                      if (value != null) {
                        _savePreferences(
                          _preferences.copyWith(desiredRetention: value),
                        );
                      }
                    },
              children: {
                0.85: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                  child: Text('85%'),
                ),
                0.88: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                  child: Text('88%'),
                ),
                0.90: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                  child: Text('90%'),
                ),
                0.92: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                  child: Text('92%'),
                ),
              },
            ),
            Text(
              '目标保留率越高，记忆越稳固，每日复习量也会相应增加。',
              style: TextStyle(color: secondary),
            ),
            Row(
              children: [
                const Expanded(
                  child: Text(
                    '同族词错峰',
                    style: TextStyle(fontWeight: FixtureTypography.headingWeight),
                  ),
                ),
                Semantics(
                  label: '同族词错峰',
                  child: CupertinoSwitch(
                    value: _preferences.siblingBuryingEnabled,
                    activeTrackColor: FixtureTokens.warmAction.resolveFrom(
                      context,
                    ),
                    onChanged: _savingPreferences
                        ? null
                        : (enabled) => _savePreferences(
                            _preferences.copyWith(
                              siblingBuryingEnabled: enabled,
                            ),
                          ),
                  ),
                ),
              ],
            ),
            Text(
              '同一学习日避免同词根的已学词集中出现，减少近义混淆。',
              style: TextStyle(color: secondary),
            ),
          ],
        ),
        const FixtureHeading('FSRS 参数与离线微调'),
        FixturePanel(
          children: [
            Text(
              _activeProfile == null
                  ? '当前算法：FSRS-6 官方默认参数'
                  : (_activeProfile!.isDefault
                        ? '当前算法：FSRS-6 官方默认参数（${_activeProfile!.paramsVersion}）'
                        : '当前算法：FSRS-6 本地优化参数（${_activeProfile!.paramsVersion}）'),
              style: const TextStyle(fontWeight: FixtureTypography.bodyWeight),
            ),
            Text(
              '已累计有效复习：${_validReviewCount ?? 0} / ${optimizer.minimumReviewCount} 条',
              style: TextStyle(color: secondary),
            ),
            Text(
              optimizer.isAvailable
                  ? '离线参数微调引擎已就绪。'
                  : '本地离线参数微调引擎将在后续版本启用。',
              style: TextStyle(color: secondary),
            ),
          ],
        ),
        const FixtureHeading('本地词库与数据'),
        FixturePanel(
          children: [
            if (_loadingOverview) ...[
              if (!MediaQuery.disableAnimationsOf(context))
                const ExcludeSemantics(child: CupertinoActivityIndicator()),
              Semantics(liveRegion: true, child: const Text('正在读取本地词库信息…')),
            ] else if (_overviewFailed || _overview == null) ...[
              Semantics(liveRegion: true, child: const Text('本地词库信息暂时无法读取。')),
              FixtureAction(
                label: '重试',
                primary: true,
                onPressed: _loadOverview,
              ),
            ] else if (_overview!.rootCount == 0 && _overview!.wordCount == 0)
              const Text(
                '本地词库尚未导入。',
                style: TextStyle(fontWeight: FixtureTypography.bodyWeight),
              )
            else
              Text(
                '已导入 ${_overview!.rootCount} 个词根 · ${_overview!.wordCount} 个单词',
                style: const TextStyle(fontWeight: FixtureTypography.bodyWeight),
              ),
            Text(
              '所有词库与学习记录仅保存在本机，无需联网或账号。',
              style: TextStyle(color: secondary),
            ),
          ],
        ),
        StudyBackupIntroCard(
          busy: _backupBusy,
          onExport: _handleExportBackup,
          onPickImportFile: _handlePickImportBackup,
        ),
        if (_backupNotice != null)
          Semantics(
            liveRegion: true,
            child: FixturePanel(
              children: [
                Text(_backupNotice!, style: TextStyle(color: secondary)),
              ],
            ),
          ),
        if (_backupResult != null)
          StudyBackupResultCard(
            result: _backupResult!,
            onDone: () => setState(() => _backupResult = null),
            onRetry: _backupResult!.isSuccess
                ? null
                : () {
                    if (_backupResult!.isExport) {
                      _handleExportBackup();
                    } else {
                      _handlePickImportBackup();
                    }
                  },
          ),
        const FixtureHeading('开放许可与来源署名'),
        FixturePanel(
          children: [
            const Text(
              'English Wiktionary',
              style: TextStyle(fontWeight: FixtureTypography.headingWeight),
            ),
            Text(
              '采用 CC BY-SA 4.0 许可，用于词源与构词关系审校。',
              style: TextStyle(color: secondary),
            ),
            const Text(
              'Open English WordNet (OEWN)',
              style: TextStyle(fontWeight: FixtureTypography.headingWeight),
            ),
            Text(
              '采用 CC BY 4.0 许可（derived from Princeton WordNet），用于英文词性与释义辅助。',
              style: TextStyle(color: secondary),
            ),
            const Text(
              'Kaikki.org / Wiktextract',
              style: TextStyle(fontWeight: FixtureTypography.headingWeight),
            ),
            Text(
              '提供基于 Wiktionary 的结构化词典抽取与署名参考。',
              style: TextStyle(color: secondary),
            ),
          ],
        ),
        const FixtureHeading('版本与后续计划'),
        FixturePanel(
          children: [
            const Text(
              '当前版本：v0.2 记忆模型版（FSRS-6）',
              style: TextStyle(fontWeight: FixtureTypography.bodyWeight),
            ),
            Text(
              '本地进度备份与离线参数微调引擎将在后续版本接入，当前不提供未实装的占位开关。',
              style: TextStyle(color: secondary),
            ),
          ],
        ),
      ],
    );
  }
}

class _StepperRow extends StatelessWidget {
  const _StepperRow({
    required this.label,
    required this.valueText,
    required this.canDecrement,
    required this.canIncrement,
    required this.onDecrement,
    required this.onIncrement,
  });

  final String label;
  final String valueText;
  final bool canDecrement;
  final bool canIncrement;
  final VoidCallback onDecrement;
  final VoidCallback onIncrement;

  @override
  Widget build(BuildContext context) {
    final accent = FixtureTokens.accent(context);
    final secondary = FixtureTokens.secondary(context);
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 12,
      runSpacing: 8,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: const TextStyle(fontWeight: FixtureTypography.headingWeight),
            ),
            Text(valueText, style: TextStyle(color: secondary)),
          ],
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Semantics(
              button: true,
              label: '减少$label',
              child: CupertinoButton(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                minimumSize: const Size(
                  FixtureTokens.touchTarget,
                  FixtureTokens.touchTarget,
                ),
                onPressed: canDecrement ? onDecrement : null,
                child: ExcludeSemantics(
                  child: Text(
                    '−',
                    style: TextStyle(
                      fontSize: 20,
                      color: canDecrement ? accent : secondary,
                      fontWeight: FixtureTypography.headingWeight,
                    ),
                  ),
                ),
              ),
            ),
            Semantics(
              button: true,
              label: '增加$label',
              child: CupertinoButton(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                minimumSize: const Size(
                  FixtureTokens.touchTarget,
                  FixtureTokens.touchTarget,
                ),
                onPressed: canIncrement ? onIncrement : null,
                child: ExcludeSemantics(
                  child: Text(
                    '+',
                    style: TextStyle(
                      fontSize: 20,
                      color: canIncrement ? accent : secondary,
                      fontWeight: FixtureTypography.headingWeight,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
