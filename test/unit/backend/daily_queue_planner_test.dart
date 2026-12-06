import 'package:etyra/features/review/domain/daily_queue_planner.dart';
import 'package:etyra/features/review/domain/review_models.dart';
import 'package:etyra/features/shared/domain/content_types.dart';
import 'package:flutter_test/flutter_test.dart';

FsrsCardState _newState() => FsrsCardState(
  state: FsrsMemoryState.newCard,
  reps: 0,
  lapses: 0,
  consecutiveLapses: 0,
  consecutiveGoodAfterLeech: 0,
  isLeech: false,
);

FsrsCardState _reviewState({
  required DateTime dueAtUtc,
  double stability = 10.0,
  double difficulty = 5.0,
  int reps = 3,
  int lapses = 0,
  bool isLeech = false,
  String? buriedUntilDay,
}) => FsrsCardState(
  state: FsrsMemoryState.review,
  stability: stability,
  difficulty: difficulty,
  reps: reps,
  lapses: lapses,
  scheduledDays: 10,
  dueAtUtc: dueAtUtc,
  lastReviewAtUtc: dueAtUtc.subtract(const Duration(days: 10)),
  consecutiveLapses: isLeech ? 2 : 0,
  consecutiveGoodAfterLeech: 0,
  isLeech: isLeech,
  buriedUntilDay: buriedUntilDay,
);

