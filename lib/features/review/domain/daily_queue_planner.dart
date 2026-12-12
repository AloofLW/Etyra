import 'dart:math' as math;

import '../../shared/domain/content_types.dart';
import 'review_models.dart';

final class DailyPlanCandidateRoot {
  const DailyPlanCandidateRoot({
    required this.rootId,
    required this.state,
    required this.isAnchored,
    this.retrievability,
  });

  final String rootId;
  final FsrsCardState state;

  /// True once the root has completed its first valid recall (at least one
  /// `good`/`easy` review or v1 `learned` status).
  final bool isAnchored;
  final double? retrievability;
}

final class DailyPlanCandidateWord {
  DailyPlanCandidateWord({
    required this.wordId,
    required this.normalizedWord,
    required this.state,
    Iterable<String> verifiedRootIds = const [],
    this.retrievability,
  }) : verifiedRootIds = verifiedRootIds.isEmpty
           ? const []
           : List.unmodifiable(verifiedRootIds);

  final String wordId;
  final String normalizedWord;
  final FsrsCardState state;

  /// Only explicitly stored `WordComponent(root)` IDs. Never inferred.
  final List<String> verifiedRootIds;
  final double? retrievability;
}

final class DailyPlanInput {
  DailyPlanInput({
    required DateTime asOfUtc,
    required this.learningDay,
    required this.preferences,
    Iterable<DailyPlanCandidateRoot> roots = const [],
    Iterable<DailyPlanCandidateWord> words = const [],
    Iterable<String> reviewedRootIdsToday = const [],
    Iterable<String> reviewedWordRootIdsToday = const [],
    this.newWordsStudiedToday = 0,
    this.reviewsCompletedToday = 0,
    this.pauseNewWordsForCatchUp = false,
  }) : asOfUtc = asOfUtc.toUtc(),
       roots = List.unmodifiable(roots),
       words = List.unmodifiable(words),
       reviewedRootIdsToday = Set.unmodifiable(reviewedRootIdsToday),
       reviewedWordRootIdsToday = Set.unmodifiable(reviewedWordRootIdsToday);

  final DateTime asOfUtc;
  final String learningDay;
  final StudyPreferences preferences;
  final List<DailyPlanCandidateRoot> roots;
  final List<DailyPlanCandidateWord> words;

  /// Roots already reviewed during [learningDay]; suppresses duplicate leech
  /// anchor recall cards on the same learning day.
  final Set<String> reviewedRootIdsToday;

  /// Verified root IDs belonging to review-stage words already reviewed during
  /// [learningDay]; used for sibling burying of non-urgent due siblings.
  final Set<String> reviewedWordRootIdsToday;

  final int newWordsStudiedToday;
  final int reviewsCompletedToday;
  final bool pauseNewWordsForCatchUp;
}

abstract interface class DailyQueuePlanner {
  DailyStudyPlan buildPlan(DailyPlanInput input);
}

/// Deterministic, pure-domain implementation of the frozen ADR-030 /
/// `docs/CONTRACTS_V0_2.md` §4 daily queue assembly rules.
final class DefaultDailyQueuePlanner implements DailyQueuePlanner {
  const DefaultDailyQueuePlanner({
    this.minFamilyGroupSize = 2,
    this.maxFamilyGroupSize = 4,
    this.maxNewRootsPerDay = 2,
    this.urgentRetrievabilityThreshold = 0.50,
  });

  final int minFamilyGroupSize;
  final int maxFamilyGroupSize;
  final int maxNewRootsPerDay;
  final double urgentRetrievabilityThreshold;

