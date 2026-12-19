import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:drift_flutter/drift_flutter.dart';

import '../../database/app_database.dart';
import '../../features/backup/application/study_backup_use_cases.dart';
import '../../features/backup/data/drift_study_backup_repository.dart';
import '../../features/backup/domain/study_backup_repository.dart';
import '../../features/content_import/application/content_package_use_cases.dart';
import '../../features/content_import/data/drift_content_package_repository.dart';
import '../../features/content_import/domain/content_package_repository.dart';
import '../../features/review/application/fsrs_optimization_use_cases.dart';
import '../../features/review/application/get_review_stats.dart';
import '../../features/review/application/review_use_cases.dart';
import '../../features/review/data/dart_fsrs_engine_adapter.dart';
import '../../features/review/data/drift_fsrs_optimization_repository.dart';
import '../../features/review/data/drift_review_repository.dart';
import '../../features/review/data/drift_review_stats_repository.dart';
import '../../features/review/data/drift_study_preferences_repository.dart';
import '../../features/review/data/ffi_local_fsrs_optimizer_adapter.dart';
import '../../features/review/domain/daily_queue_planner.dart';
import '../../features/review/domain/fsrs_adapter.dart';
import '../../features/review/domain/fsrs_optimization_repository.dart';
import '../../features/review/domain/review_repository.dart';
import '../../features/review/domain/review_stats_repository.dart';
import '../../features/roots/application/affix_queries.dart';
import '../../features/roots/application/root_queries.dart';
import '../../features/roots/domain/affix_repository.dart';
import '../../features/roots/domain/root_repository.dart';
import 'app_metadata.dart';
import 'backup_file_gateway.dart';
import 'content_package_file_gateway.dart';
import 'daily_reminder_gateway.dart';
import 'pronunciation_gateway.dart';
import '../../features/shared/application/get_catalog_overview.dart';
import '../../features/shared/data/drift_content_repository.dart';
import '../../features/shared/domain/catalog_overview.dart';
import '../../features/study/application/get_learning_state.dart';
import '../../features/study/application/study_commands.dart';
import '../../features/study/data/drift_learning_state_repository.dart';
import '../../features/study/data/drift_study_repository.dart';
import '../../features/study/domain/study_repository.dart';
import '../../features/words/application/word_queries.dart';
import '../../features/words/domain/word_repository.dart';

/// The single lazily opened SQLite database for the application scope.
final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final database = AppDatabase(driftDatabase(name: 'etyra'));
  ref.onDispose(() => unawaited(database.close()));
  return database;
});

/// One content adapter implements all read-only content repositories.
final driftContentRepositoryProvider = Provider<DriftContentRepository>(
  (ref) => DriftContentRepository(ref.watch(appDatabaseProvider)),
);

final rootRepositoryProvider = Provider<RootRepository>(
  (ref) => ref.watch(driftContentRepositoryProvider),
);

final affixRepositoryProvider = Provider<AffixRepository>(
  (ref) => ref.watch(driftContentRepositoryProvider),
);

final wordRepositoryProvider = Provider<WordRepository>(
  (ref) => ref.watch(driftContentRepositoryProvider),
);

final wordIndexRepositoryProvider = Provider<WordIndexRepository>(
  (ref) => ref.watch(driftContentRepositoryProvider),
);

final catalogOverviewRepositoryProvider = Provider<CatalogOverviewRepository>(
  (ref) => ref.watch(driftContentRepositoryProvider),
);

/// One study adapter implements both active session and recovery repositories.
final driftStudyRepositoryProvider = Provider<DriftStudyRepository>(
  (ref) => DriftStudyRepository(ref.watch(appDatabaseProvider)),
);

final studyRepositoryProvider = Provider<StudyRepository>(
  (ref) => ref.watch(driftStudyRepositoryProvider),
);

final studySessionRecoveryRepositoryProvider =
    Provider<StudySessionRecoveryRepository>(
      (ref) => ref.watch(driftStudyRepositoryProvider),
    );

final learningStateRepositoryProvider = Provider<LearningStateRepository>(
  (ref) => DriftLearningStateRepository(ref.watch(appDatabaseProvider)),
);

final getCatalogOverviewProvider = Provider<GetCatalogOverview>(
  (ref) => GetCatalogOverview(ref.watch(catalogOverviewRepositoryProvider)),
);

final listRootsProvider = Provider<ListRoots>(
  (ref) => ListRoots(ref.watch(rootRepositoryProvider)),
);

final getRootDetailProvider = Provider<GetRootDetail>(
  (ref) => GetRootDetail(ref.watch(rootRepositoryProvider)),
);

