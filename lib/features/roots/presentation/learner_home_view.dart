import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/composition/providers.dart';
import '../../shared/domain/catalog_overview.dart';
import '../../shared/domain/result.dart';
import '../../study/domain/study_models.dart';
import '../../study/presentation/resumable_session_prompt.dart';
import '../../study/presentation/study_session_page.dart';
import '../../words/presentation/word_catalog_page.dart';
import 'fixtures/root_learning_fixture.dart';
import 'root_catalog_page.dart';
import 'root_learning_pages.dart';
import 'widgets/fixture_widgets.dart';

/// Availability of locally imported content for the learner home tab.
sealed class HomeCatalogState {
  const HomeCatalogState();
}

final class HomeCatalogLoading extends HomeCatalogState {
  const HomeCatalogLoading();
}

final class HomeCatalogEmpty extends HomeCatalogState {
  const HomeCatalogEmpty();
}

final class HomeCatalogReady extends HomeCatalogState {
  const HomeCatalogReady({required this.hasRoots, required this.hasWords});

  final bool hasRoots;
  final bool hasWords;
}

final class HomeCatalogError extends HomeCatalogState {
  const HomeCatalogError();
}

/// Dual-state learner home body prepared for switching Tab 0 from fixture demo
/// to real local catalog without fabricating progress, streaks, or FSRS data.
class LearnerHomeView extends StatelessWidget {
  const LearnerHomeView({
    super.key,
    required this.state,
    this.resumableSession,
    this.recoveryBusy = false,
    this.recoveryError,
    this.onRetry,
    this.onResumeSession,
    this.onAbandonAndRestartSession,
    this.onStudyReturned,
    this.onBrowseRoots,
    this.onBrowseWords,
    this.onOpenPreviewTools,
  });

  final HomeCatalogState state;
  final ResumableSession? resumableSession;
  final bool recoveryBusy;
  final String? recoveryError;
  final VoidCallback? onRetry;
  final VoidCallback? onResumeSession;
  final VoidCallback? onAbandonAndRestartSession;
  final VoidCallback? onStudyReturned;
  final VoidCallback? onBrowseRoots;
  final VoidCallback? onBrowseWords;
  final VoidCallback? onOpenPreviewTools;

