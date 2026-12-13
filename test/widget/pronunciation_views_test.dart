import 'package:etyra/features/roots/presentation/widgets/fixture_widgets.dart';
import 'package:etyra/features/words/presentation/pronunciation_views.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _wrapScaffold(Widget child) => CupertinoApp(
  home: FixtureScaffold(title: '发音设置', children: [child]),
);

void main() {
  testWidgets('WordPronunciationButton 完整态/紧凑态、>=44pt 热区、busy 禁用与语义', (
    tester,
  ) async {
    var taps = 0;

    await tester.pumpWidget(
      _wrapScaffold(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 12,
          children: [
            WordPronunciationButton(
              word: 'export',
              accentTag: 'en-US',
              onPressed: () => taps++,
            ),
            WordPronunciationButton(
              word: 'export',
              accentTag: 'en-GB',
              compact: true,
              onPressed: () => taps++,
            ),
            WordPronunciationButton(
              word: 'busy',
              accentTag: 'en-US',
              busy: true,
              onPressed: () => taps++,
            ),
          ],
        ),
      ),
    );
    await tester.pump();

    expect(find.text('朗读 · 美音'), findsNWidgets(2));
    expect(find.text('英音'), findsOneWidget);
    expect(find.bySemanticsLabel('朗读 export，美音'), findsOneWidget);
    expect(find.bySemanticsLabel('朗读 export，英音'), findsOneWidget);

    final fullSize = tester.getSize(find.byType(WordPronunciationButton).first);
    expect(fullSize.width, greaterThanOrEqualTo(44));
    expect(fullSize.height, greaterThanOrEqualTo(44));

    await tester.tap(find.text('朗读 · 美音').first);
    await tester.tap(find.text('英音'));
    await tester.tap(find.byType(WordPronunciationButton).last);
    await tester.pump();
    expect(taps, 2);
  });

  testWidgets('PronunciationSettingsCard 口音切换、自动朗读开关、试听与 busy 防重', (
    tester,
  ) async {
    String? selectedAccent;
    bool? autoPlay;
    var testSpeakCalls = 0;

    await tester.pumpWidget(
      _wrapScaffold(
        PronunciationSettingsCard(
          accentTag: 'en-US',
          autoPlayOnReveal: false,
          statusMessage: '已切换为美音。',
          onSelectAccent: (tag) => selectedAccent = tag,
          onToggleAutoPlay: (enabled) => autoPlay = enabled,
          onTestSpeak: () => testSpeakCalls++,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text('使用 iOS 系统原生离线语音合成朗读英文单词，无需联网；词根片断不自动拼读。'),
      findsOneWidget,
    );
    expect(find.text('已切换为美音。'), findsOneWidget);

    await tester.tap(find.text('英音'));
    await tester.pumpAndSettle();
    expect(selectedAccent, 'en-GB');

    await tester.tap(find.byType(CupertinoSwitch));
    await tester.pumpAndSettle();
    expect(autoPlay, isTrue);

    await tester.tap(find.text('试听发音'));
    await tester.pumpAndSettle();
    expect(testSpeakCalls, 1);

    // Busy disables controls and prevents duplicate triggers.
    await tester.pumpWidget(
      _wrapScaffold(
        PronunciationSettingsCard(
          accentTag: 'en-GB',
          autoPlayOnReveal: true,
          busy: true,
          errorMessage: pronunciationErrorMessage('pronunciation.unavailable'),
          onSelectAccent: (tag) => selectedAccent = tag,
          onToggleAutoPlay: (enabled) => autoPlay = enabled,
          onTestSpeak: () => testSpeakCalls++,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('正在朗读示例单词…'), findsOneWidget);
    expect(find.text('当前运行环境暂不支持系统离线语音朗读。'), findsOneWidget);
    final switchWidget = tester.widget<CupertinoSwitch>(
      find.byType(CupertinoSwitch),
    );
    expect(switchWidget.onChanged, isNull);
    final testButton = tester.widget<CupertinoButton>(
      find.widgetWithText(CupertinoButton, '试听发音'),
    );
    expect(testButton.onPressed, isNull);
    await tester.tap(find.text('试听发音'));
    expect(testSpeakCalls, 1);
  });

  testWidgets('深色模式与 2x 动态字体下发音组件可滚动不溢出', (tester) async {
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
            WordPronunciationButton(
              word: 'pronunciation',
              accentTag: 'en-US',
              onPressed: () {},
            ),
            PronunciationSettingsCard(
              accentTag: 'en-US',
              autoPlayOnReveal: true,
              errorMessage: pronunciationErrorMessage(
                'pronunciation.speak_failed',
              ),
              onSelectAccent: (_) {},
              onToggleAutoPlay: (_) {},
              onTestSpeak: () {},
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('离线语音朗读未能完成，请重试。'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('试听发音，当前美音')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('口音标签与错误码映射不泄露内部键名', () {
    expect(pronunciationAccentLabel('en-US'), '美音');
    expect(pronunciationAccentLabel('en-GB'), '英音');
    expect(
      pronunciationErrorMessage('pronunciation.empty_text'),
      contains('英文文本'),
    );
    expect(
      pronunciationErrorMessage('pronunciation.unknown_key'),
      isNot(contains('pronunciation.')),
    );
  });
}
