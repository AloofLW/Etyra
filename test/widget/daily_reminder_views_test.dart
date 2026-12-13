import 'package:etyra/app/composition/daily_reminder_gateway.dart';
import 'package:etyra/features/roots/presentation/widgets/fixture_widgets.dart';
import 'package:etyra/features/settings/presentation/daily_reminder_views.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _wrapScaffold(Widget child) => CupertinoApp(
  home: FixtureScaffold(title: '设置', children: [child]),
);

void main() {
  testWidgets('关闭态切换开关触发 onToggleEnabled(true)', (tester) async {
    bool? toggledValue;

    await tester.pumpWidget(
      _wrapScaffold(
        DailyReminderCard(
          enabled: false,
          hour: 20,
          minute: 0,
          permissionStatus: DailyReminderPermissionStatus.notDetermined,
          onToggleEnabled: (value) => toggledValue = value,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('纯本地离线提醒，不上传数据，不显示焦虑红点。'), findsOneWidget);
    expect(find.text('每天 20:00'), findsNothing);

    await tester.tap(find.byType(CupertinoSwitch));
    await tester.pumpAndSettle();
    expect(toggledValue, isTrue);
  });

  testWidgets('开启态展示时间并通过时间选择器确认/取消', (tester) async {
    (int, int)? pickedTime;

    await tester.pumpWidget(
      _wrapScaffold(
        DailyReminderCard(
          enabled: true,
          hour: 20,
          minute: 0,
          permissionStatus: DailyReminderPermissionStatus.authorized,
          statusMessage: '已设置每天 20:00 温和提醒。',
          onToggleEnabled: (_) {},
          onPickTime: (h, m) => pickedTime = (h, m),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('每天 20:00'), findsOneWidget);
    expect(find.text('已设置每天 20:00 温和提醒。'), findsOneWidget);

    // Open modal time picker and cancel.
    await tester.tap(find.text('调整提醒时间'));
    await tester.pumpAndSettle();
    expect(find.byType(CupertinoDatePicker), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(pickedTime, isNull);

    // Re-open, scroll hour wheel, and confirm.
    await tester.tap(find.text('调整提醒时间'));
    await tester.pumpAndSettle();
    await tester.drag(find.text('20'), const Offset(0, -40));
    await tester.pumpAndSettle();
    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();
    expect(pickedTime, isNotNull);
  });

  testWidgets('denied 权限态展示引导文案并触发打开系统设置回调', (tester) async {
    var openSettingsCount = 0;

    await tester.pumpWidget(
      _wrapScaffold(
        DailyReminderCard(
          enabled: false,
          hour: 20,
          minute: 0,
          permissionStatus: DailyReminderPermissionStatus.denied,
          onToggleEnabled: (_) {},
          onOpenSystemSettings: () => openSettingsCount++,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text('系统通知权限未开启，请前往系统设置允许 Etyra 发送本地通知'),
      findsOneWidget,
    );
    await tester.tap(find.text('打开系统设置'));
    await tester.pumpAndSettle();
    expect(openSettingsCount, 1);
  });

  testWidgets('unavailable 诚实降级并禁用开关', (tester) async {
    var toggleCalls = 0;

    await tester.pumpWidget(
      _wrapScaffold(
        DailyReminderCard(
          enabled: false,
          hour: 20,
          minute: 0,
          permissionStatus: DailyReminderPermissionStatus.unavailable,
          onToggleEnabled: (_) => toggleCalls++,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('当前运行环境暂不支持本地通知提醒'), findsOneWidget);
    final switchWidget = tester.widget<CupertinoSwitch>(
      find.byType(CupertinoSwitch),
    );
    expect(switchWidget.onChanged, isNull);
    await tester.tap(find.byType(CupertinoSwitch));
    expect(toggleCalls, 0);
  });

  testWidgets('busy 状态禁用开关与时间按钮防止重复触发', (tester) async {
    var toggleCalls = 0;
    var pickCalls = 0;

    await tester.pumpWidget(
      _wrapScaffold(
        DailyReminderCard(
          enabled: true,
          hour: 8,
          minute: 5,
          permissionStatus: DailyReminderPermissionStatus.authorized,
          busy: true,
          onToggleEnabled: (_) => toggleCalls++,
          onPickTime: (_, _) => pickCalls++,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('每天 08:05'), findsOneWidget);
    expect(find.text('正在更新提醒设置…'), findsOneWidget);
    final switchWidget = tester.widget<CupertinoSwitch>(
      find.byType(CupertinoSwitch),
    );
    expect(switchWidget.onChanged, isNull);

    final timeButton = tester.widget<CupertinoButton>(
      find.widgetWithText(CupertinoButton, '调整提醒时间'),
    );
    expect(timeButton.onPressed, isNull);

    await tester.tap(find.byType(CupertinoSwitch));
    await tester.tap(find.text('调整提醒时间'));
    expect(toggleCalls, 0);
    expect(pickCalls, 0);
  });

  testWidgets('深色模式与 2x 动态字体下不溢出且具备 VoiceOver 语义', (tester) async {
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
        DailyReminderCard(
          enabled: true,
          hour: 21,
          minute: 30,
          permissionStatus: DailyReminderPermissionStatus.authorized,
          errorMessage: dailyReminderErrorMessage('reminder.schedule_failed'),
          onToggleEnabled: (_) {},
          onPickTime: (_, _) {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('每天 21:30'), findsOneWidget);
    expect(find.text('本地提醒设置未成功保存，请重试。'), findsOneWidget);
    expect(
      find.bySemanticsLabel(RegExp('调整提醒时间，当前每天 21:30')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  test('时间格式化与错误码映射不泄露内部键名', () {
    expect(formatReminderTime(8, 5), '08:05');
    expect(formatReminderTime(23, 59), '23:59');
    expect(
      dailyReminderErrorMessage('reminder.permission_denied'),
      contains('系统通知权限'),
    );
    expect(
      dailyReminderErrorMessage('reminder.unknown_key'),
      isNot(contains('reminder.')),
    );
  });
}
