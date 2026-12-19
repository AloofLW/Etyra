import 'dart:convert';

import 'package:etyra/app/composition/providers.dart';
import 'package:etyra/database/app_database.dart';
import 'package:etyra/features/content_import/data/drift_content_package_repository.dart';
import 'package:etyra/features/roots/application/affix_queries.dart';
import 'package:etyra/features/roots/domain/affix_repository.dart';
import 'package:etyra/features/roots/domain/root.dart';
import 'package:etyra/features/roots/presentation/affix_views.dart';
import 'package:etyra/features/roots/presentation/root_catalog_page.dart';
import 'package:etyra/features/settings/presentation/settings_page.dart';
import 'package:etyra/features/shared/domain/content_types.dart';
import 'package:etyra/features/shared/domain/page.dart';
import 'package:etyra/features/shared/domain/result.dart';
import 'package:etyra/features/shared/domain/source_ref.dart';
import 'package:flutter/cupertino.dart' hide Page;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/drift_widget_test_support.dart';

String _affixSeedJson({
  String packageId = 'etyra-affix-flow-pack',
  List<Map<String, Object?>>? roots,
  List<Map<String, Object?>>? affixes,
  List<Map<String, Object?>>? words,
  List<Map<String, Object?>>? components,
}) => jsonEncode({
  'format': 'etyra-seed-package',
  'formatVersion': 1,
  'packageId': packageId,
  'version': 1,
  'review': {
    'reviewedBy': 'Etyra Editorial',
    'reviewReference': 'ET-14-TEST',
    'reviewedAt': '2026-12-19T10:00:00Z',
    'approvedForRedistribution': true,
  },
  'sources': [
    {
      'id': 'src-wikt',
      'title': 'English Wiktionary',
      'url': 'https://en.wiktionary.org/wiki/re-',
      'licenseName': 'CC BY-SA 4.0',
      'attributionText': 'Wiktionary Contributors (CC BY-SA 4.0)',
      'redistributionDecision': 'approved_for_redistribution',
    },
  ],
  'roots':
      roots ??
      [
        {
          'id': 'root.act',
          'lemma': 'act',
          'displayForm': 'act-',
          'language': 'Latin',
          'meaning': 'do, drive',
          'originNote': 'Latin agere',
          'reviewStatus': 'approved',
          'verificationStatus': 'verified',
          'sourceIds': ['src-wikt'],
        },
      ],
  'affixes':
      affixes ??
      [
        {
          'id': 'affix.prefix.re',
          'form': 're-',
          'kind': 'prefix',
          'meaning': '再；重新',
          'reviewStatus': 'approved',
          'verificationStatus': 'verified',
          'sourceIds': ['src-wikt'],
        },
        {
          'id': 'affix.suffix.ment',
          'form': '-ment',
          'kind': 'suffix',
          'meaning': '……的行为或结果',
          'reviewStatus': 'approved',
          'verificationStatus': 'verified',
          'sourceIds': ['src-wikt'],
        },
      ],
  'words':
      words ??
      [
        {
          'id': 'word.react',
          'word': 'react',
          'normalizedWord': 'react',
          'partOfSpeech': 'v.',
          'definition': 'respond or behave in a particular way',
          'translation': '反应；回应',
          'pronunciationRef': null,
          'reviewStatus': 'approved',
          'sourceIds': ['src-wikt'],
        },
      ],
  'components':
      components ??
      [
        {
          'wordId': 'word.react',
          'componentType': 'root',
          'componentId': 'root.act',
          'role': 'root',
          'confidence': 0.96,
          'reviewStatus': 'approved',
          'sourceIds': ['src-wikt'],
        },
        {
          'wordId': 'word.react',
          'componentType': 'affix',
          'componentId': 'affix.prefix.re',
          'role': 'prefix',
          'confidence': 0.95,
          'reviewStatus': 'approved',
          'sourceIds': ['src-wikt'],
        },
      ],
  'examples': const <Map<String, Object?>>[],
});

Future<void> _seedAffixCatalog(AppDatabase db) async {
  final res = await DriftContentPackageRepository(
    db,
  ).importPackageJson(_affixSeedJson());
  expect(res, isA<Success<Object>>());
}

final class _FlakyAffixRepository implements AffixRepository {
  int detailCalls = 0;

  @override
  Future<Result<Page<Affix>>> listAffixes({
    String? query,
    AffixKind? kind,
    String? cursor,
    int limit = 30,
  }) async => Success(Page(items: const []));

  @override
  Future<Result<AffixDetail>> getAffixDetail(String affixId) async {
    detailCalls++;
    if (detailCalls == 1) {
      return const Failure(
        DomainFailure(FailureKind.storage, 'storage.read_failed'),
      );
    }
    return Success(
      AffixDetail(
        affix: Affix(
          id: affixId,
          form: 'un-',
          kind: AffixKind.prefix,
          meaning: '否定；不',
          verificationStatus: VerificationStatus.verified,
          sources: [
            SourceRef(
              id: 'src-wikt',
              title: 'English Wiktionary',
              licenseName: 'CC BY-SA 4.0',
              attributionText: 'Wiktionary Contributors (CC BY-SA 4.0)',
            ),
          ],
        ),
        words: const [],
        roots: const [],
        components: const [],
      ),
    );
  }
}

