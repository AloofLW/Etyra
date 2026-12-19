import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/composition/providers.dart';
import '../../shared/domain/content_types.dart';
import '../../shared/domain/result.dart';
import '../../shared/domain/source_ref.dart';
import '../../study/domain/study_models.dart';
import '../../study/presentation/study_session_page.dart';
import '../../words/domain/word.dart';
import '../../words/presentation/word_catalog_page.dart';
import '../domain/root.dart';
import 'root_catalog_page.dart';
import 'widgets/fixture_widgets.dart';

/// Returns the Chinese display label for an [AffixKind].
String affixKindLabel(AffixKind kind) => switch (kind) {
  AffixKind.prefix => '前缀',
  AffixKind.suffix => '后缀',
  AffixKind.other => '复合词缀',
  AffixKind.unknown => '未分类',
};

String _verificationLabel(VerificationStatus status) => switch (status) {
  VerificationStatus.verified => '已核验',
  VerificationStatus.unverified => '待核验',
  VerificationStatus.disputed => '存在争议',
};

/// Presentation-only detail view model reusing existing domain entities.
final class AffixDetailViewData {
  AffixDetailViewData({
    required this.affix,
    required Iterable<Word> words,
    required Iterable<Root> roots,
    required Iterable<WordComponent> components,
  }) : words = List.unmodifiable(words),
       roots = List.unmodifiable(roots),
       components = List.unmodifiable(components);

  final Affix affix;
  final List<Word> words;
  final List<Root> roots;
  final List<WordComponent> components;
}

/// Reusable ADR-023 affix catalog list with search, prefix/suffix filter,
/// loading/empty/error states, and pagination. Never adds TTS to affix fragments.
class AffixCatalogListView extends StatefulWidget {
  const AffixCatalogListView({
    super.key,
    required this.affixes,
    this.selectedKind,
    this.query = '',
    this.loading = false,
    this.loadingMore = false,
    this.hasMore = false,
    this.errorMessage,
    this.onQueryChanged,
    this.onSelectKind,
    this.onRetry,
    this.onLoadMore,
    this.onSelectAffix,
  });

  final List<Affix> affixes;
  final AffixKind? selectedKind;
  final String query;
  final bool loading;
  final bool loadingMore;
  final bool hasMore;
  final String? errorMessage;
  final ValueChanged<String>? onQueryChanged;
  final ValueChanged<AffixKind?>? onSelectKind;
  final VoidCallback? onRetry;
  final VoidCallback? onLoadMore;
  final ValueChanged<Affix>? onSelectAffix;

  @override
  State<AffixCatalogListView> createState() => _AffixCatalogListViewState();
}

class _AffixCatalogListViewState extends State<AffixCatalogListView> {
  late final TextEditingController _searchController;

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController(text: widget.query);
  }

  @override
  void didUpdateWidget(covariant AffixCatalogListView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.query != _searchController.text) {
      _searchController.value = TextEditingValue(
        text: widget.query,
        selection: TextSelection.collapsed(offset: widget.query.length),
      );
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  String get _selectedSegment => switch (widget.selectedKind) {
    AffixKind.prefix => 'prefix',
    AffixKind.suffix => 'suffix',
    _ => 'all',
  };

  void _onSegmentChanged(String? value) {
    final nextKind = switch (value) {
      'prefix' => AffixKind.prefix,
      'suffix' => AffixKind.suffix,
      _ => null,
    };
    if (nextKind != widget.selectedKind) {
      widget.onSelectKind?.call(nextKind);
    }
  }

  @override
  Widget build(BuildContext context) {
    final secondary = FixtureTokens.secondary(context);
    final isFiltered =
        widget.query.trim().isNotEmpty || widget.selectedKind != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: FixtureTokens.gap,
      children: [
        CupertinoSearchTextField(
          controller: _searchController,
          placeholder: '搜索词缀或释义',
          onChanged: widget.onQueryChanged,
        ),
        CupertinoSlidingSegmentedControl<String>(
          groupValue: _selectedSegment,
          onValueChanged: _onSegmentChanged,
          children: const {
            'all': Padding(
              padding: EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              child: Text('全部'),
            ),
            'prefix': Padding(
              padding: EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              child: Text('前缀'),
            ),
            'suffix': Padding(
              padding: EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              child: Text('后缀'),
            ),
          },
        ),
        if (widget.loading)
          _AffixStatusPanel(
            title: '正在加载词缀',
            loading: true,
          )
        else if (widget.errorMessage != null)
          _AffixStatusPanel(
            title: widget.errorMessage!,
            onRetry: widget.onRetry,
          )
        else if (widget.affixes.isEmpty)
          _AffixStatusPanel(
            title: isFiltered ? '未找到匹配的词缀' : '暂无词缀内容',
            message: isFiltered ? '试试更换关键词或切换筛选类别。' : '本地词库尚未包含词缀条目。',
          )
        else ...[
          for (final affix in widget.affixes)
            CatalogListCard(
              semanticsLabel:
                  '查看${affixKindLabel(affix.kind)} ${affix.form}，${affix.meaning}',
              onTap: () => widget.onSelectAffix?.call(affix),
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
                        affix.form,
                        style: CupertinoTheme.of(context)
                            .textTheme
                            .navTitleTextStyle
                            .copyWith(fontWeight: FontWeight.bold),
                      ),
                      Text(
                        affixKindLabel(affix.kind),
                        style: TextStyle(
                          color: FixtureTokens.accent(context),
                          fontWeight: FixtureTypography.bodyWeight,
                        ),
                      ),
                    ],
                  ),
                  Text(affix.meaning),
                  Text(
                    _verificationLabel(affix.verificationStatus),
                    style: TextStyle(color: secondary),
                  ),
                ],
              ),
            ),
          if (widget.loadingMore)
            const _AffixStatusPanel(title: '正在加载更多', loading: true),
          if (widget.hasMore && !widget.loadingMore)
            FixtureAction(label: '加载更多', onPressed: widget.onLoadMore),
        ],
      ],
    );
  }
}

