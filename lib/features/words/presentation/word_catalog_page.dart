import 'dart:async';

import 'package:flutter/cupertino.dart' hide Page;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/composition/pronunciation_gateway.dart';
import '../../../app/composition/providers.dart';
import '../../review/domain/review_models.dart';
import '../../roots/domain/root.dart';
import '../../roots/presentation/affix_views.dart';
import '../../roots/presentation/root_catalog_page.dart';
import '../../roots/presentation/widgets/fixture_widgets.dart';
import '../../shared/domain/content_types.dart';
import '../../shared/domain/page.dart';
import '../../shared/domain/result.dart';
import '../../shared/domain/source_ref.dart';
import '../../study/domain/study_models.dart';
import '../../study/presentation/study_session_page.dart';
import '../domain/word.dart';
import '../domain/word_detail.dart';
import '../domain/word_repository.dart';
import 'pronunciation_views.dart';

final _wordsProvider = FutureProvider.autoDispose
    .family<Result<Page<Word>>, String?>(
      (ref, startsWith) =>
          ref.watch(listWordsProvider)(startsWith: startsWith),
    );

final _wordInitialLettersProvider =
    FutureProvider.autoDispose<Result<List<String>>>((ref) {
      final repo = ref.watch(wordRepositoryProvider);
      if (repo is! WordIndexRepository) {
        return Future.value(const Success<List<String>>([]));
      }
      return ref.watch(listWordInitialLettersProvider)();
    });

final _wordDetailProvider = FutureProvider.autoDispose
    .family<Result<WordDetail>, String>(
      (ref, id) => ref.watch(getWordDetailProvider)(id),
    );
final _wordLearningStateProvider = FutureProvider.autoDispose
    .family<Result<LearningState>, String>(
      (ref, id) => ref.watch(getLearningStateProvider)(ContentType.word, id),
    );

/// Real local catalog; this page never falls back to demonstration content.
class WordCatalogPage extends ConsumerStatefulWidget {
  const WordCatalogPage({super.key});

  @override
  ConsumerState<WordCatalogPage> createState() => _WordCatalogPageState();
}

class _WordCatalogPageState extends ConsumerState<WordCatalogPage> {
  final _additional = <Word>[];
  String? _selectedInitial;
  String? _scrubLetter;
  String? _nextCursor;
  bool _hasAdditionalPage = false;
  bool _loadingMore = false;
  bool _moreFailed = false;
  int _generation = 0;
  int? _lastOwnRevision;

  void _retry() {
    setState(() {
      _generation++;
      _additional.clear();
      _nextCursor = null;
      _hasAdditionalPage = false;
      _loadingMore = false;
      _moreFailed = false;
    });
    ref.invalidate(_wordsProvider(_selectedInitial));
    ref.invalidate(_wordInitialLettersProvider);
  }

  void _selectInitial(String? letter) {
    final normalized = letter == _selectedInitial ? null : letter;
    if (normalized == _selectedInitial) return;
    setState(() {
      _selectedInitial = normalized;
      _generation++;
      _additional.clear();
      _nextCursor = null;
      _hasAdditionalPage = false;
      _loadingMore = false;
      _moreFailed = false;
    });
  }

