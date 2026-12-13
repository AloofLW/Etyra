import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/composition/pronunciation_gateway.dart';
import '../../../app/composition/providers.dart';
import '../../roots/domain/root.dart';
import '../../roots/presentation/root_catalog_page.dart';
import '../../roots/presentation/widgets/fixture_widgets.dart';
import '../../shared/domain/content_types.dart';
import '../../shared/domain/result.dart';
import '../../words/domain/word_detail.dart';
import '../../words/presentation/pronunciation_views.dart';
import '../domain/review_models.dart';

/// v0.2 daily memory review flow:
/// prompt -> active recall -> reveal answer -> minimal self-rating (3-key / 2-key),
/// with on-demand morphology hints, leech root anchor guidance, and in-session
/// short-term repetition until graduation.
class DailyReviewPage extends ConsumerStatefulWidget {
  const DailyReviewPage({
    super.key,
    required this.initialItems,
    required this.ratingMode,
    this.pronunciationAccent = PronunciationAccent.enUs,
    this.autoPlayPronunciation = false,
  });

  final List<PlannedStudyItem> initialItems;
  final ReviewRatingMode ratingMode;
  final PronunciationAccent pronunciationAccent;
  final bool autoPlayPronunciation;

  @override
  ConsumerState<DailyReviewPage> createState() => _DailyReviewPageState();
}

class _DailyReviewPageState extends ConsumerState<DailyReviewPage> {
  final Stopwatch _cardTimer = Stopwatch();
  late final List<PlannedStudyItem> _queue = List.of(widget.initialItems);
  final Set<String> _requeuedKeys = <String>{};

  int _index = 0;
  int _graduatedCount = 0;
  int _submitCount = 0;

  bool _loadingCard = true;
  bool _revealed = false;
  bool _hintExpanded = false;
  bool _usedHint = false;
  bool _busy = false;
  bool _finished = false;
  bool _showingExit = false;

  String? _loadError;
  String? _submitError;
  String? _leechRootAnchorId;

  RootDetail? _rootDetail;
  WordDetail? _wordDetail;

  late final PronunciationGateway _pronunciationGateway;
  bool _pronunciationBusy = false;
  String? _pronunciationError;

  @override
  void initState() {
    super.initState();
    _pronunciationGateway = ref.read(pronunciationGatewayProvider);
    if (_queue.isEmpty) {
      _loadingCard = false;
      _finished = true;
    } else {
      _loadCurrentCard();
    }
  }

  @override
  void dispose() {
    unawaited(_pronunciationGateway.stop());
    super.dispose();
  }

  String _itemKey(PlannedStudyItem item) =>
      '${item.contentType.name}:${item.contentId}';

  PlannedStudyItem get _currentItem => _queue[_index];