void main() {
  testWidgets('Tab 1 默认词根，切至词缀支持前缀/后缀与搜索筛选', (tester) async {
    final db = openWidgetTestMemoryDatabase();
    await _seedAffixCatalog(db);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: const CupertinoApp(home: RootCatalogPage()),
      ),
    );
    await tester.pumpAndSettle();

    // Default stays on roots.
    expect(find.text('act-'), findsOneWidget);
    expect(find.text('re-'), findsNothing);

    // Switch to affixes segment.
    await tester.tap(find.text('词缀'));
    await tester.pumpAndSettle();
    expect(find.text('re-'), findsOneWidget);
    expect(find.text('-ment'), findsOneWidget);

    // Filter by prefix.
    await tester.tap(find.text('前缀').first);
    await tester.pumpAndSettle();
    expect(find.text('re-'), findsOneWidget);
    expect(find.text('-ment'), findsNothing);

    // Filter by suffix.
    await tester.tap(find.text('后缀').first);
    await tester.pumpAndSettle();
    expect(find.text('-ment'), findsOneWidget);
    expect(find.text('re-'), findsNothing);

    // Switch back to all and search.
    await tester.tap(find.text('全部').first);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(CupertinoSearchTextField), '再');
    await tester.pumpAndSettle();
    expect(find.text('re-'), findsOneWidget);
    expect(find.text('-ment'), findsNothing);
  });

  testWidgets('词缀详情 -> 关联单词 -> 双向跳回词缀详情与学习关联单词入口', (tester) async {
    final db = openWidgetTestMemoryDatabase();
    await _seedAffixCatalog(db);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: const CupertinoApp(home: RootCatalogPage()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('词缀'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('re-'));
    await tester.pumpAndSettle();

    expect(find.text('词缀详情'), findsOneWidget);
    expect(find.textContaining('CC BY-SA 4.0'), findsOneWidget);
    expect(find.text('学习关联单词（1 个）'), findsOneWidget);
    expect(find.byIcon(CupertinoIcons.volume_up), findsNothing);

    // Open linked word detail.
    await tester.scrollUntilVisible(find.text('react'), 250);
    await tester.ensureVisible(find.text('react'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('react'));
    await tester.pumpAndSettle();
    expect(find.text('单词详情'), findsOneWidget);

    // Bidirectional link back to affix detail.
    await tester.scrollUntilVisible(find.text('查看词缀 re-'), 250);
    await tester.ensureVisible(find.text('查看词缀 re-'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('查看词缀 re-'));
    await tester.pumpAndSettle();
    expect(find.text('词缀详情'), findsOneWidget);

    // Start word practice for linked words.
    await tester.tap(find.text('学习关联单词（1 个）'));
    await tester.pumpAndSettle();
    expect(find.text('单词学习'), findsOneWidget);
  });

  testWidgets('外部 revision 刷新词缀分段列表与设置页 affixCount', (tester) async {
    final db = openWidgetTestMemoryDatabase();
    await _seedAffixCatalog(db);
    late WidgetRef capturedRef;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: CupertinoApp(
          home: Consumer(
            builder: (context, ref, _) {
              capturedRef = ref;
              return const RootCatalogPage();
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('词缀'));
    await tester.pumpAndSettle();
    expect(find.text('re-'), findsOneWidget);
    expect(find.text('pre-'), findsNothing);

    // Import an extra affix package and bump revision.
    final extraRes = await DriftContentPackageRepository(db).importPackageJson(
      _affixSeedJson(
        packageId: 'etyra-affix-extra',
        roots: [
          {
            'id': 'root.dict',
            'lemma': 'dict',
            'displayForm': 'dict-',
            'language': 'Latin',
            'meaning': 'say, speak',
            'originNote': 'Latin dicere',
            'reviewStatus': 'approved',
            'verificationStatus': 'verified',
            'sourceIds': ['src-wikt'],
          },
        ],
        words: const [],
        components: const [],
        affixes: [
          {
            'id': 'affix.prefix.pre',
            'form': 'pre-',
            'kind': 'prefix',
            'meaning': '在……之前',
            'reviewStatus': 'approved',
            'verificationStatus': 'verified',
            'sourceIds': ['src-wikt'],
          },
        ],
      ),
    );
    expect(extraRes, isA<Success<Object>>());
    capturedRef.read(studyDataRevisionProvider.notifier).bump();
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('pre-'));
    await tester.pumpAndSettle();
    expect(find.text('pre-'), findsOneWidget);

    // Verify SettingsPage displays affixCount when > 0.
    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: const CupertinoApp(home: SettingsPage()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('已导入 2 个词根 · 3 个词缀 · 1 个单词'), 250);
    expect(find.text('已导入 2 个词根 · 3 个词缀 · 1 个单词'), findsOneWidget);
  });

  testWidgets('AffixCatalogDetailPage 加载失败支持重试恢复', (tester) async {
    final flaky = _FlakyAffixRepository();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          getAffixDetailProvider.overrideWithValue(GetAffixDetail(flaky)),
        ],
        child: const CupertinoApp(
          home: AffixCatalogDetailPage(affixId: 'affix.prefix.un'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('词缀详情暂时无法加载'), findsOneWidget);
    await tester.tap(find.text('重试'));
    await tester.pumpAndSettle();

    expect(find.text('un-'), findsOneWidget);
    expect(find.text('否定；不'), findsOneWidget);
    expect(flaky.detailCalls, 2);
  });
}
