import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/composition/pronunciation_gateway.dart';
import '../../../app/composition/providers.dart';
import '../../review/domain/review_models.dart';
import '../../roots/presentation/widgets/fixture_widgets.dart';
import '../../shared/domain/content_types.dart';
import '../../shared/domain/result.dart';
import '../../words/presentation/pronunciation_views.dart';
import '../domain/study_models.dart';

/// Real offline study session wired to Drift/SQLite study commands.
/// Never falls back to demonstration or fixture content.
class StudySessionPage extends ConsumerStatefulWidget {
  const StudySessionPage({
    super.key,
    required this.mode,
    this.contentIds,
    this.resumableSession,
    this.title,
    this.contextLabel,
  });

  final StudyMode mode;
  final List<String>? contentIds;
  final ResumableSession? resumableSession;
  final String? title;
  final String? contextLabel;

  @override
  ConsumerState<StudySessionPage> createState() => _StudySessionPageState();
}

class _StudySessionPageState extends ConsumerState<StudySessionPage> {
  final Stopwatch _cardTimer = Stopwatch();

  bool _loading = true;
  bool _empty = false;
  bool _busy = false;
  bool _revealed = false;
  bool _showingExit = false;

  String? _startError;
  String? _actionError;

  StudySession? _session;
  StudyCard? _card;
  AnswerResult? _feedback;
  SessionSummary? _summary;

  int _completedCount = 0;
  int _skippedCount = 0;
  int _totalCount = 0;

  late final PronunciationGateway _pronunciationGateway;
  bool _pronunciationBusy = false;
  String _accentTag = PronunciationAccent.enUs.bcp47Tag;
  String? _pronunciationError;

  String get _pageTitle =>
      widget.title ?? (widget.mode == StudyMode.roots ? '词根学习' : '单词学习');

  @override
  void initState() {
    super.initState();
    _pronunciationGateway = ref.read(pronunciationGatewayProvider);
    final resumed = widget.resumableSession;
    if (resumed != null) {
      _loading = false;
      _session = resumed.session;
      _card = resumed.currentCard;
      _completedCount = resumed.completedCount;
      _skippedCount = resumed.skippedCount;
      _totalCount = resumed.totalCount;
      _cardTimer
        ..reset()
        ..start();
    } else {
      _startSession();
    }
  }

  @override
  void dispose() {
    unawaited(_pronunciationGateway.stop());
    super.dispose();
  }

