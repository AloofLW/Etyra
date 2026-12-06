import 'package:drift/drift.dart' show Variable;
import 'package:drift/native.dart';
import 'package:etyra/database/app_database.dart';
import 'package:etyra/features/content_import/data/seed_importer.dart';
import 'package:etyra/features/content_import/data/seed_package.dart';
import 'package:etyra/features/review/application/review_use_cases.dart';
import 'package:etyra/features/review/data/drift_review_repository.dart';
import 'package:etyra/features/review/data/drift_study_preferences_repository.dart';
import 'package:etyra/features/review/domain/review_models.dart';
import 'package:etyra/features/roots/domain/root.dart';
import 'package:etyra/features/shared/domain/content_types.dart';
import 'package:etyra/features/shared/domain/result.dart';
import 'package:etyra/features/shared/domain/source_ref.dart';
import 'package:etyra/features/study/data/drift_learning_state_repository.dart';
import 'package:etyra/features/study/domain/study_models.dart';
import 'package:etyra/features/words/domain/word.dart';
import 'package:flutter_test/flutter_test.dart';

T _value<T>(Result<T> result) {
  expect(result, isA<Success<T>>());
  return (result as Success<T>).value;
}

void main() {
  late AppDatabase db;
  late DriftStudyPreferencesRepository prefsRepo;
  late DriftReviewRepository reviewRepo;
  var now = DateTime.utc(2026, 12, 5, 10, 0); // 18:00 +08:00 -> day 2026-12-05
  const tz = Duration(hours: 8);

  Future<void> seedCatalog() async {
    await db.customStatement(
      "INSERT INTO roots VALUES ('root-port', 'port', 'port', 'la', 'carry', NULL, 'verified', '[]', 0, 0)",
    );
    await db.customStatement(
      "INSERT INTO words VALUES "
      "('w-export', 'export', 'export', 'v.', 'carry out', '出口', NULL, '[]'),"
      "('w-import', 'import', 'import', 'v.', 'carry in', '进口', NULL, '[]'),"
      "('w-solo', 'solo', 'solo', 'n.', 'alone', '独奏', NULL, '[]')",
    );
    await db.customStatement(
      "INSERT INTO word_components VALUES "
      "('w-export', 'root', 'root-port', 'root', 0.9, '[]'),"
      "('w-import', 'root', 'root-port', 'root', 0.9, '[]')",
    );
  }

  setUp(() async {
    now = DateTime.utc(2026, 12, 5, 10, 0);
    db = AppDatabase(NativeDatabase.memory());
    prefsRepo = DriftStudyPreferencesRepository(db, clock: () => now);
    reviewRepo = DriftReviewRepository(db, clock: () => now);
    await seedCatalog();
  });

  tearDown(() async => db.close());

  group('StudyPreferences use cases', () {
    test('reads defaults, persists valid updates, rejects out-of-range values, ignores future keys', () async {
      final getPrefs = GetStudyPreferences(prefsRepo);
      final updatePrefs = UpdateStudyPreferences(prefsRepo);

      expect(_value(await getPrefs()), StudyPreferences.defaults);

      const updated = StudyPreferences(
        dailyNewLimit: 25,
        dailyReviewSoftCap: 150,
        desiredRetention: 0.88,
        ratingMode: ReviewRatingMode.twoKey,
        siblingBuryingEnabled: false,
        learningDayStartHour: 5,
      );
      expect(_value(await updatePrefs(updated)), updated);
      expect(_value(await getPrefs()), updated);

      // Out-of-range values rejected before write.
      final bad = await updatePrefs(updated.copyWith(desiredRetention: 0.99));
      expect(bad, isA<Failure<StudyPreferences>>());
      expect(
        (bad as Failure<StudyPreferences>).error.kind,
        FailureKind.validation,
      );
      expect(_value(await getPrefs()), updated);

      // Unknown future key preserved without breaking read.
      await db.customStatement(
        "INSERT INTO study_preferences VALUES ('future_flag', 'on', 'string', 0)",
      );
      expect(_value(await getPrefs()), updated);
    });
  });

  group('DriftReviewRepository & application use cases', () {
    test('initializes default fsrs-6 profile and reflects updated desiredRetention', () async {
      final getProfile = GetActiveFsrsProfile(reviewRepo);
      final updatePrefs = UpdateStudyPreferences(prefsRepo);

      final initial = _value(await getProfile());
      expect(initial.profileId, 'fsrs-6-default');
      expect(initial.weights, hasLength(21));
      expect(initial.desiredRetention, 0.90);
      expect(initial.isDefault, isTrue);

      _value(
        await updatePrefs(
          StudyPreferences.defaults.copyWith(desiredRetention: 0.87),
        ),
      );
      final updated = _value(await getProfile());
      expect(updated.desiredRetention, 0.87);
      expect(updated.weights, initial.weights);
    });

    test('v1 learned record transitions smoothly to v0.2 FSRS without resetting study_count or downgrading stage', () async {
      await db.customStatement(
        "INSERT INTO learning_states (content_type, content_id, stage, last_studied_at, study_count) "
        "VALUES ('word', 'w-solo', 'learned', 1700000000000, 3)",
      );

      final getCard = GetReviewCardState(reviewRepo);
      final submit = SubmitReviewRating(reviewRepo);

      // Before v0.2 review, card state starts cleanly as newCard (no fake stability).
      final before = _value(await getCard(ContentType.word, 'w-solo'));
      expect(before.state, FsrsMemoryState.newCard);
      expect(before.stability, isNull);

      final res = _value(
        await submit(
          ReviewSubmissionInput(
            contentType: ContentType.word,
            contentId: 'w-solo',
            rating: FsrsRating.again,
            usedHint: true,
            responseMilliseconds: 1200,
            localUtcOffset: tz,
          ),
        ),
      );
      expect(res.updatedState.state, FsrsMemoryState.learning);
      expect(res.updatedState.stability, isNotNull);
      expect(res.learningDay, '2026-12-05');

      // v1 LearningStateRepository still sees stage == learned & studyCount == 4.
      final v1State = _value(
        await DriftLearningStateRepository(db)
            .getState(ContentType.word, 'w-solo'),
      );
      expect(v1State.stage, LearningStage.learned);
      expect(v1State.studyCount, 4);
      expect(_value(await GetValidReviewLogCount(reviewRepo)()), 1);
    });

    test('cross-day sibling review buries non-urgent due sibling without altering sibling FSRS parameters', () async {
      final submit = SubmitReviewRating(reviewRepo);
      final getCard = GetReviewCardState(reviewRepo);

      // Graduate both w-export and w-import into review stage via easy.
      _value(
        await submit(
          ReviewSubmissionInput(
            contentType: ContentType.word,
            contentId: 'w-export',
            rating: FsrsRating.easy,
            localUtcOffset: tz,
          ),
        ),
      );
      final importGraduated = _value(
        await submit(
          ReviewSubmissionInput(
            contentType: ContentType.word,
            contentId: 'w-import',
            rating: FsrsRating.easy,
            localUtcOffset: tz,
          ),
        ),
      );
      // Initial learning must NOT bury siblings!
      expect(importGraduated.buriedSiblingWordIds, isEmpty);

      final importBefore = _value(await getCard(ContentType.word, 'w-import'));

      // Advance clock so both review-stage siblings are due (recoverable R ~ 0.90).
      now = importBefore.dueAtUtc!.add(const Duration(minutes: 5));
      final reviewExport = _value(
        await submit(
          ReviewSubmissionInput(
            contentType: ContentType.word,
            contentId: 'w-export',
            rating: FsrsRating.good,
            localUtcOffset: tz,
          ),
        ),
      );
      expect(reviewExport.buriedSiblingWordIds, ['w-import']);

      // Verify w-import got buriedUntilDay == nextLearningDay while FSRS state is untouched!
      final importAfter = _value(await getCard(ContentType.word, 'w-import'));
      expect(
        importAfter.buriedUntilDay,
        nextLearningDay(reviewExport.learningDay),
      );
      expect(importAfter.stability, importBefore.stability);
      expect(importAfter.difficulty, importBefore.difficulty);
      expect(importAfter.dueAtUtc, importBefore.dueAtUtc);
      expect(importAfter.reps, importBefore.reps);

      // Daily plan on the same day defers w-import and reports buriedSiblingCount == 1.
      final plan = _value(
        await GetDailyStudyPlan(reviewRepo)(asOfUtc: now, localUtcOffset: tz),
      );
      expect(plan.buriedSiblingCount, 1);
      expect(plan.items.map((i) => i.contentId), isNot(contains('w-import')));
    });

    test('leech word triggers verified anchor root recall on next daily plan', () async {
      final submit = SubmitReviewRating(reviewRepo);

      // Graduate w-export to review.
      var res = _value(
        await submit(
          ReviewSubmissionInput(
            contentType: ContentType.word,
            contentId: 'w-export',
            rating: FsrsRating.easy,
            localUtcOffset: tz,
          ),
        ),
      );
      // 1st cross-day lapse.
      now = res.updatedState.dueAtUtc!;
      res = _value(
        await submit(
          ReviewSubmissionInput(
            contentType: ContentType.word,
            contentId: 'w-export',
            rating: FsrsRating.again,
            localUtcOffset: tz,
          ),
        ),
      );
      expect(res.triggeredAnchorRootId, isNull);

      // Re-graduate in-session.
      now = res.updatedState.dueAtUtc!;
      res = _value(
        await submit(
          ReviewSubmissionInput(
            contentType: ContentType.word,
            contentId: 'w-export',
            rating: FsrsRating.good,
            localUtcOffset: tz,
          ),
        ),
      );

      // 2nd consecutive cross-day lapse -> becomes leech & triggers root-port!
      now = res.updatedState.dueAtUtc!;
      res = _value(
        await submit(
          ReviewSubmissionInput(
            contentType: ContentType.word,
            contentId: 'w-export',
            rating: FsrsRating.again,
            localUtcOffset: tz,
          ),
        ),
      );
      expect(res.updatedState.isLeech, isTrue);
      expect(res.triggeredAnchorRootId, 'root-port');

      final plan = _value(
        await GetDailyStudyPlan(reviewRepo)(asOfUtc: now, localUtcOffset: tz),
      );
      expect(plan.items.first.contentType, ContentType.root);
      expect(plan.items.first.contentId, 'root-port');
      expect(plan.items.first.reason, PlannedCardReason.leechRootAnchorRecall);
    });

    test(
      'storage failure rolls back review_logs and learning_states atomically',
      () async {
        await db.customStatement(
          "CREATE TRIGGER fail_ls BEFORE INSERT ON learning_states BEGIN SELECT RAISE(ABORT, 'test fail'); END",
        );
        final result = await SubmitReviewRating(reviewRepo)(
          ReviewSubmissionInput(
            contentType: ContentType.word,
            contentId: 'w-solo',
            rating: FsrsRating.good,
            localUtcOffset: tz,
          ),
        );
        expect(result, isA<Failure<ReviewSubmissionResult>>());
        expect(
          (result as Failure<ReviewSubmissionResult>).error.kind,
          FailureKind.storage,
        );
        expect(_value(await GetValidReviewLogCount(reviewRepo)()), 0);
        final lsCount = await db
            .customSelect('SELECT COUNT(*) AS n FROM learning_states')
            .getSingle();
        expect(lsCount.read<int>('n'), 0);
      },
    );

    test('SeedImporter never modifies review_logs, learning_states, profiles, or study_preferences', () async {
      _value(
        await UpdateStudyPreferences(prefsRepo)(
          StudyPreferences.defaults.copyWith(dailyNewLimit: 20),
        ),
      );
      _value(
        await SubmitReviewRating(reviewRepo)(
          ReviewSubmissionInput(
            contentType: ContentType.word,
            contentId: 'w-solo',
            rating: FsrsRating.good,
            localUtcOffset: tz,
          ),
        ),
      );

      Future<List<Map<String, Object?>>> snapshot(String table) async =>
          (await db.customSelect('SELECT * FROM $table').get())
              .map((r) => r.data)
              .toList();

      final lsBefore = await snapshot('learning_states');
      final logsBefore = await snapshot('review_logs');
      final profilesBefore = await snapshot('fsrs_parameter_profiles');
      final prefsBefore = await snapshot('study_preferences');

      final source = SourceRef(
        id: 'src-cc0',
        title: 'TEST_ONLY',
        url: 'https://example.invalid/cc0',
        licenseName: 'CC0 1.0',
      );
      final seedResult = await SeedImporter(db, clock: () => now).importPackage(
        SeedPackage(
          packageId: 'test-v2-isolation',
          version: 1,
          reviewedBy: 'tester',
          reviewReference: 'TEST_REF',
          reviewedAt: now,
          approvedForRedistribution: true,
          roots: [
            Root(
              id: 'root-new',
              lemma: 'duc',
              displayForm: 'duc',
              language: 'la',
              meaning: 'lead',
              verificationStatus: VerificationStatus.verified,
              sources: [source],
            ),
          ],
          words: [
            Word(
              id: 'w-new',
              word: 'produce',
              normalizedWord: 'produce',
              definition: 'make',
              translation: '生产',
              sources: [source],
            ),
          ],
        ),
      );
      expect(seedResult, isA<Success<SeedImportReceipt>>());

      expect(await snapshot('learning_states'), lsBefore);
      expect(await snapshot('review_logs'), logsBefore);
      expect(await snapshot('fsrs_parameter_profiles'), profilesBefore);
      expect(await snapshot('study_preferences'), prefsBefore);

      // Missing content returns NotFound cleanly.
      final missing = await reviewRepo.getCardState(
        ContentType.word,
        'does-not-exist',
      );
      expect(missing, isA<Failure<FsrsCardState>>());
      expect(
        (missing as Failure<FsrsCardState>).error.kind,
        FailureKind.notFound,
      );

      // Invalid negative responseMs returns Validation cleanly.
      final invalid = await SubmitReviewRating(reviewRepo)(
        ReviewSubmissionInput(
          contentType: ContentType.word,
          contentId: 'w-solo',
          rating: FsrsRating.good,
          responseMilliseconds: -5,
        ),
      );
      expect(invalid, isA<Failure<ReviewSubmissionResult>>());
      expect(
        (invalid as Failure<ReviewSubmissionResult>).error.kind,
        FailureKind.validation,
      );
      expect(
        (await db
                .customSelect(
                  'SELECT COUNT(*) AS n FROM review_logs WHERE content_id = ?',
                  variables: [Variable<String>('w-solo')],
                )
                .getSingle())
            .read<int>('n'),
        1,
      );
    });
  });
}