final listAffixesProvider = Provider<ListAffixes>(
  (ref) => ListAffixes(ref.watch(affixRepositoryProvider)),
);

final getAffixDetailProvider = Provider<GetAffixDetail>(
  (ref) => GetAffixDetail(ref.watch(affixRepositoryProvider)),
);

final getWordProvider = Provider<GetWord>(
  (ref) => GetWord(ref.watch(wordRepositoryProvider)),
);

final getWordDetailProvider = Provider<GetWordDetail>(
  (ref) => GetWordDetail(ref.watch(wordRepositoryProvider)),
);

final listWordsProvider = Provider<ListWords>(
  (ref) => ListWords(ref.watch(wordRepositoryProvider)),
);

final listWordsByInitialProvider = Provider<ListWordsByInitial>(
  (ref) => ListWordsByInitial(ref.watch(wordIndexRepositoryProvider)),
);

final listWordInitialLettersProvider = Provider<ListWordInitialLetters>(
  (ref) => ListWordInitialLetters(ref.watch(wordIndexRepositoryProvider)),
);

final getExamplesProvider = Provider<GetExamples>(
  (ref) => GetExamples(ref.watch(wordRepositoryProvider)),
);

final startStudySessionProvider = Provider<StartStudySession>(
  (ref) => StartStudySession(ref.watch(studyRepositoryProvider)),
);

final submitAnswerProvider = Provider<SubmitAnswer>(
  (ref) => SubmitAnswer(ref.watch(studyRepositoryProvider)),
);

final skipItemProvider = Provider<SkipItem>(
  (ref) => SkipItem(ref.watch(studyRepositoryProvider)),
);

final finishSessionProvider = Provider<FinishSession>(
  (ref) => FinishSession(ref.watch(studyRepositoryProvider)),
);

final abandonSessionProvider = Provider<AbandonSession>(
  (ref) => AbandonSession(ref.watch(studyRepositoryProvider)),
);

final findResumableSessionProvider = Provider<FindResumableSession>(
  (ref) =>
      FindResumableSession(ref.watch(studySessionRecoveryRepositoryProvider)),
);

final abandonStaleSessionsProvider = Provider<AbandonStaleSessions>(
  (ref) =>
      AbandonStaleSessions(ref.watch(studySessionRecoveryRepositoryProvider)),
);

final getLearningStateProvider = Provider<GetLearningState>(
  (ref) => GetLearningState(ref.watch(learningStateRepositoryProvider)),
);

// --- v0.2 (ET-09B) Memory Model & Preferences ---

final fsrsEngineAdapterProvider = Provider<FsrsEngineAdapter>(
  (ref) => const DartFsrsEngineAdapter(),
);

final localFsrsOptimizerAdapterProvider = Provider<LocalFsrsOptimizerAdapter>(
  (ref) => FfiLocalFsrsOptimizerAdapter(),
);

final dailyQueuePlannerProvider = Provider<DailyQueuePlanner>(
  (ref) => const DefaultDailyQueuePlanner(),
);

final studyPreferencesRepositoryProvider = Provider<StudyPreferencesRepository>(
  (ref) => DriftStudyPreferencesRepository(ref.watch(appDatabaseProvider)),
);

final reviewRepositoryProvider = Provider<ReviewRepository>(
  (ref) => DriftReviewRepository(
    ref.watch(appDatabaseProvider),
    engine: ref.watch(fsrsEngineAdapterProvider),
    planner: ref.watch(dailyQueuePlannerProvider),
  ),
);

final getDailyStudyPlanProvider = Provider<GetDailyStudyPlan>(
  (ref) => GetDailyStudyPlan(ref.watch(reviewRepositoryProvider)),
);

final submitReviewRatingProvider = Provider<SubmitReviewRating>(
  (ref) => SubmitReviewRating(ref.watch(reviewRepositoryProvider)),
);

final getReviewCardStateProvider = Provider<GetReviewCardState>(
  (ref) => GetReviewCardState(ref.watch(reviewRepositoryProvider)),
);

final getActiveFsrsProfileProvider = Provider<GetActiveFsrsProfile>(
  (ref) => GetActiveFsrsProfile(ref.watch(reviewRepositoryProvider)),
);

final getValidReviewLogCountProvider = Provider<GetValidReviewLogCount>(
  (ref) => GetValidReviewLogCount(ref.watch(reviewRepositoryProvider)),
);

final getStudyPreferencesProvider = Provider<GetStudyPreferences>(
  (ref) => GetStudyPreferences(ref.watch(studyPreferencesRepositoryProvider)),
);