  @override
  Widget build(BuildContext context) {
    final text = FixtureTypography.theme(context).textTheme;
    return CupertinoTheme(
      data: FixtureTypography.theme(context),
      child: CupertinoPageScaffold(
        backgroundColor: FixtureTokens.background(context),
        navigationBar: CupertinoNavigationBar(
          border: null,
          backgroundColor: FixtureTokens.background(context),
          automaticallyImplyLeading: false,
          middle: const Text('Etyra'),
          trailing: onOpenPreviewTools != null
              ? CupertinoButton(
                  padding: EdgeInsets.zero,
                  onPressed: onOpenPreviewTools,
                  child: Text(
                    '预览工具',
                    style: TextStyle(color: FixtureTokens.accent(context)),
                  ),
                )
              : null,
        ),
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
            children: [
              Semantics(
                header: true,
                child: Text(
                  '从词根开始，\n理解单词。',
                  style: text.navLargeTitleTextStyle.copyWith(
                    fontWeight: FontWeight.bold,
                    height: 1.25,
                  ),
                ),
              ),
              const SizedBox(height: 24),
              ..._buildStateSection(context, text, state),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _buildStateSection(
    BuildContext context,
    CupertinoTextThemeData text,
    HomeCatalogState current,
  ) => switch (current) {
    HomeCatalogLoading() => [
      FixturePanel(
        children: [
          if (!MediaQuery.disableAnimationsOf(context))
            const ExcludeSemantics(child: CupertinoActivityIndicator()),
          Semantics(
            liveRegion: true,
            child: const FixtureHeading('正在检查本地词库'),
          ),
          Text(
            '正在确认本机是否已导入学习内容。',
            style: TextStyle(color: FixtureTokens.secondary(context)),
          ),
        ],
      ),
    ],
    HomeCatalogError() => [
      FixturePanel(
        children: [
          Semantics(
            liveRegion: true,
            child: const FixtureHeading('本地词库暂时无法读取'),
          ),
          const Text('请重试；也可以先进入词根或单词标签页查看。'),
          if (onRetry != null)
            FixtureAction(label: '重试', primary: true, onPressed: onRetry),
        ],
      ),
    ],
    HomeCatalogEmpty() => [
      FixturePanel(
        children: [
          Semantics(
            liveRegion: true,
            child: const FixtureHeading('本地词库尚未导入'),
          ),
          Text(
            '正式词库导入后，可在这里直接开始词根和单词学习。当前可先体验演示流程。',
            style: TextStyle(
              color: FixtureTokens.secondary(context),
              height: 1.4,
            ),
          ),
        ],
      ),
      const SizedBox(height: 20),
      FixtureAction(
        label: '开始学习演示',
        primary: true,
        onPressed: () => Navigator.of(context).push<void>(
          FixturePageRoute<void>(
            context: context,
            builder: (_) =>
                RootFixtureDetailPage(root: RootLearningFixture.samples.first),
          ),
        ),
      ),
      const SizedBox(height: 12),
      Text(
        '演示内容 · 尚未接入真实词库，学习记录不会保存。',
        style: text.textStyle.copyWith(
          color: FixtureTokens.secondary(context),
          height: 1.4,
        ),
      ),
      const SizedBox(height: 12),
      Align(
        alignment: Alignment.centerLeft,
        child: CupertinoButton(
          padding: EdgeInsets.zero,
          onPressed: () => Navigator.of(context).push<void>(
            FixturePageRoute<void>(
              context: context,
              builder: (_) => const RootFixtureListPage(),
            ),
          ),
          child: Text(
            '浏览演示词根  ›',
            style: TextStyle(color: FixtureTokens.accent(context)),
          ),
        ),
      ),
    ],
    HomeCatalogReady(:final hasRoots, :final hasWords) => [
      if (resumableSession != null) ...[
        ResumableSessionPrompt(
          mode: resumableSession!.session.mode,
          completedCount: resumableSession!.completedCount,
          skippedCount: resumableSession!.skippedCount,
          totalCount: resumableSession!.totalCount,
          contextLabel: resumableSession!.session.mode == StudyMode.roots
              ? '全部词根'
              : '全部单词',
          busy: recoveryBusy,
          errorMessage: recoveryError,
          onResume: onResumeSession,
          onAbandonAndRestart: onAbandonAndRestartSession,
        ),
        const SizedBox(height: 20),
      ],
      if (hasRoots)
        FixtureAction(
          label: '开始词根学习',
          primary: true,
          onPressed: () async {
            await Navigator.of(context).push<bool>(
              FixturePageRoute<bool>(
                context: context,
                builder: (_) => const StudySessionPage(
                  mode: StudyMode.roots,
                  title: '词根学习',
                  contextLabel: '全部词根',
                ),
              ),
            );
            onStudyReturned?.call();
          },
        ),
      if (hasRoots && hasWords) const SizedBox(height: 12),
      if (hasWords)
        FixtureAction(
          label: '开始单词学习',
          primary: !hasRoots,
          onPressed: () async {
            await Navigator.of(context).push<bool>(
              FixturePageRoute<bool>(
                context: context,
                builder: (_) => const StudySessionPage(
                  mode: StudyMode.words,
                  title: '单词学习',
                  contextLabel: '全部单词',
                ),
              ),
            );
            onStudyReturned?.call();
          },
        ),
      const SizedBox(height: 16),
      Text(
        '本地词库已就绪 · 学习记录保存在本机。',
        style: text.textStyle.copyWith(
          color: FixtureTokens.secondary(context),
          height: 1.4,
        ),
      ),
      const SizedBox(height: 12),
      Wrap(
        spacing: 20,
        runSpacing: 8,
        children: [
          if (hasRoots)
            CupertinoButton(
              padding: EdgeInsets.zero,
              onPressed:
                  onBrowseRoots ??
                  () => Navigator.of(context).push<void>(
                    FixturePageRoute<void>(
                      context: context,
                      builder: (_) => const RootCatalogPage(),
                    ),
                  ),
              child: Text(
                '浏览词根  ›',
                style: TextStyle(color: FixtureTokens.accent(context)),
              ),
            ),
          if (hasWords)
            CupertinoButton(
              padding: EdgeInsets.zero,
              onPressed:
                  onBrowseWords ??
                  () => Navigator.of(context).push<void>(
                    FixturePageRoute<void>(
                      context: context,
                      builder: (_) => const WordCatalogPage(),
                    ),
                  ),
              child: Text(
                '浏览单词  ›',
                style: TextStyle(color: FixtureTokens.accent(context)),
              ),
            ),
        ],
      ),
    ],
  };
}

/// Real-catalog-aware home page wired to ADR-029 providers:
/// `abandonStaleSessionsProvider`, `getCatalogOverviewProvider`, and
/// `findResumableSessionProvider`.
class CatalogHomePage extends ConsumerStatefulWidget {
  const CatalogHomePage({
    super.key,
    this.onBrowseRoots,
    this.onBrowseWords,
    this.onOpenPreviewTools,
  });

  final VoidCallback? onBrowseRoots;
  final VoidCallback? onBrowseWords;
  final VoidCallback? onOpenPreviewTools;

  @override
  ConsumerState<CatalogHomePage> createState() => _CatalogHomePageState();
}

class _CatalogHomePageState extends ConsumerState<CatalogHomePage> {
  HomeCatalogState _state = const HomeCatalogLoading();
  ResumableSession? _resumableSession;
  bool _recoveryBusy = false;
  String? _recoveryError;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _loadHomeState();
  }

  Future<void> _loadHomeState() async {
    final generation = ++_generation;
    setState(() {
      _state = const HomeCatalogLoading();
      _recoveryError = null;
    });

    // Clean up stale orphan sessions (>24h) idempotently; failure does not
    // block read-only overview or recovery checks.
    try {
      await ref.read(abandonStaleSessionsProvider)();
    } catch (_) {
      // Ignore cleanup errors to keep home loading resilient.
    }

    try {
      final results = await Future.wait<Object>([
        ref.read(getCatalogOverviewProvider)(),
        ref.read(findResumableSessionProvider)(),
      ]);
      if (!mounted || generation != _generation) return;

      final overviewResult = results[0] as Result<CatalogOverview>;
      final resumableResult = results[1] as Result<ResumableSession?>;

      switch (overviewResult) {
        case Failure<CatalogOverview>():
          setState(() {
            _state = const HomeCatalogError();
            _resumableSession = null;
          });
          return;
        case Success<CatalogOverview>(:final value):
          final hasContent = value.rootCount > 0 || value.wordCount > 0;
          setState(() {
            _state = hasContent
                ? HomeCatalogReady(
                    hasRoots: value.rootCount > 0,
                    hasWords: value.wordCount > 0,
                  )
                : const HomeCatalogEmpty();
            _resumableSession = switch (resumableResult) {
              Success<ResumableSession?>(:final value) => value,
              Failure<ResumableSession?>() => null,
            };
          });
      }
    } catch (_) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _state = const HomeCatalogError();
        _resumableSession = null;
      });
    }
  }