/// Reusable ADR-023 affix detail view displaying affix info, sources,
/// linked words, optional co-occurring roots, and practice action.
/// Never adds TTS buttons to affix fragments.
class AffixDetailView extends StatelessWidget {
  const AffixDetailView({
    super.key,
    required this.data,
    this.onOpenWord,
    this.onOpenRoot,
    this.onStartWordPractice,
  });

  final AffixDetailViewData data;
  final ValueChanged<Word>? onOpenWord;
  final ValueChanged<Root>? onOpenRoot;
  final ValueChanged<List<Word>>? onStartWordPractice;

  @override
  Widget build(BuildContext context) {
    final affix = data.affix;
    final secondary = FixtureTokens.secondary(context);
    final accent = FixtureTokens.accent(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: FixtureTokens.gap,
      children: [
        Semantics(
          header: true,
          child: Text(
            affix.form,
            style: CupertinoTheme.of(context).textTheme.navLargeTitleTextStyle
                .copyWith(fontWeight: FixtureTypography.headingWeight),
          ),
        ),
        Wrap(
          spacing: 12,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              affixKindLabel(affix.kind),
              style: TextStyle(
                color: accent,
                fontWeight: FixtureTypography.bodyWeight,
              ),
            ),
            Text(
              _verificationLabel(affix.verificationStatus),
              style: TextStyle(color: secondary),
            ),
          ],
        ),
        Text(affix.meaning),
        if (data.words.isNotEmpty)
          FixtureAction(
            label: '学习关联单词（${data.words.length} 个）',
            primary: true,
            onPressed: onStartWordPractice == null
                ? null
                : () => onStartWordPractice!(data.words),
          ),
        const FixtureHeading('来源与许可'),
        if (affix.sources.isEmpty)
          Text('暂无可追溯来源。', style: TextStyle(color: secondary))
        else
          FixturePanel(
            children: [
              for (final source in affix.sources)
                Text(_formatSource(source), style: TextStyle(color: secondary)),
            ],
          ),
        const FixtureHeading('关联单词'),
        if (data.words.isEmpty)
          Text('暂无已核验的关联单词。', style: TextStyle(color: secondary))
        else
          for (final word in data.words)
            CatalogListCard(
              semanticsLabel: '查看单词 ${word.word}',
              onTap: () => onOpenWord?.call(word),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 4,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 2,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        word.word,
                        style: CupertinoTheme.of(context)
                            .textTheme
                            .navTitleTextStyle
                            .copyWith(fontWeight: FontWeight.bold),
                      ),
                      if (word.partOfSpeech != null &&
                          word.partOfSpeech!.trim().isNotEmpty)
                        Text(
                          word.partOfSpeech!,
                          style: TextStyle(color: secondary),
                        ),
                    ],
                  ),
                  Text(_primaryWordMeaning(word)),
                ],
              ),
            ),
        if (data.roots.isNotEmpty) ...[
          const FixtureHeading('常搭配词根'),
          for (final root in data.roots)
            CatalogListCard(
              semanticsLabel: '查看词根 ${root.displayForm}',
              onTap: () => onOpenRoot?.call(root),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 4,
                children: [
                  Text(
                    root.displayForm,
                    style: CupertinoTheme.of(context)
                        .textTheme
                        .navTitleTextStyle
                        .copyWith(fontWeight: FontWeight.bold),
                  ),
                  Text(root.meaning, style: TextStyle(color: secondary)),
                ],
              ),
            ),
        ],
      ],
    );
  }

  String _primaryWordMeaning(Word word) {
    final translation = word.translation?.trim();
    if (translation != null && translation.isNotEmpty) {
      return translation;
    }
    return word.definition;
  }

  String _formatSource(SourceRef source) => [
    source.title,
    if (source.publisher != null && source.publisher!.isNotEmpty)
      source.publisher!,
    if (source.edition != null && source.edition!.isNotEmpty) source.edition!,
    if (source.locator != null && source.locator!.isNotEmpty) source.locator!,
    if (source.url != null && source.url!.isNotEmpty) source.url!,
    if (source.licenseName != null && source.licenseName!.isNotEmpty)
      source.licenseName!,
    if (source.licenseUrl != null && source.licenseUrl!.isNotEmpty)
      source.licenseUrl!,
    if (source.attributionText != null && source.attributionText!.isNotEmpty)
      source.attributionText!,
  ].join(' · ');
}

