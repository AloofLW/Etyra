import 'package:etyra/features/roots/presentation/widgets/fixture_widgets.dart';
import 'package:etyra/features/study/domain/study_models.dart';
import 'package:etyra/features/study/presentation/resumable_session_prompt.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';

double _contrast(Color first, Color second) {
  final a = first.computeLuminance();
  final b = second.computeLuminance();
  return (a > b ? a + 0.05 : b + 0.05) / (a > b ? b + 0.05 : a + 0.05);
}

void main() {
  testWidgets('展示未完成会话进度并触发继续与放弃回调', (tester) async {
    var resumeCalls = 0;
    var abandonCalls = 0;

    await tester.pumpWidget(
      CupertinoApp(
        home: FixtureScaffold(
          title: 'Etyra',
          children: [
            ResumableSessionPrompt(
              mode: StudyMode.roots,
              completedCount: 3,
              skippedCount: 1,
              totalCount: 10,
              contextLabel: '全部词根',
              onResume: () => resumeCalls++,
              onAbandonAndRestart: () => abandonCalls++,
            ),
          ],
        ),
      ),
    );

    expect(find.text('继续上次学习'), findsOneWidget);
    expect(find.text('词根学习 · 全部词根'), findsOneWidget);
    expect(find.text('已完成 3 / 10 项 · 跳过 1 项'), findsOneWidget);
    expect(find.textContaining('FSRS'), findsNothing);

    await tester.tap(find.text('继续学习'));
    await tester.pump();
    await tester.tap(find.text('放弃并重新开始'));
    await tester.pump();

    expect(resumeCalls, 1);
    expect(abandonCalls, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('busy 状态禁用按钮防止重复点击，并展示错误提示', (tester) async {
    var resumeCalls = 0;
    var abandonCalls = 0;

    await tester.pumpWidget(
      CupertinoApp(
        home: FixtureScaffold(
          title: 'Etyra',
          children: [
            ResumableSessionPrompt(
              mode: StudyMode.words,
              completedCount: 1,
              skippedCount: 0,
              totalCount: 5,
              busy: true,
              errorMessage: '会话状态更新失败，请重试。',
              onResume: () => resumeCalls++,
              onAbandonAndRestart: () => abandonCalls++,
            ),
          ],
        ),
      ),
    );

    expect(find.text('正在处理学习会话…'), findsOneWidget);
    expect(find.text('会话状态更新失败，请重试。'), findsOneWidget);

    await tester.tap(find.text('继续学习'));
    await tester.tap(find.text('放弃并重新开始'));
    await tester.pump();

    expect(resumeCalls, 0);
    expect(abandonCalls, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('支持深色模式、2x 动态字体、对比度与 VoiceOver 语义', (tester) async {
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

    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      CupertinoApp(
        home: FixtureScaffold(
          title: 'Etyra',
          children: [
            ResumableSessionPrompt(
              mode: StudyMode.words,
              completedCount: 2,
              skippedCount: 0,
              totalCount: 8,
              contextLabel: '高中高频词汇单元',
              onResume: () {},
              onAbandonAndRestart: () {},
            ),
          ],
        ),
      ),
    );

    expect(
      tester.getSemantics(find.text('继续上次学习')).label,
      contains('继续上次学习'),
    );
    expect(
      find.bySemanticsLabel('单词学习未完成，共 8 项，已完成 2 项，跳过 0 项'),
      findsOneWidget,
    );

    final context = tester.element(find.text('继续上次学习'));
    expect(
      _contrast(
        FixtureTokens.secondary(context),
        FixtureTokens.surface(context),
      ),
      greaterThanOrEqualTo(4.5),
    );

    await tester.scrollUntilVisible(find.text('放弃并重新开始'), 200);
    expect(find.text('放弃并重新开始'), findsOneWidget);
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });
}