  Future<void> _resumeSession() async {
    final resumed = _resumableSession;
    if (_recoveryBusy || resumed == null) return;
    final mode = resumed.session.mode;
    await Navigator.of(context).push<bool>(
      FixturePageRoute<bool>(
        context: context,
        builder: (_) => StudySessionPage(
          mode: mode,
          resumableSession: resumed,
          title: mode == StudyMode.roots ? '词根学习' : '单词学习',
          contextLabel: mode == StudyMode.roots ? '全部词根' : '全部单词',
        ),
      ),
    );
    if (!mounted) return;
    await _loadHomeState();
  }

  Future<void> _abandonAndRestartSession() async {
    final resumed = _resumableSession;
    if (_recoveryBusy || resumed == null) return;

    setState(() {
      _recoveryBusy = true;
      _recoveryError = null;
    });

    try {
      final result = await ref.read(abandonSessionProvider)(resumed.session.id);
      if (!mounted) return;
      switch (result) {
        case Failure<SessionSummary>():
          setState(() {
            _recoveryBusy = false;
            _recoveryError = '放弃上次会话失败，请重试。';
          });
          return;
        case Success<SessionSummary>():
          final mode = resumed.session.mode;
          setState(() {
            _recoveryBusy = false;
            _resumableSession = null;
            _recoveryError = null;
          });
          await Navigator.of(context).push<bool>(
            FixturePageRoute<bool>(
              context: context,
              builder: (_) => StudySessionPage(
                mode: mode,
                title: mode == StudyMode.roots ? '词根学习' : '单词学习',
                contextLabel: mode == StudyMode.roots ? '全部词根' : '全部单词',
              ),
            ),
          );
          if (!mounted) return;
          await _loadHomeState();
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _recoveryBusy = false;
        _recoveryError = '放弃上次会话失败，请重试。';
      });
    }
  }

  @override
  Widget build(BuildContext context) => LearnerHomeView(
    state: _state,
    resumableSession: _resumableSession,
    recoveryBusy: _recoveryBusy,
    recoveryError: _recoveryError,
    onRetry: _loadHomeState,
    onResumeSession: _resumeSession,
    onAbandonAndRestartSession: _abandonAndRestartSession,
    onStudyReturned: _loadHomeState,
    onBrowseRoots: widget.onBrowseRoots,
    onBrowseWords: widget.onBrowseWords,
    onOpenPreviewTools: widget.onOpenPreviewTools,
  );
}