class _AffixStatusPanel extends StatelessWidget {
  const _AffixStatusPanel({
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
  Widget build(BuildContext context) {
    final secondary = FixtureTokens.secondary(context);
    return FixturePanel(
      children: [
        if (loading && !MediaQuery.disableAnimationsOf(context))
          const ExcludeSemantics(child: CupertinoActivityIndicator()),
        Semantics(
          liveRegion: true,
          child: FixtureHeading(title),
        ),
        if (message != null) Text(message!, style: TextStyle(color: secondary)),
        if (onRetry != null)
          FixtureAction(label: '重试', primary: true, onPressed: onRetry),
      ],
    );
  }
}

/// Pushed affix detail page backed by `getAffixDetailProvider`.
class AffixCatalogDetailPage extends ConsumerStatefulWidget {
  const AffixCatalogDetailPage({super.key, required this.affixId});

  final String affixId;

  @override
  ConsumerState<AffixCatalogDetailPage> createState() =>
      _AffixCatalogDetailPageState();
}

class _AffixCatalogDetailPageState
    extends ConsumerState<AffixCatalogDetailPage> {
  bool _loading = true;
  String? _errorMessage;
  AffixDetail? _detail;
  int? _lastOwnRevision;

  @override
  void initState() {
    super.initState();
    _loadDetail();
  }

  Future<void> _loadDetail() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _errorMessage = null;
      });
    }
    try {
      final result = await ref.read(getAffixDetailProvider)(widget.affixId);
      if (!mounted) return;
      setState(() {
        _loading = false;
        switch (result) {
          case Success<AffixDetail>(:final value):
            _detail = value;
          case Failure<AffixDetail>(:final error)
              when error.kind == FailureKind.notFound:
            _errorMessage = '未找到该词缀';
          case Failure<AffixDetail>():
            _errorMessage = '词缀详情暂时无法加载';
        }
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _errorMessage = '词缀详情暂时无法加载';
      });
    }
  }

  void _bumpStudyDataRevision() {
    _lastOwnRevision = ref.read(studyDataRevisionProvider) + 1;
    ref.read(studyDataRevisionProvider.notifier).bump();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<int>(studyDataRevisionProvider, (prev, next) {
      if (next == _lastOwnRevision || prev == next) return;
      _loadDetail();
    });

    return FixtureScaffold(
      title: '词缀详情',
      leading: Semantics(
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
      ),
      children: [
        if (_loading)
          const _AffixStatusPanel(title: '正在加载词缀详情', loading: true)
        else if (_errorMessage != null || _detail == null)
          _AffixStatusPanel(
            title: _errorMessage ?? '词缀详情暂时无法加载',
            onRetry: _loadDetail,
          )
        else
          AffixDetailView(
            data: AffixDetailViewData(
              affix: _detail!.affix,
              words: _detail!.words,
              roots: _detail!.roots,
              components: _detail!.components,
            ),
            onOpenWord: (word) => Navigator.of(context).push<void>(
              FixturePageRoute<void>(
                context: context,
                builder: (_) => WordCatalogDetailPage(wordId: word.id),
              ),
            ),
            onOpenRoot: (root) => Navigator.of(context).push<void>(
              FixturePageRoute<void>(
                context: context,
                builder: (_) => RootCatalogDetailPage(rootId: root.id),
              ),
            ),
            onStartWordPractice: (words) async {
              await Navigator.of(context).push<bool>(
                FixturePageRoute<bool>(
                  context: context,
                  builder: (_) => StudySessionPage(
                    mode: StudyMode.words,
                    contentIds: [for (final word in words) word.id],
                    title: '单词学习',
                    contextLabel: '${_detail!.affix.form} 关联单词',
                  ),
                ),
              );
              if (mounted) _bumpStudyDataRevision();
            },
          ),
      ],
    );
  }
}