  @override
  DailyStudyPlan buildPlan(DailyPlanInput input) {
    final rootsById = {for (final r in input.roots) r.rootId: r};
    final anchoredRootIds = {
      for (final r in input.roots)
        if (r.isAnchored) r.rootId,
    };

    final items = <PlannedStudyItem>[];
    final scheduledRoots = <String>{};
    final scheduledWords = <String>{};

    // ------------------------------------------------------------------
    // Priority 1: Leech -> Verified Root Anchor Recall
    // ------------------------------------------------------------------
    final leechRecallRoots = <String>{};
    for (final word in input.words) {
      if (!word.state.isLeech) continue;
      for (final rootId in word.verifiedRootIds) {
        if (rootsById.containsKey(rootId) &&
            !input.reviewedRootIdsToday.contains(rootId)) {
          leechRecallRoots.add(rootId);
        }
      }
    }
    final sortedLeechRoots = leechRecallRoots.toList()..sort();
    for (final rootId in sortedLeechRoots) {
      final root = rootsById[rootId]!;
      scheduledRoots.add(rootId);
      items.add(
        PlannedStudyItem(
          contentType: ContentType.root,
          contentId: rootId,
          reason: PlannedCardReason.leechRootAnchorRecall,
          anchorRootId: rootId,
          retrievability: root.retrievability,
        ),
      );
    }

    // ------------------------------------------------------------------
    // Priority 2: Due Reviews + Sibling Burying + Backlog Rescue
    // ------------------------------------------------------------------
    var buriedSiblingCount = 0;
    final dueCandidates = <_DueCandidate>[];

    for (final root in input.roots) {
      if (scheduledRoots.contains(root.rootId)) continue;
      if (!_isDue(root.state, input.asOfUtc)) continue;
      dueCandidates.add(
        _DueCandidate(
          contentType: ContentType.root,
          contentId: root.rootId,
          state: root.state,
          verifiedRootIds: const [],
          retrievability: root.retrievability,
          isUrgent: _isUrgentState(root.state, root.retrievability),
        ),
      );
    }

    for (final word in input.words) {
      if (!_isDue(word.state, input.asOfUtc)) continue;
      final urgent = _isUrgentState(word.state, word.retrievability);
      if (input.preferences.siblingBuryingEnabled &&
          !urgent &&
          _isBuriedForDay(word.state, input.learningDay)) {
        buriedSiblingCount++;
        continue;
      }
      dueCandidates.add(
        _DueCandidate(
          contentType: ContentType.word,
          contentId: word.wordId,
          state: word.state,
          verifiedRootIds: word.verifiedRootIds,
          retrievability: word.retrievability,
          isUrgent: urgent,
        ),
      );
    }

    // First determine eligible due candidates after sibling burying, ordering
    // by rescue priority when backlog exceeds soft cap.
    final rawDueCount = dueCandidates.length;
    final isBacklogPreliminary =
        rawDueCount > input.preferences.dailyReviewSoftCap;
    dueCandidates.sort(
      (a, b) => _compareDueCandidates(
        a,
        b,
        targetRetention: input.preferences.desiredRetention,
        rescueMode: isBacklogPreliminary,
      ),
    );

    final claimedSiblingRoots = <String>{...input.reviewedWordRootIdsToday};
    final eligibleDue = <_DueCandidate>[];
    for (final candidate in dueCandidates) {
      if (candidate.contentType == ContentType.word &&
          input.preferences.siblingBuryingEnabled &&
          !candidate.isUrgent &&
          candidate.verifiedRootIds.isNotEmpty) {
        final conflicts = candidate.verifiedRootIds.any(
          claimedSiblingRoots.contains,
        );
        if (conflicts) {
          buriedSiblingCount++;
          continue;
        }
        claimedSiblingRoots.addAll(candidate.verifiedRootIds);
      }
      eligibleDue.add(candidate);
    }

    final totalDueCount = eligibleDue.length;
    final backlogRecoveryRecommended =
        totalDueCount > input.preferences.dailyReviewSoftCap;

    // Re-sort if backlog status changed after sibling burying.
    if (backlogRecoveryRecommended != isBacklogPreliminary) {
      eligibleDue.sort(
        (a, b) => _compareDueCandidates(
          a,
          b,
          targetRetention: input.preferences.desiredRetention,
          rescueMode: backlogRecoveryRecommended,
        ),
      );
    }

    final remainingReviewCap = math.max(
      0,
      input.preferences.dailyReviewSoftCap - input.reviewsCompletedToday,
    );
    final plannedDue = eligibleDue.take(remainingReviewCap).toList();
    for (final due in plannedDue) {
      if (due.contentType == ContentType.root) {
        scheduledRoots.add(due.contentId);
      } else {
        scheduledWords.add(due.contentId);
      }
      items.add(
        PlannedStudyItem(
          contentType: due.contentType,
          contentId: due.contentId,
          reason: PlannedCardReason.dueReview,
          anchorRootId: due.verifiedRootIds.isEmpty
              ? null
              : due.verifiedRootIds.first,
          retrievability: due.retrievability,
        ),
      );
    }
    final plannedReviewCount = plannedDue.length;

    // ------------------------------------------------------------------
    // Priority 3: New Cards (Anchored Families -> New Root Anchors -> Unanchored)
    // Note: Initial-learning family words do NOT trigger sibling burying.
    // ------------------------------------------------------------------
    var plannedNewCount = 0;
    if (!input.pauseNewWordsForCatchUp) {
      var remainingNewWords = math.max(
        0,
        input.preferences.dailyNewLimit - input.newWordsStudiedToday,
      );

      final newWords = <DailyPlanCandidateWord>[];
      var isAlreadySorted = true;
      DailyPlanCandidateWord? previousWord;
      for (final w in input.words) {
        if (w.state.state != FsrsMemoryState.newCard ||
            scheduledWords.contains(w.wordId)) {
          continue;
        }
        if (isAlreadySorted && previousWord != null) {
          final byWord = previousWord.normalizedWord.compareTo(
            w.normalizedWord,
          );
          if (byWord > 0 ||
              (byWord == 0 && previousWord.wordId.compareTo(w.wordId) > 0)) {
            isAlreadySorted = false;
          }
        }
        previousWord = w;
        newWords.add(w);
      }
      if (!isAlreadySorted) {
        newWords.sort((a, b) {
          final byWord = a.normalizedWord.compareTo(b.normalizedWord);
          return byWord != 0 ? byWord : a.wordId.compareTo(b.wordId);
        });
      }

      // 3a. Anchored new words grouped by verified anchored root (2-4 per family).
      final anchoredFamilies = <String, List<DailyPlanCandidateWord>>{};
      for (final word in newWords) {
        final anchoredRoots =
            word.verifiedRootIds.where(anchoredRootIds.contains).toList()
              ..sort();
        if (anchoredRoots.isEmpty) continue;
        anchoredFamilies.putIfAbsent(anchoredRoots.first, () => []).add(word);
      }

      // Prefer families with >= minFamilyGroupSize (2) first, then singletons.
      final orderedAnchoredRootIds = anchoredFamilies.keys.toList()
        ..sort((a, b) {
          final aGrouped = anchoredFamilies[a]!.length >= minFamilyGroupSize;
          final bGrouped = anchoredFamilies[b]!.length >= minFamilyGroupSize;
          if (aGrouped != bGrouped) return aGrouped ? -1 : 1;
          return a.compareTo(b);
        });

      for (final rootId in orderedAnchoredRootIds) {
        if (remainingNewWords <= 0) break;
        final family = anchoredFamilies[rootId]!;
        final takeCount = math.min(
          maxFamilyGroupSize,
          math.min(family.length, remainingNewWords),
        );
        for (var i = 0; i < takeCount; i++) {
          final word = family[i];
          if (!scheduledWords.add(word.wordId)) continue;
          items.add(
            PlannedStudyItem(
              contentType: ContentType.word,
              contentId: word.wordId,
              reason: PlannedCardReason.anchoredNewWord,
              anchorRootId: rootId,
            ),
          );
          remainingNewWords--;
          plannedNewCount++;
        }
      }

      // 3b. Prerequisite new roots (1-2 per day) + chained derived words.
      if (remainingNewWords > 0) {
        final unanchoredRootFamilies = <String, List<DailyPlanCandidateWord>>{};
        for (final word in newWords) {
          if (scheduledWords.contains(word.wordId)) continue;
          final validRoots =
              word.verifiedRootIds
                  .where(
                    (id) =>
                        rootsById.containsKey(id) &&
                        !anchoredRootIds.contains(id),
                  )
                  .toList()
                ..sort();
          if (validRoots.isEmpty) continue;
          unanchoredRootFamilies
              .putIfAbsent(validRoots.first, () => [])
              .add(word);
        }

        final candidateNewRoots =
            input.roots
                .where(
                  (r) =>
                      r.state.state == FsrsMemoryState.newCard &&
                      !r.isAnchored &&
                      !scheduledRoots.contains(r.rootId),
                )
                .toList()
              ..sort((a, b) {
                final aCount = unanchoredRootFamilies[a.rootId]?.length ?? 0;
                final bCount = unanchoredRootFamilies[b.rootId]?.length ?? 0;
                if (aCount != bCount) return bCount.compareTo(aCount);
                return a.rootId.compareTo(b.rootId);
              });

        var introducedRoots = 0;
        for (final root in candidateNewRoots) {
          if (introducedRoots >= maxNewRootsPerDay || remainingNewWords <= 0) {
            break;
          }
          final family = (unanchoredRootFamilies[root.rootId] ?? const [])
              .where((w) => !scheduledWords.contains(w.wordId))
              .toList();
          if (family.isEmpty) continue;

          scheduledRoots.add(root.rootId);
          items.add(
            PlannedStudyItem(
              contentType: ContentType.root,
              contentId: root.rootId,
              reason: PlannedCardReason.newRootAnchor,
              anchorRootId: root.rootId,
            ),
          );
          introducedRoots++;
          plannedNewCount++;

          final chainCount = math.min(
            maxFamilyGroupSize,
            math.min(family.length, remainingNewWords),
          );
          for (var i = 0; i < chainCount; i++) {
            final word = family[i];
            if (!scheduledWords.add(word.wordId)) continue;
            items.add(
              PlannedStudyItem(
                contentType: ContentType.word,
                contentId: word.wordId,
                reason: PlannedCardReason.anchoredNewWord,
                anchorRootId: root.rootId,
              ),
            );
            remainingNewWords--;
            plannedNewCount++;
          }
        }
      }

      // 3c. Unanchored new words (words with no verified root relationship).
      if (remainingNewWords > 0) {
        for (final word in newWords) {
          if (remainingNewWords <= 0) break;
          if (word.verifiedRootIds.isNotEmpty) continue;
          if (!scheduledWords.add(word.wordId)) continue;
          items.add(
            PlannedStudyItem(
              contentType: ContentType.word,
              contentId: word.wordId,
              reason: PlannedCardReason.unanchoredNewWord,
            ),
          );
          remainingNewWords--;
          plannedNewCount++;
        }
      }
    }

    return DailyStudyPlan(
      learningDay: input.learningDay,
      items: items,
      totalDueCount: totalDueCount,
      plannedReviewCount: plannedReviewCount,
      plannedNewCount: plannedNewCount,
      buriedSiblingCount: buriedSiblingCount,
      backlogRecoveryRecommended: backlogRecoveryRecommended,
    );
  }