  Future<void> _loadMore(String cursor) async {
    if (_loadingMore) return;
    final generation = _generation;
    final activeInitial = _selectedInitial;
    setState(() {
      _loadingMore = true;
      _moreFailed = false;
    });
    try {
      final result = await ref.read(listWordsProvider)(
        startsWith: activeInitial,
        cursor: cursor,
      );
      if (!mounted || generation != _generation) return;
      setState(() {
        _loadingMore = false;
        switch (result) {
          case Success<Page<Word>>(:final value):
            _additional.addAll(value.items);
            _nextCursor = value.nextCursor;
            _hasAdditionalPage = true;
          case Failure<Page<Word>>():
            _moreFailed = true;
        }
      });
    } catch (_) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _loadingMore = false;
        _moreFailed = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<int>(studyDataRevisionProvider, (prev, next) {
      if (next == _lastOwnRevision || prev == next) return;
      _lastOwnRevision = next;
      _retry();
    });
    final wordsState = ref.watch(_wordsProvider(_selectedInitial));
    final initialsState = ref.watch(_wordInitialLettersProvider);
    final availableInitials = initialsState.when(
      data: (result) => switch (result) {
        Success<List<String>>(:final value) => value.toSet(),
        Failure<List<String>>() => const <String>{},
      },
      loading: () => const <String>{},
      error: (_, _) => const <String>{},
    );

    final items = wordsState.when(
      skipLoadingOnRefresh: false,
      loading: () => const [_WordMessage(title: '正在加载单词', loading: true)],
      error: (_, _) => [_WordMessage(title: '单词暂时无法加载', onRetry: _retry)],
      data: (result) => switch (result) {
        Failure<Page<Word>>() => [
          _WordMessage(title: '单词暂时无法加载', onRetry: _retry),
        ],
        Success<Page<Word>>(:final value) => _list(value),
      },
    );

    final showAlphaBar =
        availableInitials.isNotEmpty &&
        !wordsState.isLoading &&
        wordsState.hasValue;

    return CupertinoTheme(
      data: FixtureTypography.theme(context),
      child: CupertinoPageScaffold(
        backgroundColor: FixtureTokens.background(context),
        navigationBar: CupertinoNavigationBar(
          middle: const Text('单词'),
          border: null,
          backgroundColor: FixtureTokens.background(context),
          automaticallyImplyLeading: false,
          leading: Navigator.of(context).canPop()
              ? Semantics(
                  button: true,
                  label: '返回',
                  child: CupertinoButton(
                    padding: EdgeInsets.zero,
                    onPressed: () => Navigator.of(context).pop(),
                    child: ExcludeSemantics(
                      child: Text(
                        '返回',
                        style: TextStyle(color: FixtureTokens.accent(context)),
                      ),
                    ),
                  ),
                )
              : null,
        ),
        child: DefaultTextStyle.merge(
          style: FixtureTypography.theme(context).textTheme.textStyle,
          child: SafeArea(
            child: Stack(
              children: [
                ListView.separated(
                  padding: EdgeInsets.fromLTRB(
                    FixtureTokens.gap,
                    FixtureTokens.gap,
                    showAlphaBar ? 38 : FixtureTokens.gap,
                    FixtureTokens.gap,
                  ),
                  itemCount: items.length,
                  separatorBuilder: (_, _) =>
                      const SizedBox(height: FixtureTokens.gap),
                  itemBuilder: (_, index) => items[index],
                ),
                if (showAlphaBar)
                  Positioned(
                    top: 6,
                    bottom: 6,
                    right: 4,
                    child: _AlphabetIndexBar(
                      availableLetters: availableInitials,
                      selectedLetter: _selectedInitial,
                      scrubLetter: _scrubLetter,
                      onSelect: (letter) {
                        HapticFeedback.selectionClick();
                        _selectInitial(letter);
                      },
                      onScrubChanged: (letter) {
                        if (letter != _scrubLetter) {
                          if (letter != null) {
                            HapticFeedback.selectionClick();
                          }
                          setState(() => _scrubLetter = letter);
                        }
                      },
                      onScrubCommitted: (letter) {
                        setState(() => _scrubLetter = null);
                        if (letter == _AlphabetIndexBar.allToken) {
                          if (_selectedInitial != null) {
                            _selectInitial(null);
                          }
                        } else if (letter != null &&
                            letter != _selectedInitial) {
                          _selectInitial(letter);
                        }
                      },
                    ),
                  ),
                if (_scrubLetter != null)
                  Positioned(
                    right: 46,
                    top: 0,
                    bottom: 0,
                    child: IgnorePointer(
                      child: Center(
                        child: _ScrubBubble(
                          label: _scrubLetter == _AlphabetIndexBar.allToken
                              ? '全'
                              : _scrubLetter!,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _list(Page<Word> page) {
    final words = [...page.items, ..._additional];
    final cursor = _hasAdditionalPage ? _nextCursor : page.nextCursor;
    if (words.isEmpty && cursor == null) {
      if (_selectedInitial != null) {
        return [
          _FilterHeader(
            letter: _selectedInitial!,
            onClear: () => _selectInitial(null),
          ),
          _WordMessage(
            title: '暂无 $_selectedInitial 开头的单词',
            message: '可切换其他首字母或恢复全部列表。',
          ),
        ];
      }
      return const [_WordMessage(title: '暂无单词内容', message: '本地词库目前为空。')];
    }
    return [
      if (_selectedInitial != null)
        _FilterHeader(
          letter: _selectedInitial!,
          onClear: () => _selectInitial(null),
        ),
      for (final word in words)
        CatalogListCard(
          semanticsLabel: '查看 ${word.word}',
          onTap: () => Navigator.of(context).push<void>(
            FixturePageRoute<void>(
              context: context,
              builder: (_) => WordCatalogDetailPage(wordId: word.id),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 6,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    word.word,
                    style: CupertinoTheme.of(context).textTheme.navTitleTextStyle
                        .copyWith(fontWeight: FontWeight.bold),
                  ),
                  if (_hasText(word.partOfSpeech))
                    Text(
                      word.partOfSpeech!,
                      style: TextStyle(
                        color: FixtureTokens.secondary(context),
                        fontWeight: FixtureTypography.bodyWeight,
                      ),
                    ),
                ],
              ),
              Text(
                _hasText(word.translation)
                    ? word.translation!
                    : word.definition,
              ),
              if (_hasText(word.translation) && _hasText(word.definition))
                Text(
                  word.definition,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: FixtureTokens.secondary(context)),
                ),
            ],
          ),
        ),
      if (_loadingMore) const _WordMessage(title: '正在加载更多', loading: true),
      if (_moreFailed) const Text('加载更多失败，请重试。'),
      if (cursor != null && !_loadingMore)
        FixtureAction(
          label: _moreFailed ? '重试加载更多' : '加载更多',
          onPressed: () => _loadMore(cursor),
        ),
    ];
  }
}

class _FilterHeader extends StatelessWidget {
  const _FilterHeader({required this.letter, required this.onClear});
  final String letter;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) => FixturePanel(
    children: [
      Row(
        children: [
          Expanded(
            child: Semantics(
              liveRegion: true,
              child: Text(
                '首字母：$letter',
                style: const TextStyle(
                  fontWeight: FixtureTypography.headingWeight,
                ),
              ),
            ),
          ),
          CupertinoButton(
            padding: EdgeInsets.zero,
            minimumSize: const Size(44, 32),
            onPressed: onClear,
            child: Text(
              '显示全部',
              style: TextStyle(color: FixtureTokens.accent(context)),
            ),
          ),
        ],
      ),
    ],
  );
}

class _ScrubBubble extends StatelessWidget {
  const _ScrubBubble({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Container(
      width: 48,
      height: 48,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: FixtureTokens.warmAction.resolveFrom(context),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: CupertinoColors.white,
          fontSize: 22,
          fontWeight: FontWeight.bold,
        ),
      ),
    ),
  );
}

class _AlphabetIndexBar extends StatefulWidget {
  const _AlphabetIndexBar({
    required this.availableLetters,
    required this.selectedLetter,
    required this.scrubLetter,
    required this.onSelect,
    required this.onScrubChanged,
    required this.onScrubCommitted,
  });

  static const allToken = 'ALL';
  static const _letters = [
    'A',
    'B',
    'C',
    'D',
    'E',
    'F',
    'G',
    'H',
    'I',
    'J',
    'K',
    'L',
    'M',
    'N',
    'O',
    'P',
    'Q',
    'R',
    'S',
    'T',
    'U',
    'V',
    'W',
    'X',
    'Y',
    'Z',
  ];

  final Set<String> availableLetters;
  final String? selectedLetter;
  final String? scrubLetter;
  final ValueChanged<String?> onSelect;
  final ValueChanged<String?> onScrubChanged;
  final ValueChanged<String?> onScrubCommitted;

  @override
  State<_AlphabetIndexBar> createState() => _AlphabetIndexBarState();
}

class _AlphabetIndexBarState extends State<_AlphabetIndexBar> {
  String? _pendingToken;

  String? _tokenAtOffset(double dy, double totalHeight) {
    if (totalHeight <= 0) return null;
    const totalItems = 27; // '全' + 26 letters
    final index = (dy / totalHeight * totalItems).floor().clamp(
      0,
      totalItems - 1,
    );
    if (index == 0) return _AlphabetIndexBar.allToken;
    final letter = _AlphabetIndexBar._letters[index - 1];
    return widget.availableLetters.contains(letter) ? letter : null;
  }

  void _updateScrub(double dy, double barHeight) {
    final token = _tokenAtOffset(dy, barHeight);
    _pendingToken = token;
    widget.onScrubChanged(token);
  }

  @override
  Widget build(BuildContext context) {
    final accent = FixtureTokens.accent(context);
    final secondary = FixtureTokens.secondary(context);
    final disabled = secondary.withValues(alpha: 0.35);

    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.15,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final slotHeight = (constraints.maxHeight / 27).clamp(10.0, 20.0);
          final fontSize = (slotHeight * 0.72).clamp(9.0, 12.0);
          final barHeight = slotHeight * 27;

          return Center(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onVerticalDragStart: (details) {
                _updateScrub(details.localPosition.dy, barHeight);
              },
              onVerticalDragUpdate: (details) {
                _updateScrub(details.localPosition.dy, barHeight);
              },
              onVerticalDragEnd: (_) {
                final committed = _pendingToken ?? widget.scrubLetter;
                _pendingToken = null;
                widget.onScrubCommitted(committed);
              },
              onVerticalDragCancel: () {
                _pendingToken = null;
                widget.onScrubChanged(null);
              },
              child: SizedBox(
                width: 26,
                height: barHeight,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _IndexSlot(
                      height: slotHeight,
                      label: '全',
                      semanticsLabel: '显示全部单词',
                      enabled: true,
                      selected:
                          widget.selectedLetter == null &&
                          widget.scrubLetter == null,
                      fontSize: fontSize,
                      activeColor: accent,
                      normalColor: secondary,
                      disabledColor: disabled,
                      onTap: () => widget.onSelect(null),
                    ),
                    for (final letter in _AlphabetIndexBar._letters)
                      _IndexSlot(
                        height: slotHeight,
                        label: letter,
                        semanticsLabel: '按首字母 $letter 筛选',
                        enabled: widget.availableLetters.contains(letter),
                        selected:
                            widget.scrubLetter == letter ||
                            (widget.scrubLetter == null &&
                                widget.selectedLetter == letter),
                        fontSize: fontSize,
                        activeColor: accent,
                        normalColor: secondary,
                        disabledColor: disabled,
                        onTap: widget.availableLetters.contains(letter)
                            ? () => widget.onSelect(letter)
                            : null,
                      ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _IndexSlot extends StatelessWidget {
  const _IndexSlot({
    required this.height,
    required this.label,
    required this.semanticsLabel,
    required this.enabled,
    required this.selected,
    required this.fontSize,
    required this.activeColor,
    required this.normalColor,
    required this.disabledColor,
    required this.onTap,
  });

  final double height;
  final String label;
  final String semanticsLabel;
  final bool enabled;
  final bool selected;
  final double fontSize;
  final Color activeColor;
  final Color normalColor;
  final Color disabledColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final color = !enabled
        ? disabledColor
        : (selected ? activeColor : normalColor);
    final text = Center(
      child: Text(
        label,
        style: TextStyle(
          fontSize: fontSize,
          height: 1.0,
          color: color,
          fontWeight: selected ? FontWeight.bold : FontWeight.w600,
        ),
      ),
    );

    if (!enabled) {
      return SizedBox(height: height, child: ExcludeSemantics(child: text));
    }

    return Semantics(
      button: true,
      selected: selected,
      label: semanticsLabel,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(height: height, child: ExcludeSemantics(child: text)),
      ),
    );
  }
}

class WordCatalogDetailPage extends ConsumerStatefulWidget {
  const WordCatalogDetailPage({super.key, required this.wordId});
  final String wordId;

  @override
  ConsumerState<WordCatalogDetailPage> createState() =>
      _WordCatalogDetailPageState();
}

class _WordCatalogDetailPageState extends ConsumerState<WordCatalogDetailPage> {
  late final PronunciationGateway _pronunciationGateway;
  bool _pronunciationBusy = false;
  String _accentTag = PronunciationAccent.enUs.bcp47Tag;
  String? _pronunciationError;

  @override
  void initState() {
    super.initState();
    _pronunciationGateway = ref.read(pronunciationGatewayProvider);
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

  @override
  Widget build(BuildContext context) {
    void retry() => ref.invalidate(_wordDetailProvider(widget.wordId));
    return FixtureScaffold(
      title: '单词详情',
      children: ref
          .watch(_wordDetailProvider(widget.wordId))
          .when(
            skipLoadingOnRefresh: false,
            loading: () => const [
              _WordMessage(title: '正在加载单词详情', loading: true),
            ],
            error: (_, _) => [
              _WordMessage(title: '单词详情暂时无法加载', onRetry: retry),
            ],
            data: (result) => switch (result) {
              Failure<WordDetail>(:final error)
                  when error.kind == FailureKind.notFound =>
                [
                  _WordMessage(
                    title: '未找到该单词',
                    message: '内容可能已被移除。',
                    onRetry: retry,
                  ),
                ],
              Failure<WordDetail>() => [
                _WordMessage(title: '单词详情暂时无法加载', onRetry: retry),
              ],
              Success<WordDetail>(:final value) => _detail(context, value),
            },
          ),
    );
  }

  List<Widget> _detail(BuildContext context, WordDetail detail) {
    final word = detail.word;
    final components = detail.components
        .where((item) => item.wordId == word.id)
        .toList();
    final learningState = ref.watch(_wordLearningStateProvider(word.id));
    final stageText = learningState.whenOrNull(
      data: (result) => switch (result) {
        Success<LearningState>(:final value) => _wordLearningStateLabel(value),
        Failure<LearningState>() => null,
      },
    );
    return [
      Semantics(
        header: true,
        child: Text(
          word.word,
          style: CupertinoTheme.of(context).textTheme.navLargeTitleTextStyle
              .copyWith(fontWeight: FixtureTypography.headingWeight),
        ),
      ),
      if (_hasText(word.partOfSpeech)) Text(word.partOfSpeech!),
      Align(
        alignment: Alignment.centerLeft,
        child: WordPronunciationButton(
          word: word.word,
          accentTag: _accentTag,
          busy: _pronunciationBusy,
          onPressed: _pronunciationBusy ? null : () => _speakWord(word.word),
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
      Text(word.definition),
      if (_hasText(word.translation)) Text(word.translation!),
      if (stageText != null)
        Text(
          '学习进度：$stageText',
          style: TextStyle(color: FixtureTokens.secondary(context)),
        ),
      FixtureAction(
        label: '开始学习此单词',
        primary: true,
        onPressed: () async {
          await Navigator.of(context).push<bool>(
            FixturePageRoute<bool>(
              context: context,
              builder: (_) => StudySessionPage(
                mode: StudyMode.words,
                contentIds: [word.id],
                title: '单词学习',
                contextLabel: word.word,
              ),
            ),
          );
          ref.invalidate(_wordLearningStateProvider(word.id));
          ref.read(studyDataRevisionProvider.notifier).bump();
        },
      ),
      const FixtureHeading('单词来源'),
      ..._sources(word.sources),
      const FixtureHeading('构词关系'),
      if (components.isEmpty)
        const Text('暂无明确的构词关系。')
      else ...[
        const Text('仅展示已记录的关系，关系仍需核验。'),
        for (final component in components)
          FixturePanel(
            children: [
              Text(_componentLabel(detail, component)),
              Text(
                '角色：${_role(component.role)} · ${_confidence(component.confidence)}',
              ),
              ..._sources(component.sources, missing: '关系暂无来源。'),
              if (_linkedRoot(detail, component) case final Root linkedRoot)
                FixtureAction(
                  label: '查看词根 ${linkedRoot.displayForm}',
                  onPressed: () => Navigator.of(context).push<void>(
                    FixturePageRoute<void>(
                      context: context,
                      builder: (_) =>
                          RootCatalogDetailPage(rootId: linkedRoot.id),
                    ),
                  ),
                ),
              if (_linkedAffix(detail, component) case final Affix linkedAffix)
                FixtureAction(
                  label: '查看词缀 ${linkedAffix.form}',
                  onPressed: () => Navigator.of(context).push<void>(
                    FixturePageRoute<void>(
                      context: context,
                      builder: (_) =>
                          AffixCatalogDetailPage(affixId: linkedAffix.id),
                    ),
                  ),
                ),
            ],
          ),
      ],
      const FixtureHeading('例句'),
      if (detail.examples.isEmpty)
        const Text('暂无例句。')
      else
        for (final example in detail.examples)
          FixturePanel(
            children: [
              Text(example.sentence),
              if (_hasText(example.translation)) Text(example.translation!),
              ..._sources(example.sources, missing: '例句暂无来源。'),
            ],
          ),
    ];
  }
}

Root? _linkedRoot(WordDetail detail, WordComponent component) {
  if (component.componentType != ComponentType.root) return null;
  for (final root in detail.roots) {
    if (root.id == component.componentId) return root;
  }
  return null;
}

Affix? _linkedAffix(WordDetail detail, WordComponent component) {
  if (component.componentType != ComponentType.affix) return null;
  for (final affix in detail.affixes) {
    if (affix.id == component.componentId) return affix;
  }
  return null;
}

String _componentLabel(WordDetail detail, WordComponent component) {
  switch (component.componentType) {
    case ComponentType.root:
      final roots = detail.roots.where(
        (item) => item.id == component.componentId,
      );
      if (roots.isEmpty) return '关联词根不可用';
      final root = roots.first;
      return '词根：${root.displayForm} · ${_verification(root.verificationStatus)}';
    case ComponentType.affix:
      final affixes = detail.affixes.where(
        (item) => item.id == component.componentId,
      );
      if (affixes.isEmpty) return '关联词缀不可用';
      final affix = affixes.first;
      return '词缀：${affix.form} · ${_verification(affix.verificationStatus)}';
  }
}

String _verification(VerificationStatus status) => switch (status) {
  VerificationStatus.verified => '内容已核验',
  VerificationStatus.unverified => '内容待核验',
  VerificationStatus.disputed => '内容存在争议',
};

String _role(ComponentRole role) => switch (role) {
  ComponentRole.root => '词根',
  ComponentRole.prefix => '前缀',
  ComponentRole.suffix => '后缀',
  ComponentRole.other => '其他',
  ComponentRole.unknown => '未知',
};

String _confidence(double? value) =>
    value == null || !value.isFinite || value < 0 || value > 1
    ? '未提供有效置信度'
    : '记录置信度 ${(value * 100).toStringAsFixed(0)}%（不代表已核验）';

bool _hasText(String? value) => value != null && value.trim().isNotEmpty;

String _wordLearningStateLabel(LearningState state) => switch (state.stage) {
  LearningStage.newItem => '尚未学习',
  LearningStage.learning => '学习中 · 已学 ${state.studyCount} 次',
  LearningStage.learned => '已完成首轮 · 已学 ${state.studyCount} 次（仅表示完成一次主动回忆）',
};

List<Widget> _sources(List<SourceRef> sources, {String missing = '暂无可追溯来源。'}) =>
    [
      if (sources.isEmpty)
        Text(missing)
      else
        for (final source in sources)
          Text(
            [
              source.title,
              if (_hasText(source.publisher)) source.publisher!,
              if (_hasText(source.edition)) source.edition!,
              if (_hasText(source.locator)) source.locator!,
              if (_hasText(source.url)) source.url!,
              if (_hasText(source.licenseName)) source.licenseName!,
              if (_hasText(source.licenseUrl)) source.licenseUrl!,
              if (_hasText(source.attributionText)) source.attributionText!,
            ].join(' · '),
          ),
    ];

class _WordMessage extends StatelessWidget {
  const _WordMessage({
    required this.title,
    this.message,
    this.loading = false,
    this.onRetry,
  });
  final String title;
  final String? message;
  final bool loading;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => FixturePanel(
    children: [
      if (loading && !MediaQuery.disableAnimationsOf(context))
        const ExcludeSemantics(child: CupertinoActivityIndicator()),
      Semantics(liveRegion: true, child: FixtureHeading(title)),
      if (message != null) Text(message!),
      if (onRetry != null)
        FixtureAction(label: '重试', onPressed: onRetry, primary: true),
    ],
  );
}