void main() {
  const planner = DefaultDailyQueuePlanner();
  final now = DateTime.utc(2026, 12, 5, 10, 0);
  const today = '2026-12-05';
  const tomorrow = '2026-12-06';

  test('Priority 1: leech word with verified root inserts leechRootAnchorRecall first; rootless leech fabricates nothing', () {
    final plan = planner.buildPlan(
      DailyPlanInput(
        asOfUtc: now,
        learningDay: today,
        preferences: StudyPreferences.defaults,
        roots: [
          DailyPlanCandidateRoot(
            rootId: 'root-port',
            state: _reviewState(dueAtUtc: now.add(const Duration(days: 5))),
            isAnchored: true,
            retrievability: 0.95,
          ),
        ],
        words: [
          DailyPlanCandidateWord(
            wordId: 'word-export',
            normalizedWord: 'export',
            state: _reviewState(dueAtUtc: now, isLeech: true, lapses: 4),
            verifiedRootIds: ['root-port'],
            retrievability: 0.70,
          ),
          DailyPlanCandidateWord(
            wordId: 'word-orphan',
            normalizedWord: 'orphan',
            state: _reviewState(dueAtUtc: now, isLeech: true, lapses: 4),
            verifiedRootIds: const [],
            retrievability: 0.72,
          ),
        ],
      ),
    );

    expect(plan.items.first.contentType, ContentType.root);
    expect(plan.items.first.contentId, 'root-port');
    expect(plan.items.first.reason, PlannedCardReason.leechRootAnchorRecall);
    expect(
      plan.items
          .where((i) => i.reason == PlannedCardReason.leechRootAnchorRecall)
          .length,
      1,
    );

    // Suppress duplicate leech root recall if the root was already reviewed today.
    final planAfterRootReview = planner.buildPlan(
      DailyPlanInput(
        asOfUtc: now,
        learningDay: today,
        preferences: StudyPreferences.defaults,
        reviewedRootIdsToday: const ['root-port'],
        roots: [
          DailyPlanCandidateRoot(
            rootId: 'root-port',
            state: _reviewState(dueAtUtc: now.add(const Duration(days: 5))),
            isAnchored: true,
          ),
        ],
        words: [
          DailyPlanCandidateWord(
            wordId: 'word-export',
            normalizedWord: 'export',
            state: _reviewState(dueAtUtc: now, isLeech: true, lapses: 4),
            verifiedRootIds: ['root-port'],
            retrievability: 0.70,
          ),
        ],
      ),
    );
    expect(
      planAfterRootReview.items.where(
        (i) => i.reason == PlannedCardReason.leechRootAnchorRecall,
      ),
      isEmpty,
    );
  });

  test('Priority 2: backlog triggers backlogRecoveryRecommended, salvages closest-to-target R first, and supports pausing new words', () {
    const prefs = StudyPreferences(
      dailyNewLimit: 5,
      dailyReviewSoftCap: 20,
      desiredRetention: 0.90,
      siblingBuryingEnabled: false,
    );
    final dueWords = [
      // 1 severely decayed ancient card (R = 0.15)
      DailyPlanCandidateWord(
        wordId: 'w-ancient',
        normalizedWord: 'ancient',
        state: _reviewState(dueAtUtc: now.subtract(const Duration(days: 60))),
        retrievability: 0.15,
      ),
      // 20 recoverable cards (R around 0.85..0.89, close to 0.90)
      for (var i = 0; i < 20; i++)
        DailyPlanCandidateWord(
          wordId: 'w-rec-${i.toString().padLeft(2, '0')}',
          normalizedWord: 'rec${i.toString().padLeft(2, '0')}',
          state: _reviewState(dueAtUtc: now.subtract(Duration(hours: i + 1))),
          retrievability: 0.89 - i * 0.002,
        ),
      // 3 new words
      for (var i = 0; i < 3; i++)
        DailyPlanCandidateWord(
          wordId: 'w-new-$i',
          normalizedWord: 'new$i',
          state: _newState(),
        ),
    ];

    final plan = planner.buildPlan(
      DailyPlanInput(
        asOfUtc: now,
        learningDay: today,
        preferences: prefs,
        words: dueWords,
        pauseNewWordsForCatchUp: true,
      ),
    );

    expect(plan.totalDueCount, 21);
    expect(plan.plannedReviewCount, 20);
    expect(plan.backlogRecoveryRecommended, isTrue);
    expect(plan.plannedNewCount, 0);
    // Recoverable cards win over severely decayed `w-ancient`.
    expect(plan.items.map((i) => i.contentId), isNot(contains('w-ancient')));
    expect(plan.items.first.contentId, 'w-rec-00');
  });

  test('Priority 3: anchored root unlocks 2-4 family words, introduces <=2 new roots, then fills unanchored new words', () {
    const prefs = StudyPreferences(dailyNewLimit: 10);
    final plan = planner.buildPlan(
      DailyPlanInput(
        asOfUtc: now,
        learningDay: today,
        preferences: prefs,
        roots: [
          // Already anchored root with 5 unlearned words -> should cap family at 4!
          DailyPlanCandidateRoot(
            rootId: 'root-a',
            state: _reviewState(dueAtUtc: now.add(const Duration(days: 4))),
            isAnchored: true,
          ),
          // Unlearned root with 3 derived words -> introduced as newRootAnchor + 3 words.
          DailyPlanCandidateRoot(
            rootId: 'root-b',
            state: _newState(),
            isAnchored: false,
          ),
          // Second unlearned root with 2 derived words -> introduced + 2 words.
          DailyPlanCandidateRoot(
            rootId: 'root-c',
            state: _newState(),
            isAnchored: false,
          ),
          // Third unlearned root -> must NOT be introduced (maxNewRootsPerDay == 2).
          DailyPlanCandidateRoot(
            rootId: 'root-d',
            state: _newState(),
            isAnchored: false,
          ),
        ],
        words: [
          for (var i = 1; i <= 5; i++)
            DailyPlanCandidateWord(
              wordId: 'a-$i',
              normalizedWord: 'alpha$i',
              state: _newState(),
              verifiedRootIds: ['root-a'],
            ),
          for (var i = 1; i <= 3; i++)
            DailyPlanCandidateWord(
              wordId: 'b-$i',
              normalizedWord: 'beta$i',
              state: _newState(),
              verifiedRootIds: ['root-b'],
            ),
          for (var i = 1; i <= 2; i++)
            DailyPlanCandidateWord(
              wordId: 'c-$i',
              normalizedWord: 'charlie$i',
              state: _newState(),
              verifiedRootIds: ['root-c'],
            ),
          DailyPlanCandidateWord(
            wordId: 'd-1',
            normalizedWord: 'delta1',
            state: _newState(),
            verifiedRootIds: ['root-d'],
          ),
          DailyPlanCandidateWord(
            wordId: 'u-1',
            normalizedWord: 'unique1',
            state: _newState(),
            verifiedRootIds: const [],
          ),
        ],
      ),
    );

    final anchoredA = plan.items
        .where(
          (i) =>
              i.reason == PlannedCardReason.anchoredNewWord &&
              i.anchorRootId == 'root-a',
        )
        .toList();
    expect(anchoredA, hasLength(4)); // Family grouped and capped at 4.

    final newRoots = plan.items
        .where((i) => i.reason == PlannedCardReason.newRootAnchor)
        .map((i) => i.contentId)
        .toList();
    expect(newRoots, ['root-b', 'root-c']); // Max 2 new roots, root-d excluded.

    // Remaining 1 new-word slot after 4 (a) + 3 (b) + 2 (c) = 9 -> filled by u-1.
    final unanchored = plan.items
        .where((i) => i.reason == PlannedCardReason.unanchoredNewWord)
        .map((i) => i.contentId)
        .toList();
    expect(unanchored, ['u-1']);
    expect(
      plan.buriedSiblingCount,
      0,
    ); // Initial-learning family words never bury.
  });

  test('Sibling burying defers non-urgent due siblings to tomorrow, spares urgent ones, and unburies on next day', () {
    final words = [
      DailyPlanCandidateWord(
        wordId: 'w-export',
        normalizedWord: 'export',
        state: _reviewState(dueAtUtc: now.subtract(const Duration(hours: 2))),
        verifiedRootIds: ['root-port'],
        retrievability: 0.85,
      ),
      DailyPlanCandidateWord(
        wordId: 'w-import',
        normalizedWord: 'import',
        state: _reviewState(dueAtUtc: now.subtract(const Duration(hours: 1))),
        verifiedRootIds: ['root-port'],
        retrievability: 0.88,
      ),
      DailyPlanCandidateWord(
        wordId: 'w-urgent',
        normalizedWord: 'transport',
        state: _reviewState(dueAtUtc: now.subtract(const Duration(days: 15))),
        verifiedRootIds: ['root-port'],
        retrievability: 0.30, // Urgent (< 0.50), must NOT be buried.
      ),
      DailyPlanCandidateWord(
        wordId: 'w-already-buried',
        normalizedWord: 'report',
        state: _reviewState(dueAtUtc: now, buriedUntilDay: tomorrow),
        verifiedRootIds: ['root-port'],
        retrievability: 0.84,
      ),
    ];

    final planToday = planner.buildPlan(
      DailyPlanInput(
        asOfUtc: now,
        learningDay: today,
        preferences: StudyPreferences.defaults,
        words: words,
      ),
    );
    expect(planToday.buriedSiblingCount, 2); // w-already-buried + w-import
    expect(
      planToday.items.map((i) => i.contentId).toList(),
      containsAll(['w-urgent', 'w-export']),
    );
    expect(
      planToday.items.map((i) => i.contentId),
      isNot(contains('w-import')),
    );
    expect(
      planToday.items.map((i) => i.contentId),
      isNot(contains('w-already-buried')),
    );

    // Next learning day (2026-12-06): w-already-buried is no longer pre-buried.
    final planTomorrowDisabledBury = planner.buildPlan(
      DailyPlanInput(
        asOfUtc: now.add(const Duration(days: 1)),
        learningDay: tomorrow,
        preferences: StudyPreferences.defaults.copyWith(
          siblingBuryingEnabled: false,
        ),
        words: words,
      ),
    );
    expect(planTomorrowDisabledBury.buriedSiblingCount, 0);
    expect(planTomorrowDisabledBury.items, hasLength(4));
  });
}
