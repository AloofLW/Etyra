import 'package:etyra/app/composition/daily_reminder_gateway.dart';
import 'package:etyra/app/composition/providers.dart';
import 'package:etyra/features/review/data/drift_study_preferences_repository.dart';
import 'package:etyra/features/review/domain/review_models.dart';
import 'package:etyra/features/settings/presentation/daily_reminder_views.dart';
import 'package:etyra/features/settings/presentation/settings_page.dart';
import 'package:etyra/features/shared/domain/result.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/drift_widget_test_support.dart';

final class _FakeDailyReminderGateway implements DailyReminderGateway {
  _FakeDailyReminderGateway({
    this.permissionStatus = DailyReminderPermissionStatus.notDetermined,
    this.requestResult = DailyReminderPermissionStatus.authorized,
  });

  DailyReminderPermissionStatus permissionStatus;
  DailyReminderPermissionStatus requestResult;
  int requestCalls = 0;
  int cancelCalls = 0;
  int openSettingsCalls = 0;
  final List<(int, int, String, String)> scheduled = [];

  @override
  Future<DailyReminderPermissionStatus> getPermissionStatus() async =>
      permissionStatus;

  @override
  Future<DailyReminderPermissionStatus> requestPermission() async {
    requestCalls++;
    permissionStatus = requestResult;
    return permissionStatus;
  }

  @override
  Future<DailyReminderActionOutcome> scheduleDailyReminder({
    required int hour,
    required int minute,
    required String title,
    required String body,
  }) async {
    if (permissionStatus == DailyReminderPermissionStatus.denied) {
      return const DailyReminderActionOutcome(
        status: DailyReminderActionStatus.permissionDenied,
        errorCode: 'reminder.permission_denied',
      );
    }
    if (permissionStatus == DailyReminderPermissionStatus.unavailable) {
      return const DailyReminderActionOutcome(
        status: DailyReminderActionStatus.unavailable,
        errorCode: 'reminder.unavailable',
      );
    }
    scheduled.add((hour, minute, title, body));
    return const DailyReminderActionOutcome(
      status: DailyReminderActionStatus.completed,
    );
  }

  @override
  Future<DailyReminderActionOutcome> cancelDailyReminder() async {
    cancelCalls++;
    return const DailyReminderActionOutcome(
      status: DailyReminderActionStatus.completed,
    );
  }

  @override
  Future<bool> openSystemSettings() async {
    openSettingsCalls++;
    return true;
  }
}

Finder _reminderSwitchFinder() => find.descendant(
  of: find.byType(DailyReminderCard),
  matching: find.byType(CupertinoSwitch),
);

Future<CupertinoSwitch> _scrollToReminderSwitch(WidgetTester tester) async {
  await tester.scrollUntilVisible(find.text('每日温和复习提醒').first, 250);
  await tester.ensureVisible(_reminderSwitchFinder());
  await tester.pumpAndSettle();
  return tester.widget<CupertinoSwitch>(_reminderSwitchFinder());
}