  Future<void> _loadCurrentCard() async {
    unawaited(_pronunciationGateway.stop());
    final item = _currentItem;
    setState(() {
      _loadingCard = true;
      _loadError = null;
      _submitError = null;
      _pronunciationBusy = false;
      _pronunciationError = null;
      _revealed = false;
      _hintExpanded = false;
      _usedHint = false;
      _leechRootAnchorId = null;
      _rootDetail = null;
      _wordDetail = null;
    });

    try {
      if (item.contentType == ContentType.root) {
        final result = await ref.read(getRootDetailProvider)(item.contentId);
        if (!mounted) return;
        switch (result) {
          case Failure<RootDetail>():
            setState(() {
              _loadingCard = false;
              _loadError = '词根卡片暂时无法加载，请重试。';
            });
          case Success<RootDetail>(:final value):
            _cardTimer
              ..reset()
              ..start();
            setState(() {
              _loadingCard = false;
              _rootDetail = value;
            });
        }
      } else {
        final result = await ref.read(getWordDetailProvider)(item.contentId);
        if (!mounted) return;
        switch (result) {
          case Failure<WordDetail>():
            setState(() {
              _loadingCard = false;
              _loadError = '单词卡片暂时无法加载，请重试。';
            });
          case Success<WordDetail>(:final value):
            _cardTimer
              ..reset()
              ..start();
            setState(() {
              _loadingCard = false;
              _wordDetail = value;
            });
        }
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loadingCard = false;
        _loadError = '卡片暂时无法加载，请重试。';
      });
    }
  }

  bool _canShowMorphologyHint(PlannedStudyItem item) {
    final isScaffoldEligible =
        item.reason == PlannedCardReason.leechRootAnchorRecall ||
        item.reason == PlannedCardReason.anchoredNewWord ||
        item.reason == PlannedCardReason.newRootAnchor ||
        _requeuedKeys.contains(_itemKey(item));
    if (!isScaffoldEligible) return false;

    if (item.contentType == ContentType.root) {
      final root = _rootDetail;
      if (root == null) return false;
      return root.affixes.isNotEmpty || root.words.isNotEmpty;
    }
    final word = _wordDetail;
    if (word == null) return false;
    return word.roots.isNotEmpty || word.affixes.isNotEmpty;
  }

  void _expandHint() {
    if (_busy || _hintExpanded) return;
    setState(() {
      _hintExpanded = true;
      _usedHint = true;
    });
  }

  void _revealAnswer() {
    if (_busy || _revealed) return;
    setState(() {
      _revealed = true;
      _submitError = null;
    });
    if (widget.autoPlayPronunciation &&
        _currentItem.contentType == ContentType.word &&
        _wordDetail != null) {
      unawaited(_speakCurrentWord(silentOnUnavailable: true));
    }
  }

  Future<void> _speakCurrentWord({bool silentOnUnavailable = false}) async {
    final word = _wordDetail?.word.word;
    if (word == null || _pronunciationBusy) return;
    setState(() {
      _pronunciationBusy = true;
      _pronunciationError = null;
    });
    try {
      final outcome = await _pronunciationGateway.speak(
        text: word,
        languageTag: widget.pronunciationAccent.bcp47Tag,
      );
      if (!mounted) return;
      setState(() {
        _pronunciationBusy = false;
        if (outcome.status != PronunciationStatus.completed &&
            !(silentOnUnavailable &&
                outcome.status == PronunciationStatus.unavailable)) {
          _pronunciationError = pronunciationErrorMessage(outcome.errorCode);
        }
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _pronunciationBusy = false;
        if (!silentOnUnavailable) {
          _pronunciationError = pronunciationErrorMessage(
            'pronunciation.speak_failed',
          );
        }
      });
    }
  }

  Future<void> _submitRating(FsrsRating rating) async {
    if (_busy || _leechRootAnchorId != null) return;
    final item = _currentItem;

    setState(() {
      _busy = true;
      _submitError = null;
    });

    final elapsedMs = _cardTimer.elapsedMilliseconds;
    try {
      final result = await ref.read(submitReviewRatingProvider)(
        ReviewSubmissionInput(
          contentType: item.contentType,
          contentId: item.contentId,
          rating: rating,
          usedHint: _usedHint,
          responseMilliseconds: elapsedMs,
        ),
      );
      if (!mounted) return;

      switch (result) {
        case Failure<ReviewSubmissionResult>():
          setState(() {
            _busy = false;
            _submitError = '提交未成功保存，请重试。';
          });
        case Success<ReviewSubmissionResult>(:final value):
          _cardTimer.stop();
          _submitCount++;
          final needsRepeat =
              value.updatedState.state == FsrsMemoryState.learning ||
              value.updatedState.state == FsrsMemoryState.relearning;
          if (needsRepeat) {
            _queue.add(item);
            _requeuedKeys.add(_itemKey(item));
          } else {
            _graduatedCount++;
          }

          if (value.triggeredAnchorRootId != null) {
            setState(() {
              _busy = false;
              _leechRootAnchorId = value.triggeredAnchorRootId;
            });
            return;
          }

          _advanceAfterSubmit();
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _submitError = '提交未成功保存，请重试。';
      });
    }
  }

  void _advanceAfterSubmit() {
    if (_index + 1 >= _queue.length) {
      setState(() {
        _busy = false;
        _leechRootAnchorId = null;
        _finished = true;
      });
      return;
    }
    setState(() {
      _busy = false;
      _leechRootAnchorId = null;
      _index++;
    });
    _loadCurrentCard();
  }

  Future<void> _confirmExit() async {
    if (_showingExit || _busy || _finished) return;
    _showingExit = true;
    final shouldExit = await showCupertinoDialog<bool>(
      context: context,
      builder: (context) => CupertinoAlertDialog(
        title: const Text('结束今日学习？'),
        content: const Text('已提交的记忆反馈已保存到本地。'),
        actions: [
          CupertinoDialogAction(
            isDefaultAction: true,
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(
              '继续学习',
              style: TextStyle(color: FixtureTokens.accent(context)),
            ),
          ),
          CupertinoDialogAction(
            isDestructiveAction: true,
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('结束学习'),
          ),
        ],
      ),
    );
    _showingExit = false;
    if (!mounted || shouldExit != true) return;
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    if (_finished) {
      return _buildSummary(context);
    }
    return PopScope(
      canPop: _queue.isEmpty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmExit();
      },
      child: _buildBody(context),
    );
  }

  Widget _buildBody(BuildContext context) {
    if (_loadingCard) {
      return FixtureScaffold(
        title: '今日学习',
        leading: _exitButton(context),
        children: [
          FixturePanel(
            children: [
              if (!MediaQuery.disableAnimationsOf(context))
                const ExcludeSemantics(child: CupertinoActivityIndicator()),
              Semantics(
                liveRegion: true,
                child: const FixtureHeading('正在加载学习卡片'),
              ),
              Text(
                '正在准备词根与单词内容。',
                style: TextStyle(color: FixtureTokens.secondary(context)),
              ),
            ],
          ),
        ],
      );
    }

    if (_loadError != null) {
      return FixtureScaffold(
        title: '今日学习',
        leading: _exitButton(context),
        children: [
          FixturePanel(
            children: [
              Semantics(
                liveRegion: true,
                child: const FixtureHeading('卡片暂时无法加载'),
              ),
              Text(_loadError!),
              FixtureAction(
                label: '重试',
                primary: true,
                onPressed: _loadCurrentCard,
              ),
            ],
          ),
        ],
      );
    }

    final item = _currentItem;
    final remaining = _queue.length - _index;
    final totalDistinct = _graduatedCount + remaining;
    final progressFactor = totalDistinct > 0
        ? (_graduatedCount / totalDistinct).clamp(0.0, 1.0)
        : 0.0;
    final secondary = FixtureTokens.secondary(context);

    return FixtureScaffold(
      title: '今日学习',
      leading: _exitButton(context),
      children: [
        Semantics(
          container: true,
          liveRegion: true,
          label: '已完成 $_graduatedCount 项，队列剩余 $remaining 项',
          child: ExcludeSemantics(
            child: Text(
              '已完成 $_graduatedCount 项 · 剩余 $remaining 项',
              style: TextStyle(
                color: secondary,
                fontWeight: FixtureTypography.bodyWeight,
              ),
            ),
          ),
        ),
        ExcludeSemantics(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: Container(
              height: 4,
              color: CupertinoColors.systemGrey5.resolveFrom(context),
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: progressFactor,
                child: Container(color: FixtureTokens.accent(context)),
              ),
            ),
          ),
        ),
        if (item.reason == PlannedCardReason.leechRootAnchorRecall)
          FixturePanel(
            children: [
              Text(
                '词根锚点回看 · 先重温构词语义连接',
                style: TextStyle(
                  color: FixtureTokens.accent(context),
                  fontWeight: FixtureTypography.headingWeight,
                ),
              ),
            ],
          ),
        _buildCardContent(context, item),
        if (_submitError != null)
          Semantics(
            liveRegion: true,
            child: FixturePanel(
              children: [
                Text(_submitError!),
                const Text('当前位置未改变，可再次选择评分重试。'),
              ],
            ),
          ),
        if (_busy)
          Semantics(liveRegion: true, child: const Text('正在保存记忆记录…')),
        if (_leechRootAnchorId != null)
          _buildLeechGuidance(context, _leechRootAnchorId!)
        else if (!_revealed)
          FixtureAction(
            label: '显示答案',
            primary: true,
            onPressed: _busy ? null : _revealAnswer,
          )
        else
          ..._buildRatingButtons(),
      ],
    );
  }

  Widget _exitButton(BuildContext context) => Semantics(
    button: true,
    label: '退出学习',
    child: CupertinoButton(
      padding: EdgeInsets.zero,
      onPressed: _busy ? null : _confirmExit,
      child: ExcludeSemantics(
        child: Text(
          '退出',
          style: TextStyle(
            color: _busy
                ? FixtureTokens.secondary(context)
                : FixtureTokens.accent(context),
          ),
        ),
      ),
    ),
  );

  Widget _buildCardContent(BuildContext context, PlannedStudyItem item) {
    final secondary = FixtureTokens.secondary(context);
    final showHintButton = _canShowMorphologyHint(item) && !_hintExpanded;

    if (item.contentType == ContentType.root && _rootDetail != null) {
      final detail = _rootDetail!;
      final root = detail.root;
      return FixturePanel(
        children: [
          Semantics(
            header: true,
            child: Text(
              root.displayForm,
              style: CupertinoTheme.of(context).textTheme.navLargeTitleTextStyle
                  .copyWith(fontWeight: FixtureTypography.headingWeight),
            ),
          ),
          Text(root.language, style: TextStyle(color: secondary)),
          if (showHintButton)
            FixtureAction(
              label: '查看构词线索',
              onPressed: _busy ? null : _expandHint,
            ),
          if (_hintExpanded) ..._buildRootHintLines(detail, secondary),
          if (_revealed) ...[
            const FixtureHeading('释义'),
            Text(_rootMeaning(root)),
            if (root.verificationStatus == VerificationStatus.verified &&
                root.originNote != null &&
                root.originNote!.trim().isNotEmpty)
              Text(root.originNote!, style: TextStyle(color: secondary)),
            if (detail.words.isNotEmpty)
              Text(
                '关联词例：${detail.words.take(3).map((w) => w.word).join('、')}',
                style: TextStyle(color: secondary),
              ),
          ] else
            Text('先在心里回忆，再查看答案。', style: TextStyle(color: secondary)),
        ],
      );
    }

    if (item.contentType == ContentType.word && _wordDetail != null) {
      final detail = _wordDetail!;
      final word = detail.word;
      return FixturePanel(
        children: [
          Semantics(
            header: true,
            child: Text(
              word.word,
              style: CupertinoTheme.of(context).textTheme.navLargeTitleTextStyle
                  .copyWith(fontWeight: FixtureTypography.headingWeight),
            ),
          ),
          if (word.partOfSpeech != null && word.partOfSpeech!.trim().isNotEmpty)
            Text(word.partOfSpeech!, style: TextStyle(color: secondary)),
          Align(
            alignment: Alignment.centerLeft,
            child: WordPronunciationButton(
              word: word.word,
              accentTag: widget.pronunciationAccent.bcp47Tag,
              busy: _pronunciationBusy,
              compact: true,
              onPressed: _pronunciationBusy ? null : _speakCurrentWord,
            ),
          ),
          if (_pronunciationError != null)
            Semantics(
              liveRegion: true,
              child: Text(
                _pronunciationError!,
                style: TextStyle(color: secondary),
              ),
            ),
          if (showHintButton)
            FixtureAction(
              label: '查看构词线索',
              onPressed: _busy ? null : _expandHint,
            ),
          if (_hintExpanded) ..._buildWordHintLines(detail, secondary),
          if (_revealed) ...[
            const FixtureHeading('释义'),
            if (word.translation != null && word.translation!.trim().isNotEmpty)
              Text(word.translation!),
            Text(word.definition, style: TextStyle(color: secondary)),
            if (detail.roots.isNotEmpty)
              Text(
                '关联词根：${detail.roots.map((r) => '${r.displayForm}（${r.meaning}）').join('、')}',
                style: TextStyle(color: secondary),
              ),
            if (detail.examples.isNotEmpty) ...[
              Text(detail.examples.first.sentence),
              if (detail.examples.first.translation != null &&
                  detail.examples.first.translation!.trim().isNotEmpty)
                Text(
                  detail.examples.first.translation!,
                  style: TextStyle(color: secondary),
                ),
            ],
          ] else
            Text('先在心里回忆，再查看答案。', style: TextStyle(color: secondary)),
        ],
      );
    }

    return const FixturePanel(children: [Text('卡片内容不可用')]);
  }

  List<Widget> _buildRootHintLines(RootDetail detail, Color secondary) => [
    Text(
      '构词线索',
      style: TextStyle(
        color: secondary,
        fontWeight: FixtureTypography.headingWeight,
      ),
    ),
    if (detail.affixes.isNotEmpty)
      Text(
        '关联词缀：${detail.affixes.map((a) => a.form).join('、')}',
        style: TextStyle(color: secondary),
      ),
    if (detail.words.isNotEmpty)
      Text(
        '同族常见词：${detail.words.take(2).map((w) => w.word).join('、')}',
        style: TextStyle(color: secondary),
      ),
  ];

  List<Widget> _buildWordHintLines(WordDetail detail, Color secondary) => [
    Text(
      '构词线索',
      style: TextStyle(
        color: secondary,
        fontWeight: FixtureTypography.headingWeight,
      ),
    ),
    if (detail.roots.isNotEmpty)
      Text(
        '词根：${detail.roots.map((r) => '${r.displayForm}（${r.meaning}）').join('、')}',
        style: TextStyle(color: secondary),
      ),
    if (detail.affixes.isNotEmpty)
      Text(
        '词缀：${detail.affixes.map((a) => a.form).join('、')}',
        style: TextStyle(color: secondary),
      ),
  ];

  List<Widget> _buildRatingButtons() => switch (widget.ratingMode) {
    ReviewRatingMode.threeKey => [
      FixtureAction(
        label: '记得',
        primary: true,
        onPressed: _busy ? null : () => _submitRating(FsrsRating.good),
      ),
      FixtureAction(
        label: '模糊',
        onPressed: _busy ? null : () => _submitRating(FsrsRating.hard),
      ),
      FixtureAction(
        label: '忘了',
        onPressed: _busy ? null : () => _submitRating(FsrsRating.again),
      ),
    ],
    ReviewRatingMode.twoKey => [
      FixtureAction(
        label: '记得',
        primary: true,
        onPressed: _busy ? null : () => _submitRating(FsrsRating.good),
      ),
      FixtureAction(
        label: '需巩固',
        onPressed: _busy ? null : () => _submitRating(FsrsRating.again),
      ),
    ],
  };

  Widget _buildLeechGuidance(BuildContext context, String anchorRootId) =>
      FixturePanel(
        children: [
          Semantics(
            liveRegion: true,
            child: const FixtureHeading('难点词提示'),
          ),
          Text(
            '该词近期遗忘较多，可在词根详情回顾构词联系，本轮稍后会再次巩固。',
            style: TextStyle(color: FixtureTokens.secondary(context)),
          ),
          FixtureAction(
            label: '查看关联词根详情',
            onPressed: () => Navigator.of(context).push<void>(
              FixturePageRoute<void>(
                context: context,
                builder: (_) => RootCatalogDetailPage(rootId: anchorRootId),
              ),
            ),
          ),
          FixtureAction(
            label: '继续学习',
            primary: true,
            onPressed: _advanceAfterSubmit,
          ),
        ],
      );

  Widget _buildSummary(BuildContext context) {
    final secondary = FixtureTokens.secondary(context);
    return FixtureScaffold(
      title: '学习总结',
      leading: Semantics(
        button: true,
        label: '返回',
        child: CupertinoButton(
          padding: EdgeInsets.zero,
          onPressed: () => Navigator.of(context).pop(true),
          child: ExcludeSemantics(
            child: Text(
              '返回',
              style: TextStyle(color: FixtureTokens.accent(context)),
            ),
          ),
        ),
      ),
      children: [
        const FixtureHeading('本组今日学习已完成'),
        FixturePanel(
          children: [
            Text(
              '完成卡片：$_graduatedCount 项',
              style: const TextStyle(fontWeight: FixtureTypography.headingWeight),
            ),
            Text('回忆自评次数：$_submitCount 次', style: TextStyle(color: secondary)),
            Semantics(
              liveRegion: true,
              child: Text(
                '记忆状态与复习记录已保存到本机。',
                style: TextStyle(color: secondary),
              ),
            ),
          ],
        ),
        FixtureAction(
          label: '完成并返回',
          primary: true,
          onPressed: () => Navigator.of(context).pop(true),
        ),
      ],
    );
  }
}

String _rootMeaning(Root root) => switch (root.verificationStatus) {
  VerificationStatus.verified => root.meaning,
  VerificationStatus.unverified => '释义待核验：${root.meaning}',
  VerificationStatus.disputed => '释义存在争议：${root.meaning}',
};