  Future<void> _speakWord(String wordText) async {
    if (_pronunciationBusy) return;
    setState(() {
      _pronunciationBusy = true;
      _pronunciationError = null;
    });

    var accentTag = _accentTag;
    try {
      final prefsResult = await ref.read(getStudyPreferencesProvider)();
      if (prefsResult is Success<StudyPreferences>) {
        accentTag = prefsResult.value.pronunciationAccent.bcp47Tag;
      }
    } catch (_) {}

    try {
      final outcome = await _pronunciationGateway.speak(
        text: wordText,
        languageTag: accentTag,
      );
      if (!mounted) return;
      setState(() {
        _pronunciationBusy = false;
        _accentTag = accentTag;
        if (outcome.status != PronunciationStatus.completed) {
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

  Future<void> _startSession() async {
    setState(() {
      _loading = true;
      _empty = false;
      _startError = null;
      _actionError = null;
      _session = null;
      _card = null;
      _feedback = null;
      _summary = null;
      _revealed = false;
      _completedCount = 0;
      _skippedCount = 0;
      _totalCount = 0;
    });

    try {
      final result = await ref.read(startStudySessionProvider)(
        widget.mode,
        contentIds: widget.contentIds,
      );
      if (!mounted) return;
      switch (result) {
        case Failure<StudySessionStart>(:final error):
          setState(() {
            _loading = false;
            _startError = _messageForStartFailure(error);
          });
        case Success<StudySessionStart>(:final value):
          if (value.session == null ||
              value.firstCard == null ||
              value.totalCount == 0) {
            setState(() {
              _loading = false;
              _empty = true;
            });
            return;
          }
          _cardTimer
            ..reset()
            ..start();
          setState(() {
            _loading = false;
            _session = value.session;
            _card = value.firstCard;
            _totalCount = value.totalCount;
          });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _startError = '学习会话暂时无法启动，请重试。';
      });
    }
  }

  String _messageForStartFailure(DomainFailure error) => switch (error.kind) {
    FailureKind.notFound => '未找到对应的学习内容，内容可能已更新或不存在。',
    FailureKind.validation => '学习内容参数无效，无法开始本次学习。',
    FailureKind.conflict => '当前学习会话状态冲突，请重试。',
    FailureKind.unsupported => '当前内容格式暂不支持学习。',
    FailureKind.storage => '本地学习记录暂时无法读取，请重试。',
  };

  String _messageForActionFailure(DomainFailure error) => switch (error.kind) {
    FailureKind.conflict => '该项状态已更新，请勿重复提交。',
    FailureKind.notFound => '未找到当前学习会话。',
    FailureKind.validation => '提交参数无效，请重试。',
    FailureKind.unsupported => '当前学习状态暂不支持此操作。',
    FailureKind.storage => '提交未成功保存，请重试。',
  };

  void _reveal() {
    if (_busy || _revealed || _feedback != null) return;
    setState(() {
      _revealed = true;
      _actionError = null;
    });
  }

  Future<void> _submitRating(AnswerRating rating) async {
    final session = _session;
    final card = _card;
    if (_busy || session == null || card == null || _feedback != null) return;

    setState(() {
      _busy = true;
      _actionError = null;
    });

    final elapsedMs = _cardTimer.elapsedMilliseconds;
    try {
      final result = await ref.read(submitAnswerProvider)(
        AnswerInput(
          sessionId: session.id,
          itemId: card.itemId,
          rating: rating,
          responseMilliseconds: elapsedMs,
        ),
      );
      if (!mounted) return;
      switch (result) {
        case Failure<AnswerResult>(:final error):
          setState(() {
            _busy = false;
            _actionError = _messageForActionFailure(error);
          });
        case Success<AnswerResult>(:final value):
          _cardTimer.stop();
          setState(() {
            _busy = false;
            _feedback = value;
            _completedCount = value.completedCount;
            _skippedCount = value.skippedCount;
            _totalCount = value.totalCount;
          });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _actionError = '提交未成功保存，请重试。';
      });
    }
  }

  Future<void> _skip() async {
    final session = _session;
    final card = _card;
    if (_busy || session == null || card == null || _feedback != null) return;

    setState(() {
      _busy = true;
      _actionError = null;
    });

    try {
      final result = await ref.read(skipItemProvider)(session.id, card.itemId);
      if (!mounted) return;
      switch (result) {
        case Failure<AnswerResult>(:final error):
          setState(() {
            _busy = false;
            _actionError = _messageForActionFailure(error);
          });
        case Success<AnswerResult>(:final value):
          _cardTimer.stop();
          setState(() {
            _busy = false;
            _feedback = value;
            _completedCount = value.completedCount;
            _skippedCount = value.skippedCount;
            _totalCount = value.totalCount;
          });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _actionError = '跳过未成功保存，请重试。';
      });
    }
  }

  Future<void> _advance() async {
    unawaited(_pronunciationGateway.stop());
    final feedback = _feedback;
    final session = _session;
    if (_busy || feedback == null || session == null) return;

    if (!feedback.sessionFinished && feedback.nextCard != null) {
      _cardTimer
        ..reset()
        ..start();
      setState(() {
        _card = feedback.nextCard;
        _feedback = null;
        _revealed = false;
        _actionError = null;
        _pronunciationBusy = false;
        _pronunciationError = null;
      });
      return;
    }

    setState(() {
      _busy = true;
      _actionError = null;
    });

    try {
      final result = await ref.read(finishSessionProvider)(session.id);
      if (!mounted) return;
      switch (result) {
        case Failure<SessionSummary>(:final error):
          setState(() {
            _busy = false;
            _actionError = _messageForActionFailure(error);
          });
        case Success<SessionSummary>(:final value):
          setState(() {
            _busy = false;
            _summary = value;
          });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _actionError = '学习总结暂时无法读取，请重试。';
      });
    }
  }

  Future<void> _confirmExit() async {
    final session = _session;
    if (_showingExit || _busy || _summary != null || session == null) return;
    if (_feedback?.sessionFinished == true) {
      await _advance();
      return;
    }

    _showingExit = true;
    final shouldExit = await showCupertinoDialog<bool>(
      context: context,
      builder: (context) => CupertinoAlertDialog(
        title: const Text('结束本次学习？'),
        content: const Text('已提交的反馈已保存到本地。退出后不能继续本次学习。'),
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

    setState(() {
      _busy = true;
      _actionError = null;
    });

    try {
      final result = await ref.read(abandonSessionProvider)(session.id);
      if (!mounted) return;
      switch (result) {
        case Failure<SessionSummary>(:final error):
          setState(() {
            _busy = false;
            _actionError = _messageForActionFailure(error);
          });
        case Success<SessionSummary>(:final value):
          setState(() {
            _busy = false;
            _summary = value;
          });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _actionError = '结束学习未成功保存，请重试。';
      });
    }
  }

  bool get _canPopDirectly =>
      _loading || _empty || _startError != null || _summary != null;

  @override
  Widget build(BuildContext context) {
    if (_summary != null) {
      return _buildSummary(context, _summary!);
    }

    return PopScope(
      canPop: _canPopDirectly,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmExit();
      },
      child: _buildBody(context),
    );
  }

  Widget _buildBody(BuildContext context) {
    if (_loading) {
      return FixtureScaffold(
        title: _pageTitle,
        children: [
          FixturePanel(
            children: [
              if (!MediaQuery.disableAnimationsOf(context))
                const ExcludeSemantics(child: CupertinoActivityIndicator()),
              Semantics(
                liveRegion: true,
                child: const FixtureHeading('正在准备学习内容'),
              ),
              const Text('正在从本地词库加载学习卡片。'),
            ],
          ),
        ],
      );
    }

    if (_startError != null) {
      return FixtureScaffold(
        title: _pageTitle,
        children: [
          FixturePanel(
            children: [
              Semantics(
                liveRegion: true,
                child: const FixtureHeading('暂时无法开始学习'),
              ),
              Text(_startError!),
              FixtureAction(
                label: '重试',
                primary: true,
                onPressed: _startSession,
              ),
            ],
          ),
        ],
      );
    }

    if (_empty || _card == null) {
      final canReturn = Navigator.of(context).canPop();
      return FixtureScaffold(
        title: _pageTitle,
        children: [
          FixturePanel(
            children: [
              Semantics(
                liveRegion: true,
                child: const FixtureHeading('暂无可学习内容'),
              ),
              const Text('本地词库暂无对应的学习项。'),
              if (canReturn)
                FixtureAction(
                  label: '返回',
                  onPressed: () => Navigator.of(context).pop(),
                ),
            ],
          ),
        ],
      );
    }

    final card = _card!;
    final feedback = _feedback;

    return FixtureScaffold(
      title: _pageTitle,
      leading: Semantics(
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
      ),
      children: [
        Semantics(
          liveRegion: true,
          label:
              '第 ${card.position} 项，共 $_totalCount 项，'
              '已完成 $_completedCount 项，跳过 $_skippedCount 项',
          child: ExcludeSemantics(
            child: Text(
              '第 ${card.position} / $_totalCount 项 · '
              '完成 $_completedCount · 跳过 $_skippedCount',
              style: TextStyle(
                color: FixtureTokens.secondary(context),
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
                widthFactor: _totalCount > 0 ? card.position / _totalCount : 0,
                child: Container(color: FixtureTokens.accent(context)),
              ),
            ),
          ),
        ),
        FixturePanel(
          children: [
            Semantics(
              header: true,
              child: Text(
                card.prompt,
                style: CupertinoTheme.of(context)
                    .textTheme
                    .navLargeTitleTextStyle
                    .copyWith(fontWeight: FixtureTypography.headingWeight),
              ),
            ),
            if (card.contentType == ContentType.word) ...[
              Align(
                alignment: Alignment.centerLeft,
                child: WordPronunciationButton(
                  word: card.prompt,
                  accentTag: _accentTag,
                  busy: _pronunciationBusy,
                  compact: true,
                  onPressed: _pronunciationBusy
                      ? null
                      : () => _speakWord(card.prompt),
                ),
              ),
              if (_pronunciationError != null)
                Semantics(
                  liveRegion: true,
                  child: Text(
                    _pronunciationError!,
                    style: TextStyle(color: FixtureTokens.secondary(context)),
                  ),
                ),
            ],
            if (card.hints.isNotEmpty)
              for (final hint in card.hints)
                Text(
                  hint,
                  style: TextStyle(color: FixtureTokens.secondary(context)),
                ),
            if (_revealed || feedback != null) ...[
              const FixtureHeading('释义'),
              Text(card.answer),
            ] else
              Text(
                '先在心里回忆，再查看答案。',
                style: TextStyle(color: FixtureTokens.secondary(context)),
              ),
          ],
        ),
        if (_actionError != null)
          Semantics(
            liveRegion: true,
            child: FixturePanel(
              children: [
                Text(_actionError!),
                const Text('当前位置和计数未改变，可再次选择原操作重试。'),
              ],
            ),
          ),
        if (_busy)
          Semantics(liveRegion: true, child: const Text('正在保存学习记录…')),
        if (feedback != null) ...[
          Semantics(
            liveRegion: true,
            child: FixturePanel(
              children: [
                const FixtureHeading('本次反馈'),
                Text(switch (feedback.outcome) {
                  AnswerOutcome.recalled =>
                    '已标记“知道了”。这表示本次回忆反馈，不代表长期掌握。',
                  AnswerOutcome.needsPractice => '已标记“需要再学”。',
                  AnswerOutcome.skipped => '已跳过。本项不计入完成数。',
                }),
              ],
            ),
          ),
          FixtureAction(
            label: feedback.sessionFinished ? '查看总结' : '下一项',
            primary: true,
            onPressed: _busy ? null : _advance,
          ),
        ] else ...[
          if (!_revealed)
            FixtureAction(
              label: '显示答案',
              primary: true,
              onPressed: _busy ? null : _reveal,
            )
          else ...[
            FixtureAction(
              label: '知道了',
              primary: true,
              onPressed: _busy
                  ? null
                  : () => _submitRating(AnswerRating.recalled),
            ),
            FixtureAction(
              label: '需要再学',
              onPressed: _busy
                  ? null
                  : () => _submitRating(AnswerRating.needsPractice),
            ),
          ],
          FixtureAction(
            label: '跳过本项',
            onPressed: _busy ? null : _skip,
          ),
        ],
      ],
    );
  }

  Widget _buildSummary(BuildContext context, SessionSummary summary) {
    final text = FixtureTypography.theme(context).textTheme;
    final link = FixtureTokens.warmLink.resolveFrom(context);
    final canReturn = Navigator.of(context).canPop();
    final isAbandoned = summary.status == StudySessionStatus.abandoned;
    final remaining =
        summary.itemCount - summary.completedCount - summary.skippedCount;

    return CupertinoTheme(
      data: FixtureTypography.theme(context),
      child: CupertinoPageScaffold(
        backgroundColor: FixtureTokens.warmBackground.resolveFrom(context),
        navigationBar: CupertinoNavigationBar(
          middle: const Text('学习总结'),
          border: null,
          backgroundColor: FixtureTokens.warmBackground.resolveFrom(context),
          automaticallyImplyLeading: false,
          leading: canReturn
              ? Semantics(
                  button: true,
                  label: '返回',
                  child: CupertinoButton(
                    padding: EdgeInsets.zero,
                    onPressed: () => Navigator.of(context).pop(true),
                    child: ExcludeSemantics(
                      child: Text('返回', style: TextStyle(color: link)),
                    ),
                  ),
                )
              : null,
        ),
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 32),
            children: [
              Semantics(
                header: true,
                child: Text(
                  isAbandoned ? '本次学习已结束' : '本组学习已完成',
                  style: text.navLargeTitleTextStyle,
                ),
              ),
              if (widget.contextLabel != null &&
                  widget.contextLabel!.trim().isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(widget.contextLabel!, style: text.textStyle),
              ],
              const SizedBox(height: 24),
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: FixtureTokens.warmSurface.resolveFrom(context),
                  borderRadius: BorderRadius.circular(FixtureTokens.radius),
                ),
                child: Wrap(
                  spacing: 32,
                  runSpacing: 16,
                  children: [
                    _SummaryMetric(label: '本组数量', value: summary.itemCount),
                    _SummaryMetric(label: '完成', value: summary.completedCount),
                    _SummaryMetric(label: '跳过', value: summary.skippedCount),
                    if (isAbandoned && remaining > 0)
                      _SummaryMetric(label: '尚未完成', value: remaining),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Text(
                '完成包含“知道了”和“需要再学”。',
                style: text.textStyle.copyWith(
                  color: FixtureTokens.secondary(context),
                ),
              ),
              const SizedBox(height: 12),
              Semantics(
                liveRegion: true,
                child: Text(
                  '学习记录已保存到本地。',
                  style: text.textStyle.copyWith(
                    color: FixtureTokens.secondary(context),
                  ),
                ),
              ),
              const SizedBox(height: 24),
              CupertinoButton(
                color: FixtureTokens.warmAction.resolveFrom(context),
                onPressed: canReturn
                    ? () => Navigator.of(context).pop(true)
                    : null,
                child: const Text(
                  '完成并返回',
                  style: TextStyle(
                    color: CupertinoColors.white,
                    fontWeight: FixtureTypography.bodyWeight,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              CupertinoButton(
                onPressed: () =>
                    Navigator.of(context).pushReplacement<bool, void>(
                      FixturePageRoute<bool>(
                        context: context,
                        builder: (_) => StudySessionPage(
                          mode: widget.mode,
                          contentIds: widget.contentIds,
                          title: widget.title,
                          contextLabel: widget.contextLabel,
                        ),
                      ),
                    ),
                child: Text('再学一组', style: TextStyle(color: link)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SummaryMetric extends StatelessWidget {
  const _SummaryMetric({required this.label, required this.value});

  final String label;
  final int value;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    label: '$label：$value',
    child: ExcludeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '$value',
            style: CupertinoTheme.of(context).textTheme.navLargeTitleTextStyle
                .copyWith(fontWeight: FixtureTypography.headingWeight),
          ),
          Text(
            label,
            style: TextStyle(
              color: FixtureTokens.secondary(context),
              fontWeight: FixtureTypography.bodyWeight,
            ),
          ),
        ],
      ),
    ),
  );
}
