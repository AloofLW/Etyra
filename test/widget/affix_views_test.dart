import 'package:etyra/features/roots/domain/root.dart';
import 'package:etyra/features/roots/presentation/affix_views.dart';
import 'package:etyra/features/roots/presentation/widgets/fixture_widgets.dart';
import 'package:etyra/features/shared/domain/content_types.dart';
import 'package:etyra/features/shared/domain/source_ref.dart';
import 'package:etyra/features/words/domain/word.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';

final _sampleSource = SourceRef(
  id: 'src-wikt',
  title: 'English Wiktionary',
  locator: 'oldid=123456',
  url: 'https://en.wiktionary.org/wiki/re-',
  licenseName: 'CC BY-SA 4.0',
  attributionText: 'Wiktionary Contributors (CC BY-SA 4.0)',
);

Affix _prefixRe() => Affix(
  id: 'affix.prefix.re',
  form: 're-',
  kind: AffixKind.prefix,
  meaning: '再；重新；回',
  verificationStatus: VerificationStatus.verified,
  sources: [_sampleSource],
);

Affix _suffixMent() => Affix(
  id: 'affix.suffix.ment',
  form: '-ment',
  kind: AffixKind.suffix,
  meaning: '……的行为或结果',
  verificationStatus: VerificationStatus.unverified,
  sources: [_sampleSource],
);

Root _rootAct() => Root(
  id: 'root.act',
  lemma: 'act',
  displayForm: 'act-',
  language: 'Latin',
  meaning: 'do, drive',
  verificationStatus: VerificationStatus.verified,
  sources: [_sampleSource],
);

Word _wordReact() => Word(
  id: 'word.react',
  word: 'react',
  normalizedWord: 'react',
  partOfSpeech: 'v.',
  definition: 'respond or behave in a particular way',
  translation: '反应；回应',
  sources: [_sampleSource],
);

Widget _wrapScaffold(Widget child) => CupertinoApp(
  home: FixtureScaffold(title: '词缀', children: [child]),
);

