import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/composition/providers.dart';
import '../../roots/presentation/widgets/fixture_widgets.dart';
import '../../shared/domain/catalog_overview.dart';
import '../../shared/domain/result.dart';

final _settingsOverviewProvider =
    FutureProvider.autoDispose<Result<CatalogOverview>>(
      (ref) => ref.watch(getCatalogOverviewProvider)(),
    );

/// Honest v0.1 settings, offline data status, and open-license attribution page.
class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final overviewState = ref.watch(_settingsOverviewProvider);
    final secondary = FixtureTokens.secondary(context);

    return FixtureScaffold(
      title: '设置',
      children: [
        const FixtureHeading('本地词库与数据'),
        FixturePanel(
          children: [
            ...overviewState.when(
              skipLoadingOnRefresh: false,
              loading: () => [
                if (!MediaQuery.disableAnimationsOf(context))
                  const ExcludeSemantics(child: CupertinoActivityIndicator()),
                Semantics(
                  liveRegion: true,
                  child: const Text('正在读取本地词库信息…'),
                ),
              ],
              error: (_, _) => [
                Semantics(
                  liveRegion: true,
                  child: const Text('本地词库信息暂时无法读取。'),
                ),
                FixtureAction(
                  label: '重试',
                  primary: true,
                  onPressed: () => ref.invalidate(_settingsOverviewProvider),
                ),
              ],
              data: (result) => switch (result) {
                Failure<CatalogOverview>() => [
                  Semantics(
                    liveRegion: true,
                    child: const Text('本地词库信息暂时无法读取。'),
                  ),
                  FixtureAction(
                    label: '重试',
                    primary: true,
                    onPressed: () => ref.invalidate(_settingsOverviewProvider),
                  ),
                ],
                Success<CatalogOverview>(:final value) => [
                  if (value.rootCount == 0 && value.wordCount == 0)
                    const Text(
                      '本地词库尚未导入。',
                      style: TextStyle(fontWeight: FixtureTypography.bodyWeight),
                    )
                  else
                    Text(
                      '已导入 ${value.rootCount} 个词根 · ${value.wordCount} 个单词',
                      style: const TextStyle(
                        fontWeight: FixtureTypography.bodyWeight,
                      ),
                    ),
                ],
              },
            ),
            Text(
              '所有词库与学习记录仅保存在本机，无需联网或账号。',
              style: TextStyle(color: secondary),
            ),
          ],
        ),
        const FixtureHeading('开放许可与来源署名'),
        FixturePanel(
          children: [
            const Text(
              'English Wiktionary',
              style: TextStyle(fontWeight: FixtureTypography.headingWeight),
            ),
            Text(
              '采用 CC BY-SA 4.0 许可，用于词源与构词关系审校。',
              style: TextStyle(color: secondary),
            ),
            const Text(
              'Open English WordNet (OEWN)',
              style: TextStyle(fontWeight: FixtureTypography.headingWeight),
            ),
            Text(
              '采用 CC BY 4.0 许可（derived from Princeton WordNet），用于英文词性与释义辅助。',
              style: TextStyle(color: secondary),
            ),
            const Text(
              'Kaikki.org / Wiktextract',
              style: TextStyle(fontWeight: FixtureTypography.headingWeight),
            ),
            Text(
              '提供基于 Wiktionary 的结构化词典抽取与署名参考。',
              style: TextStyle(color: secondary),
            ),
          ],
        ),
        const FixtureHeading('版本与后续计划'),
        FixturePanel(
          children: [
            const Text(
              '当前版本：v0.1 离线基础版',
              style: TextStyle(fontWeight: FixtureTypography.bodyWeight),
            ),
            Text(
              '记忆模型（FSRS）、学习偏好设置与本地进度备份将在后续版本接入，当前不提供未实装的占位开关。',
              style: TextStyle(color: secondary),
            ),
          ],
        ),
      ],
    );
  }
}