void main() {
  testWidgets('开启提醒 -> 授权 -> 调度 20:00 -> 调整时间 -> 关闭取消全链路持久化', (
    tester,
  ) async {
    final db = openWidgetTestMemoryDatabase();
    final prefsRepo = DriftStudyPreferencesRepository(db);
    final gateway = _FakeDailyReminderGateway(
      permissionStatus: DailyReminderPermissionStatus.notDetermined,
      requestResult: DailyReminderPermissionStatus.authorized,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          dailyReminderGatewayProvider.overrideWithValue(gateway),
        ],
        child: const CupertinoApp(home: SettingsPage()),
      ),
    );
    await tester.pumpAndSettle();

    // 1. Enable reminder -> requests permission -> schedules 20:00 -> persists.
    await _scrollToReminderSwitch(tester);
    await tester.tap(_reminderSwitchFinder());
    await tester.pumpAndSettle();

    expect(gateway.requestCalls, 1);
    expect(gateway.scheduled.length, 1);
    expect(gateway.scheduled.first.$1, 20);
    expect(gateway.scheduled.first.$2, 0);
    expect(find.text('已开启每日 20:00 本地复习提醒。'), findsOneWidget);

    var saved =
        (await prefsRepo.getPreferences() as Success<StudyPreferences>).value;
    expect(saved.dailyReminderEnabled, isTrue);
    expect(saved.dailyReminderHour, 20);
    expect(saved.dailyReminderMinute, 0);

    // 2. Pick a new reminder time -> reschedules and persists to SQLite.
    await tester.scrollUntilVisible(find.text('调整提醒时间'), 250);
    await tester.ensureVisible(find.text('调整提醒时间'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('调整提醒时间'));
    await tester.pumpAndSettle();
    await tester.drag(find.text('20'), const Offset(0, -40));
    await tester.pumpAndSettle();
    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();

    expect(gateway.scheduled.length, 2);
    final newHour = gateway.scheduled.last.$1;
    final newMinute = gateway.scheduled.last.$2;
    saved =
        (await prefsRepo.getPreferences() as Success<StudyPreferences>).value;
    expect(saved.dailyReminderHour, newHour);
    expect(saved.dailyReminderMinute, newMinute);

    // 3. Disable reminder -> cancels schedule and persists false.
    await _scrollToReminderSwitch(tester);
    await tester.tap(_reminderSwitchFinder());
    await tester.pumpAndSettle();

    expect(gateway.cancelCalls, 1);
    expect(find.text('已关闭每日复习提醒。'), findsOneWidget);
    saved =
        (await prefsRepo.getPreferences() as Success<StudyPreferences>).value;
    expect(saved.dailyReminderEnabled, isFalse);
  });

  testWidgets('拒绝授权时不保存为开启，并可点击打开系统设置', (tester) async {
    final db = openWidgetTestMemoryDatabase();
    final prefsRepo = DriftStudyPreferencesRepository(db);
    final gateway = _FakeDailyReminderGateway(
      permissionStatus: DailyReminderPermissionStatus.notDetermined,
      requestResult: DailyReminderPermissionStatus.denied,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          dailyReminderGatewayProvider.overrideWithValue(gateway),
        ],
        child: const CupertinoApp(home: SettingsPage()),
      ),
    );
    await tester.pumpAndSettle();

    await _scrollToReminderSwitch(tester);
    await tester.tap(_reminderSwitchFinder());
    await tester.pumpAndSettle();

    expect(gateway.requestCalls, 1);
    expect(gateway.scheduled, isEmpty);
    expect(
      find.text('系统通知权限未开启，请前往系统设置允许 Etyra 发送本地通知'),
      findsWidgets,
    );

    final saved =
        (await prefsRepo.getPreferences() as Success<StudyPreferences>).value;
    expect(saved.dailyReminderEnabled, isFalse);

    await tester.scrollUntilVisible(find.text('打开系统设置'), 250);
    await tester.ensureVisible(find.text('打开系统设置'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('打开系统设置'));
    await tester.pumpAndSettle();
    expect(gateway.openSettingsCalls, 1);
  });

  testWidgets('unavailable 环境诚实降级、禁用开关且不写库', (tester) async {
    final db = openWidgetTestMemoryDatabase();
    final gateway = _FakeDailyReminderGateway(
      permissionStatus: DailyReminderPermissionStatus.unavailable,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          dailyReminderGatewayProvider.overrideWithValue(gateway),
        ],
        child: const CupertinoApp(home: SettingsPage()),
      ),
    );
    await tester.pumpAndSettle();

    final switchWidget = await _scrollToReminderSwitch(tester);
    expect(switchWidget.onChanged, isNull);
    expect(find.text('当前运行环境暂不支持本地通知提醒'), findsOneWidget);
    expect(gateway.requestCalls, 0);
  });

  testWidgets('恢复已开启提醒偏好：authorized 静默对齐调度；notDetermined 绝不自动弹权限窗', (
    tester,
  ) async {
    // Case A: authorized -> silently schedules 08:30 without requestPermission.
    final dbAuth = openWidgetTestMemoryDatabase();
    await DriftStudyPreferencesRepository(dbAuth).updatePreferences(
      StudyPreferences.defaults.copyWith(
        dailyReminderEnabled: true,
        dailyReminderHour: 8,
        dailyReminderMinute: 30,
      ),
    );
    final authGateway = _FakeDailyReminderGateway(
      permissionStatus: DailyReminderPermissionStatus.authorized,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(dbAuth),
          dailyReminderGatewayProvider.overrideWithValue(authGateway),
        ],
        child: const CupertinoApp(home: SettingsPage()),
      ),
    );
    await tester.pumpAndSettle();

    expect(authGateway.requestCalls, 0);
    expect(authGateway.scheduled.length, 1);
    expect(authGateway.scheduled.first.$1, 8);
    expect(authGateway.scheduled.first.$2, 30);

    // Case B: notDetermined -> never auto-requests permission or schedules.
    final dbNotDet = openWidgetTestMemoryDatabase();
    await DriftStudyPreferencesRepository(dbNotDet).updatePreferences(
      StudyPreferences.defaults.copyWith(
        dailyReminderEnabled: true,
        dailyReminderHour: 8,
        dailyReminderMinute: 30,
      ),
    );
    final notDetGateway = _FakeDailyReminderGateway(
      permissionStatus: DailyReminderPermissionStatus.notDetermined,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(dbNotDet),
          dailyReminderGatewayProvider.overrideWithValue(notDetGateway),
        ],
        child: const CupertinoApp(home: SettingsPage()),
      ),
    );
    await tester.pumpAndSettle();

    expect(notDetGateway.requestCalls, 0);
    expect(notDetGateway.scheduled, isEmpty);
  });
}