void main() {
  testWidgets('AffixCatalogListView 覆盖加载、空库、筛选无命中与错误重试态', (tester) async {
    var retryCalls = 0;

    // Loading state
    await tester.pumpWidget(
      _wrapScaffold(
        const AffixCatalogListView(affixes: [], loading: true),
      ),
    );
    await tester.pump();
    expect(find.text('正在加载词缀'), findsOneWidget);

    // Empty catalog
    await tester.pumpWidget(
      _wrapScaffold(const AffixCatalogListView(affixes: [])),
    );
    await tester.pumpAndSettle();
    expect(find.text('暂无词缀内容'), findsOneWidget);

    // Empty filtered result
    await tester.pumpWidget(
      _wrapScaffold(
        const AffixCatalogListView(
          affixes: [],
          selectedKind: AffixKind.prefix,
          query: 'zzz',
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('未找到匹配的词缀'), findsOneWidget);

    // Error state with retry
    await tester.pumpWidget(
      _wrapScaffold(
        AffixCatalogListView(
          affixes: const [],
          errorMessage: '词缀暂时无法加载',
          onRetry: () => retryCalls++,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('词缀暂时无法加载'), findsOneWidget);
    await tester.tap(find.text('重试'));
    await tester.pumpAndSettle();
    expect(retryCalls, 1);
  });

  testWidgets('AffixCatalogListView 支持搜索、前缀/后缀筛选、卡片点击与加载更多且无朗读按钮', (
    tester,
  ) async {
    String? latestQuery;
    AffixKind? latestKind;
    Affix? selectedAffix;
    var loadMoreCalls = 0;

    await tester.pumpWidget(
      _wrapScaffold(
        AffixCatalogListView(
          affixes: [_prefixRe(), _suffixMent()],
          hasMore: true,
          onQueryChanged: (q) => latestQuery = q,
          onSelectKind: (k) => latestKind = k,
          onSelectAffix: (a) => selectedAffix = a,
          onLoadMore: () => loadMoreCalls++,
        ),
      ),
    );
    await tester.pumpAndSettle();

    // No TTS button on affix fragments.
    expect(find.byIcon(CupertinoIcons.volume_up), findsNothing);
    expect(find.text('re-'), findsOneWidget);
    expect(find.text('-ment'), findsOneWidget);
    expect(find.text('待核验'), findsOneWidget);

    await tester.enterText(find.byType(CupertinoSearchTextField), 're');
    await tester.pumpAndSettle();
    expect(latestQuery, 're');

    await tester.tap(find.text('前缀').first);
    await tester.pumpAndSettle();
    expect(latestKind, AffixKind.prefix);

    await tester.tap(find.text('re-'));
    await tester.pumpAndSettle();
    expect(selectedAffix?.id, 'affix.prefix.re');

    await tester.ensureVisible(find.text('加载更多'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('加载更多'));
    await tester.pumpAndSettle();
    expect(loadMoreCalls, 1);
  });

  testWidgets('AffixDetailView 展示来源署名、关联词/词根跳转与练习回调', (tester) async {
    Word? openedWord;
    Root? openedRoot;
    List<Word>? practicedWords;

    await tester.pumpWidget(
      _wrapScaffold(
        AffixDetailView(
          data: AffixDetailViewData(
            affix: _prefixRe(),
            words: [_wordReact()],
            roots: [_rootAct()],
            components: const [],
          ),
          onOpenWord: (w) => openedWord = w,
          onOpenRoot: (r) => openedRoot = r,
          onStartWordPractice: (words) => practicedWords = words,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byIcon(CupertinoIcons.volume_up), findsNothing);
    expect(find.text('re-'), findsOneWidget);
    expect(find.text('前缀'), findsOneWidget);
    expect(find.textContaining('English Wiktionary'), findsOneWidget);
    expect(find.textContaining('CC BY-SA 4.0'), findsOneWidget);

    await tester.tap(find.text('学习关联单词（1 个）'));
    await tester.pumpAndSettle();
    expect(practicedWords?.length, 1);
    expect(practicedWords?.first.id, 'word.react');

    await tester.scrollUntilVisible(find.text('react'), 250);
    await tester.ensureVisible(find.text('react'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('react'));
    await tester.pumpAndSettle();
    expect(openedWord?.id, 'word.react');

    await tester.scrollUntilVisible(find.text('act-'), 250);
    await tester.ensureVisible(find.text('act-'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('act-'));
    await tester.pumpAndSettle();
    expect(openedRoot?.id, 'root.act');
  });

  testWidgets('AffixDetailView 空关联词诚实提示，且深色模式 + 2x 大字号不溢出', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      tester.platformDispatcher.clearTextScaleFactorTestValue();
      tester.platformDispatcher.clearPlatformBrightnessTestValue();
    });

    await tester.pumpWidget(
      _wrapScaffold(
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: FixtureTokens.gap,
          children: [
            AffixCatalogListView(
              affixes: [_prefixRe()],
              selectedKind: AffixKind.prefix,
            ),
            AffixDetailView(
              data: AffixDetailViewData(
                affix: _suffixMent(),
                words: const [],
                roots: const [],
                components: const [],
              ),
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.bySemanticsLabel(RegExp('查看前缀 re-，再；重新；回')),
      findsOneWidget,
    );
    await tester.ensureVisible(find.text('暂无已核验的关联单词。'));
    await tester.pumpAndSettle();
    expect(find.text('暂无已核验的关联单词。'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('affixKindLabel 中文映射', () {
    expect(affixKindLabel(AffixKind.prefix), '前缀');
    expect(affixKindLabel(AffixKind.suffix), '后缀');
    expect(affixKindLabel(AffixKind.other), '复合词缀');
    expect(affixKindLabel(AffixKind.unknown), '未分类');
  });
}