final updateStudyPreferencesProvider = Provider<UpdateStudyPreferences>(
  (ref) =>
      UpdateStudyPreferences(ref.watch(studyPreferencesRepositoryProvider)),
);

// --- v0.2 (ET-09D-2) Local Offline FSRS-6 Optimization & Rollback ---

final fsrsOptimizationRepositoryProvider = Provider<FsrsOptimizationRepository>(
  (ref) => DriftFsrsOptimizationRepository(
    ref.watch(appDatabaseProvider),
    optimizer: ref.watch(localFsrsOptimizerAdapterProvider),
    engine: ref.watch(fsrsEngineAdapterProvider),
  ),
);

final previewFsrsOptimizationProvider = Provider<PreviewFsrsOptimization>(
  (ref) =>
      PreviewFsrsOptimization(ref.watch(fsrsOptimizationRepositoryProvider)),
);

final activateFsrsOptimizationProvider = Provider<ActivateFsrsOptimization>(
  (ref) =>
      ActivateFsrsOptimization(ref.watch(fsrsOptimizationRepositoryProvider)),
);

final rollbackFsrsParametersProvider = Provider<RollbackFsrsParameters>(
  (ref) =>
      RollbackFsrsParameters(ref.watch(fsrsOptimizationRepositoryProvider)),
);

// --- v0.2 (ET-09D-1) Offline Study Progress Backup & Merge Restore ---

/// Exposes the canonical application version string for Settings display and
/// offline backup manifests (single source of truth).
final appVersionProvider = Provider<String>((ref) => etyraAppVersion);

final studyBackupRepositoryProvider = Provider<StudyBackupRepository>(
  (ref) => DriftStudyBackupRepository(
    ref.watch(appDatabaseProvider),
    appVersion: ref.watch(appVersionProvider),
  ),
);

final exportStudyBackupProvider = Provider<ExportStudyBackup>(
  (ref) => ExportStudyBackup(ref.watch(studyBackupRepositoryProvider)),
);

final inspectStudyBackupProvider = Provider<InspectStudyBackup>(
  (ref) => InspectStudyBackup(ref.watch(studyBackupRepositoryProvider)),
);

final importStudyBackupProvider = Provider<ImportStudyBackup>(
  (ref) => ImportStudyBackup(ref.watch(studyBackupRepositoryProvider)),
);

final backupFileGatewayProvider = Provider<BackupFileGateway>(
  (ref) => const MethodChannelBackupFileGateway(),
);

// --- v0.4 (ET-10C) Manual Content Package Management ---

final contentPackageRepositoryProvider = Provider<ContentPackageRepository>(
  (ref) => DriftContentPackageRepository(ref.watch(appDatabaseProvider)),
);

final listInstalledContentPackagesProvider =
    Provider<ListInstalledContentPackages>(
      (ref) => ListInstalledContentPackages(
        ref.watch(contentPackageRepositoryProvider),
      ),
    );

final inspectContentPackageProvider = Provider<InspectContentPackage>(
  (ref) => InspectContentPackage(ref.watch(contentPackageRepositoryProvider)),
);

final importContentPackageProvider = Provider<ImportContentPackage>(
  (ref) => ImportContentPackage(ref.watch(contentPackageRepositoryProvider)),
);

final contentPackageFileGatewayProvider = Provider<ContentPackageFileGateway>(
  (ref) => const MethodChannelContentPackageFileGateway(),
);

// --- v0.4 (ET-11) Review Statistics & Leech Recall ---

final reviewStatsRepositoryProvider = Provider<ReviewStatsRepository>(
  (ref) => DriftReviewStatsRepository(ref.watch(appDatabaseProvider)),
);

final getReviewStatsProvider = Provider<GetReviewStats>(
  (ref) => GetReviewStats(ref.watch(reviewStatsRepositoryProvider)),
);

// --- v0.4 (ET-13) Local Daily Gentle Review Reminder ---

final dailyReminderGatewayProvider = Provider<DailyReminderGateway>(
  (ref) => const MethodChannelDailyReminderGateway(),
);

// --- v0.4 (ET-12) Native Offline English Pronunciation ---

final pronunciationGatewayProvider = Provider<PronunciationGateway>(
  (ref) => const MethodChannelPronunciationGateway(),
);

/// Monotonic in-memory revision signal bumped whenever study progress, review
/// logs, preferences, or backup imports mutate local learning data so mounted
/// tabs (Tab 0 / Tab 3) refresh cleanly without recreating routes.
final class StudyDataRevisionNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state++;
}

final studyDataRevisionProvider =
    NotifierProvider<StudyDataRevisionNotifier, int>(
      StudyDataRevisionNotifier.new,
    );