  bool _isDue(FsrsCardState state, DateTime asOfUtc) =>
      state.state != FsrsMemoryState.newCard &&
      state.dueAtUtc != null &&
      !state.dueAtUtc!.isAfter(asOfUtc);

  bool _isBuriedForDay(FsrsCardState state, String learningDay) =>
      state.buriedUntilDay != null &&
      state.buriedUntilDay!.compareTo(learningDay) > 0;

  bool _isUrgentState(FsrsCardState state, double? retrievability) =>
      state.isLeech ||
      state.state == FsrsMemoryState.learning ||
      state.state == FsrsMemoryState.relearning ||
      (retrievability != null &&
          retrievability < urgentRetrievabilityThreshold);

  int _compareDueCandidates(
    _DueCandidate a,
    _DueCandidate b, {
    required double targetRetention,
    required bool rescueMode,
  }) {
    // Short-term learning/relearning steps first.
    final aShort =
        a.state.state == FsrsMemoryState.learning ||
        a.state.state == FsrsMemoryState.relearning;
    final bShort =
        b.state.state == FsrsMemoryState.learning ||
        b.state.state == FsrsMemoryState.relearning;
    if (aShort != bShort) return aShort ? -1 : 1;

    // Leech review cards next.
    if (a.state.isLeech != b.state.isLeech) {
      return a.state.isLeech ? -1 : 1;
    }

    if (rescueMode) {
      // Rescue cards whose retrievability is closest to desiredRetention
      // (recoverable items first rather than severely decayed backlog).
      final aDist = a.retrievability == null
          ? 1.0
          : (a.retrievability! - targetRetention).abs();
      final bDist = b.retrievability == null
          ? 1.0
          : (b.retrievability! - targetRetention).abs();
      final distCmp = aDist.compareTo(bDist);
      if (distCmp != 0) return distCmp;
    }

    final dueA = a.state.dueAtUtc!;
    final dueB = b.state.dueAtUtc!;
    final dueCmp = dueA.compareTo(dueB);
    if (dueCmp != 0) return dueCmp;

    final typeCmp = a.contentType.name.compareTo(b.contentType.name);
    if (typeCmp != 0) return typeCmp;
    return a.contentId.compareTo(b.contentId);
  }
}

final class _DueCandidate {
  const _DueCandidate({
    required this.contentType,
    required this.contentId,
    required this.state,
    required this.verifiedRootIds,
    required this.retrievability,
    required this.isUrgent,
  });

  final ContentType contentType;
  final String contentId;
  final FsrsCardState state;
  final List<String> verifiedRootIds;
  final double? retrievability;
  final bool isUrgent;
}
