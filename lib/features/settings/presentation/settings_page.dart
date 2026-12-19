import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/composition/backup_file_gateway.dart';
import '../../../app/composition/daily_reminder_gateway.dart';
import '../../../app/composition/pronunciation_gateway.dart';
import '../../../app/composition/providers.dart';
import '../../backup/domain/study_backup_models.dart';
import '../../review/domain/review_models.dart';
import '../../roots/presentation/widgets/fixture_widgets.dart';
import '../../shared/domain/catalog_overview.dart';
import '../../shared/domain/result.dart';
import '../../words/presentation/pronunciation_views.dart';
import 'content_package_views.dart';
import 'daily_reminder_views.dart';
import 'fsrs_optimizer_views.dart';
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

  bool _optimizingBusy = false;
  String? _optimizerNotice;
  String? _optimizerError;

  DailyReminderPermissionStatus _reminderPermission =
      DailyReminderPermissionStatus.notDetermined;
  bool _reminderBusy = false;
  String? _reminderStatus;
  String? _reminderError;

  late final PronunciationGateway _pronunciationGateway;
  bool _pronunciationBusy = false;
  String? _pronunciationStatus;
  String? _pronunciationError;

  int? _lastOwnRevision;

  void _bumpStudyDataRevision() {
    _lastOwnRevision = ref.read(studyDataRevisionProvider) + 1;
    ref.read(studyDataRevisionProvider.notifier).bump();
  }

  @override
  void initState() {
    super.initState();
    _pronunciationGateway = ref.read(pronunciationGatewayProvider);
    _loadAll();
  }

  @override
  void dispose() {
    unawaited(_pronunciationGateway.stop());
    super.dispose();
  }

  Future<void> _loadAll() async {
    await Future.wait([
      _loadOverview(),
      _loadMemoryStatus(),
      _loadReminderPermission(),
    ]);
    await _syncRestoredReminderIfAuthorized();
  }

  Future<void> _loadReminderPermission() async {
    try {
      final status = await ref
          .read(dailyReminderGatewayProvider)
          .getPermissionStatus();
      if (!mounted) return;
      setState(() => _reminderPermission = status);
    } catch (_) {
      if (!mounted) return;
      setState(
        () => _reminderPermission = DailyReminderPermissionStatus.unavailable,
      );
    }
  }

  Future<void> _syncRestoredReminderIfAuthorized() async {
    if (!mounted) return;
    if (_preferences.dailyReminderEnabled &&
        _reminderPermission == DailyReminderPermissionStatus.authorized) {
      try {
        await ref
            .read(dailyReminderGatewayProvider)
            .scheduleDailyReminder(
              hour: _preferences.dailyReminderHour,
              minute: _preferences.dailyReminderMinute,
              title: 'Etyra',
              body: '温和巩固一下今天的词根与单词吧。',
            );
      } catch (_) {}
    }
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

  Future<void> _handlePreviewOptimization() async {
    if (_optimizingBusy) return;
    setState(() {
      _optimizingBusy = true;
      _optimizerNotice = null;
      _optimizerError = null;
    });

    try {
      final result = await ref.read(previewFsrsOptimizationProvider)();
      if (!mounted) return;
      switch (result) {
        case Failure<FsrsOptimizationResult>(:final error):
          setState(() {
            _optimizingBusy = false;
            _optimizerError = fsrsOptimizationErrorMessage(error.messageKey);
          });
        case Success<FsrsOptimizationResult>(:final value):
          setState(() => _optimizingBusy = false);
          final activated = await Navigator.of(context).push<FsrsParameters?>(
            FixturePageRoute<FsrsParameters?>(
              context: context,
              builder: (_) => FsrsOptimizationPreviewPage(optimization: value),
            ),
          );
          if (!mounted || activated == null) return;
          setState(() {
            _activeProfile = activated;
            _optimizerNotice = '已启用本地优化参数（${activated.paramsVersion}）。';
          });
          _bumpStudyDataRevision();
          await _loadMemoryStatus();
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _optimizingBusy = false;
        _optimizerError = fsrsOptimizationErrorMessage('fsrs.interrupted');
      });
    }
  }

  Future<void> _handleRollbackParameters() async {
    if (_optimizingBusy) return;
    final confirmed = await showCupertinoDialog<bool>(
      context: context,
      builder: (context) => CupertinoAlertDialog(
        title: const Text('恢复官方默认参数？'),
        content: const Text('将切回 FSRS-6 官方默认参数，不会删除任何历史复习记录。'),
        actions: [
          CupertinoDialogAction(
            isDefaultAction: true,
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(
              '取消',
              style: TextStyle(color: FixtureTokens.accent(context)),
            ),
          ),
          CupertinoDialogAction(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('恢复默认'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;

    setState(() {
      _optimizingBusy = true;
      _optimizerNotice = null;
      _optimizerError = null;
    });

    try {
      final result = await ref.read(rollbackFsrsParametersProvider)();
      if (!mounted) return;
      switch (result) {
        case Failure<FsrsParameters>(:final error):
          setState(() {
            _optimizingBusy = false;
            _optimizerError = fsrsOptimizationErrorMessage(error.messageKey);
          });
        case Success<FsrsParameters>(:final value):
          setState(() {
            _optimizingBusy = false;
            _activeProfile = value;
            _optimizerNotice = '已恢复 FSRS-6 官方默认参数。';
          });
          _bumpStudyDataRevision();
          await _loadMemoryStatus();
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _optimizingBusy = false;
        _optimizerError = fsrsOptimizationErrorMessage('storage.write_failed');
      });
    }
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

  Future<void> _handleToggleReminder(bool enabled) async {
    if (_reminderBusy) return;
    setState(() {
      _reminderBusy = true;
      _reminderStatus = null;
      _reminderError = null;
    });

    final gateway = ref.read(dailyReminderGatewayProvider);
    try {
      if (enabled) {
        var permission = await gateway.getPermissionStatus();
        if (permission == DailyReminderPermissionStatus.notDetermined) {
          permission = await gateway.requestPermission();
        }
        if (!mounted) return;
        if (permission != DailyReminderPermissionStatus.authorized) {
          setState(() {
            _reminderPermission = permission;
            _reminderBusy = false;
            _reminderError = dailyReminderErrorMessage(
              permission == DailyReminderPermissionStatus.denied
                  ? 'reminder.permission_denied'
                  : 'reminder.unavailable',
            );
          });
          return;
        }

        final outcome = await gateway.scheduleDailyReminder(
          hour: _preferences.dailyReminderHour,
          minute: _preferences.dailyReminderMinute,
          title: 'Etyra',
          body: '温和巩固一下今天的词根与单词吧。',
        );
        if (!mounted) return;
        if (outcome.status != DailyReminderActionStatus.completed) {
          setState(() {
            _reminderBusy = false;
            if (outcome.status == DailyReminderActionStatus.permissionDenied) {
              _reminderPermission = DailyReminderPermissionStatus.denied;
            } else if (outcome.status ==
                DailyReminderActionStatus.unavailable) {
              _reminderPermission = DailyReminderPermissionStatus.unavailable;
            }
            _reminderError = dailyReminderErrorMessage(
              outcome.errorCode ?? 'reminder.schedule_failed',
            );
          });
          return;
        }

        final saved = await ref.read(updateStudyPreferencesProvider)(
          _preferences.copyWith(dailyReminderEnabled: true),
        );
        if (!mounted) return;
        switch (saved) {
          case Success<StudyPreferences>(:final value):
            setState(() {
              _preferences = value;
              _reminderPermission = permission;
              _reminderBusy = false;
              _reminderStatus =
                  '已开启每日 ${formatReminderTime(value.dailyReminderHour, value.dailyReminderMinute)} 本地复习提醒。';
            });
            _bumpStudyDataRevision();
          case Failure<StudyPreferences>():
            await gateway.cancelDailyReminder();
            if (!mounted) return;
            setState(() {
              _reminderBusy = false;
              _reminderError = '提醒偏好未成功保存，已取消本次提醒。';
            });
        }
      } else {
        final outcome = await gateway.cancelDailyReminder();
        if (!mounted) return;
        if (outcome.status == DailyReminderActionStatus.failed) {
          setState(() {
            _reminderBusy = false;
            _reminderError = dailyReminderErrorMessage(
              outcome.errorCode ?? 'reminder.cancel_failed',
            );
          });
          return;
        }
        final saved = await ref.read(updateStudyPreferencesProvider)(
          _preferences.copyWith(dailyReminderEnabled: false),
        );
        if (!mounted) return;
        switch (saved) {
          case Success<StudyPreferences>(:final value):
            setState(() {
              _preferences = value;
              _reminderBusy = false;
              _reminderStatus = '已关闭每日复习提醒。';
            });
            _bumpStudyDataRevision();
          case Failure<StudyPreferences>():
            setState(() {
              _reminderBusy = false;
              _reminderError = '关闭提醒偏好未成功保存，请重试。';
            });
        }
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _reminderBusy = false;
        _reminderError = dailyReminderErrorMessage(null);
      });
    }
  }

  Future<void> _handlePickReminderTime(int hour, int minute) async {
    if (_reminderBusy) return;
    setState(() {
      _reminderBusy = true;
      _reminderStatus = null;
      _reminderError = null;
    });

    final gateway = ref.read(dailyReminderGatewayProvider);
    final previousHour = _preferences.dailyReminderHour;
    final previousMinute = _preferences.dailyReminderMinute;
    try {
      if (_preferences.dailyReminderEnabled) {
        final outcome = await gateway.scheduleDailyReminder(
          hour: hour,
          minute: minute,
          title: 'Etyra',
          body: '温和巩固一下今天的词根与单词吧。',
        );
        if (!mounted) return;
        if (outcome.status != DailyReminderActionStatus.completed) {
          setState(() {
            _reminderBusy = false;
            if (outcome.status == DailyReminderActionStatus.permissionDenied) {
              _reminderPermission = DailyReminderPermissionStatus.denied;
            } else if (outcome.status ==
                DailyReminderActionStatus.unavailable) {
              _reminderPermission = DailyReminderPermissionStatus.unavailable;
            }
            _reminderError = dailyReminderErrorMessage(
              outcome.errorCode ?? 'reminder.schedule_failed',
            );
          });
          return;
        }
      }

      final saved = await ref.read(updateStudyPreferencesProvider)(
        _preferences.copyWith(
          dailyReminderHour: hour,
          dailyReminderMinute: minute,
        ),
      );
      if (!mounted) return;
      switch (saved) {
        case Success<StudyPreferences>(:final value):
          setState(() {
            _preferences = value;
            _reminderBusy = false;
            _reminderStatus =
                '提醒时间已更新为 ${formatReminderTime(value.dailyReminderHour, value.dailyReminderMinute)}。';
          });
          _bumpStudyDataRevision();
        case Failure<StudyPreferences>():
          if (_preferences.dailyReminderEnabled) {
            await gateway.scheduleDailyReminder(
              hour: previousHour,
              minute: previousMinute,
              title: 'Etyra',
              body: '温和巩固一下今天的词根与单词吧。',
            );
          }
          if (!mounted) return;
          setState(() {
            _reminderBusy = false;
            _reminderError = '提醒时间未成功保存，请重试。';
          });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _reminderBusy = false;
        _reminderError = dailyReminderErrorMessage('reminder.schedule_failed');
      });
    }
  }

  Future<void> _handleOpenSystemSettings() async {
    try {
      await ref.read(dailyReminderGatewayProvider).openSystemSettings();
    } catch (_) {}
  }

  Future<void> _handleSelectPronunciationAccent(String accentTag) async {
    final accent = PronunciationAccent.fromStorage(accentTag);
    if (accent == null || accent == _preferences.pronunciationAccent) return;
    setState(() {
      _pronunciationStatus = null;
      _pronunciationError = null;
    });
    await _savePreferences(_preferences.copyWith(pronunciationAccent: accent));
    if (!mounted || _preferencesError != null) return;
    setState(() {
      _pronunciationStatus =
          '默认口音已切换为${pronunciationAccentLabel(accent.bcp47Tag)}。';
    });
  }

  Future<void> _handleToggleAutoPlayPronunciation(bool enabled) async {
    if (enabled == _preferences.autoPlayPronunciation) return;
    setState(() {
      _pronunciationStatus = null;
      _pronunciationError = null;
    });
    await _savePreferences(
      _preferences.copyWith(autoPlayPronunciation: enabled),
    );
    if (!mounted || _preferencesError != null) return;
    setState(() {
      _pronunciationStatus = enabled
          ? '已开启显示答案时自动朗读单词。'
          : '已关闭显示答案时自动朗读单词。';
    });
  }

  Future<void> _handleTestSpeakPronunciation() async {
    if (_pronunciationBusy) return;
    final accentTag = _preferences.pronunciationAccent.bcp47Tag;
    setState(() {
      _pronunciationBusy = true;
      _pronunciationStatus = null;
      _pronunciationError = null;
    });
    try {
      final outcome = await _pronunciationGateway.speak(
        text: 'action',
        languageTag: accentTag,
      );
      if (!mounted) return;
      setState(() {
        _pronunciationBusy = false;
        if (outcome.status == PronunciationStatus.completed) {
          _pronunciationStatus =
              '已试听示例单词 action（${pronunciationAccentLabel(accentTag)}）。';
        } else {
          _pronunciationError = pronunciationErrorMessage(outcome.errorCode);
        }
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _pronunciationBusy = false;
        _pronunciationError = pronunciationErrorMessage(
          'pronunciation.speak_failed',
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<int>(studyDataRevisionProvider, (_, next) {
      if (next == _lastOwnRevision) return;
      _loadAll();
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
        DailyReminderCard(
          enabled: _preferences.dailyReminderEnabled,
          hour: _preferences.dailyReminderHour,
          minute: _preferences.dailyReminderMinute,
          permissionStatus: _reminderPermission,
          busy: _reminderBusy,
          statusMessage: _reminderStatus,
          errorMessage: _reminderError,
          onToggleEnabled: _handleToggleReminder,
          onPickTime: _handlePickReminderTime,
          onOpenSystemSettings: _handleOpenSystemSettings,
        ),
        PronunciationSettingsCard(
          accentTag: _preferences.pronunciationAccent.bcp47Tag,
          autoPlayOnReveal: _preferences.autoPlayPronunciation,
          busy: _pronunciationBusy || _savingPreferences,
          statusMessage: _pronunciationStatus,
          errorMessage: _pronunciationError,
          onSelectAccent: _handleSelectPronunciationAccent,
          onToggleAutoPlay: _handleToggleAutoPlayPronunciation,
          onTestSpeak: _handleTestSpeakPronunciation,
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
            if (!optimizer.isAvailable)
              Text(
                '当前设备未启用本地离线参数微调引擎。',
                style: TextStyle(color: secondary),
              )
            else if ((_validReviewCount ?? 0) < optimizer.minimumReviewCount) ...[
              Text(
                '还差 ${optimizer.minimumReviewCount - (_validReviewCount ?? 0)} 条有效复习记录即可开启本地离线微调（所有计算均在本机完成，不上传数据）。',
                style: TextStyle(color: secondary),
              ),
              const FixtureAction(label: '开始本地离线微调', onPressed: null),
            ] else ...[
              if (_optimizingBusy) ...[
                if (!MediaQuery.disableAnimationsOf(context))
                  const ExcludeSemantics(child: CupertinoActivityIndicator()),
                Semantics(
                  liveRegion: true,
                  child: Text('正在本机离线计算参数…', style: TextStyle(color: secondary)),
                ),
              ],
              FixtureAction(
                label: '开始本地离线微调',
                primary: true,
                onPressed: _optimizingBusy ? null : _handlePreviewOptimization,
              ),
            ],
            if (_activeProfile != null && !_activeProfile!.isDefault)
              FixtureAction(
                label: '恢复官方默认参数',
                onPressed: _optimizingBusy ? null : _handleRollbackParameters,
              ),
            if (_optimizerNotice != null)
              Semantics(
                liveRegion: true,
                child: Text(
                  _optimizerNotice!,
                  style: TextStyle(
                    color: FixtureTokens.accent(context),
                    fontWeight: FixtureTypography.bodyWeight,
                  ),
                ),
              ),
            if (_optimizerError != null)
              Semantics(
                liveRegion: true,
                child: Text(
                  _optimizerError!,
                  style: TextStyle(
                    color: CupertinoColors.systemRed.resolveFrom(context),
                  ),
                ),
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
            ] else if (_overview!.rootCount == 0 &&
                _overview!.wordCount == 0 &&
                _overview!.affixCount == 0)
              const Text(
                '本地词库尚未导入。',
                style: TextStyle(fontWeight: FixtureTypography.bodyWeight),
              )
            else
              Text(
                _overview!.affixCount > 0
                    ? '已导入 ${_overview!.rootCount} 个词根 · ${_overview!.affixCount} 个词缀 · ${_overview!.wordCount} 个单词'
                    : '已导入 ${_overview!.rootCount} 个词根 · ${_overview!.wordCount} 个单词',
                style: const TextStyle(fontWeight: FixtureTypography.bodyWeight),
              ),
            Text(
              '所有词库与学习记录仅保存在本机，无需联网或账号。',
              style: TextStyle(color: secondary),
            ),
            FixtureAction(
              label: '词库包管理与手动导入',
              onPressed: () => Navigator.of(context).push<void>(
                FixturePageRoute<void>(
                  context: context,
                  builder: (_) => const ContentPackageManagementPage(),
                ),
              ),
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
            const Text(
              'fsrs-rs',
              style: TextStyle(fontWeight: FixtureTypography.headingWeight),
            ),
            Text(
              'Open Spaced Repetition（BSD-3-Clause），用于本地离线 FSRS-6 参数微调与评估。',
              style: TextStyle(color: secondary),
            ),
            const Text(
              'dart-fsrs',
              style: TextStyle(fontWeight: FixtureTypography.headingWeight),
            ),
            Text(
              'Open Spaced Repetition（MIT），用于日常复习调度计算。',
              style: TextStyle(color: secondary),
            ),
            const Text(
              'cupertino_icons',
              style: TextStyle(fontWeight: FixtureTypography.headingWeight),
            ),
            Text(
              'Flutter / MIT，用于原生 iOS 风格图标字形。',
              style: TextStyle(color: secondary),
            ),
          ],
        ),
        const FixtureHeading('关于与版本'),
        FixturePanel(
          children: [
            Text(
              '当前版本：v${ref.watch(appVersionProvider)}',
              style: const TextStyle(fontWeight: FixtureTypography.bodyWeight),
            ),
            Text(
              '离线优先的英语词根词缀学习应用：内置 FSRS-6 记忆调度、本地离线参数微调、词根词缀图谱、离线英语发音、每日温和提醒与进度备份合并恢复。',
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
