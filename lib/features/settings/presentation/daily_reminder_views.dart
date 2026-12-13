import 'package:flutter/cupertino.dart';

import '../../../app/composition/daily_reminder_gateway.dart';
import '../../roots/presentation/widgets/fixture_widgets.dart';

/// Maps local daily reminder error codes to user-friendly Chinese messages
/// without exposing internal keys or stack traces.
String dailyReminderErrorMessage(String? code) => switch (code) {
  'reminder.invalid_time' => '提醒时间无效，请选择 00:00 至 23:59 之间的时间。',
  'reminder.permission_denied' => '系统通知权限未开启，请前往系统设置允许 Etyra 发送本地通知。',
  'reminder.schedule_failed' => '本地提醒设置未成功保存，请重试。',
  'reminder.cancel_failed' => '取消本地提醒未成功，请重试。',
  'reminder.unavailable' => '当前运行环境暂不支持本地通知提醒。',
  _ => '本地提醒操作暂时无法完成，不会影响学习记录。',
};

/// Formats 24-hour reminder time as `HH:mm` (e.g. `20:00`, `08:05`).
String formatReminderTime(int hour, int minute) {
  final h = hour.clamp(0, 23).toString().padLeft(2, '0');
  final m = minute.clamp(0, 59).toString().padLeft(2, '0');
  return '$h:$m';
}

/// Honest, anti-anxiety local daily reminder card for SettingsPage.
class DailyReminderCard extends StatelessWidget {
  const DailyReminderCard({
    super.key,
    required this.enabled,
    required this.hour,
    required this.minute,
    required this.permissionStatus,
    this.busy = false,
    this.statusMessage,
    this.errorMessage,
    this.onToggleEnabled,
    this.onPickTime,
    this.onOpenSystemSettings,
  });

  final bool enabled;
  final int hour;
  final int minute;
  final DailyReminderPermissionStatus permissionStatus;
  final bool busy;
  final String? statusMessage;
  final String? errorMessage;
  final ValueChanged<bool>? onToggleEnabled;
  final void Function(int hour, int minute)? onPickTime;
  final VoidCallback? onOpenSystemSettings;

  bool get _isUnavailable =>
      permissionStatus == DailyReminderPermissionStatus.unavailable;

  bool get _isPermissionAvailable =>
      permissionStatus == DailyReminderPermissionStatus.authorized ||
      permissionStatus == DailyReminderPermissionStatus.notDetermined;

  Future<void> _showTimePicker(BuildContext context) async {
    var selected = DateTime(
      2026,
      1,
      1,
      hour.clamp(0, 23),
      minute.clamp(0, 59),
    );
    final confirmed = await showCupertinoModalPopup<bool>(
      context: context,
      builder: (popupContext) {
        final bg = FixtureTokens.background(popupContext);
        final accent = FixtureTokens.accent(popupContext);
        return Container(
          height: 280,
          color: bg,
          child: SafeArea(
            top: false,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 4,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      CupertinoButton(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 6,
                        ),
                        onPressed: () => Navigator.of(popupContext).pop(false),
                        child: Text(
                          '取消',
                          style: TextStyle(
                            color: FixtureTokens.secondary(popupContext),
                          ),
                        ),
                      ),
                      CupertinoButton(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 6,
                        ),
                        onPressed: () => Navigator.of(popupContext).pop(true),
                        child: Text(
                          '确定',
                          style: TextStyle(
                            color: accent,
                            fontWeight: FixtureTypography.headingWeight,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: CupertinoDatePicker(
                    mode: CupertinoDatePickerMode.time,
                    use24hFormat: true,
                    initialDateTime: selected,
                    onDateTimeChanged: (value) => selected = value,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
    if (confirmed == true) {
      onPickTime?.call(selected.hour, selected.minute);
    }
  }

  @override
  Widget build(BuildContext context) {
    final secondary = FixtureTokens.secondary(context);
    final accent = FixtureTokens.accent(context);
    final canToggle = !busy && !_isUnavailable && onToggleEnabled != null;
    final formattedTime = formatReminderTime(hour, minute);

    return FixturePanel(
      children: [
        const FixtureHeading('每日温和复习提醒'),
        Text(
          '纯本地离线提醒，不上传数据，不显示焦虑红点。',
          style: TextStyle(color: secondary),
        ),
        MergeSemantics(
          child: Row(
            children: [
              const Expanded(
                child: Text(
                  '每日温和复习提醒',
                  style: TextStyle(fontWeight: FixtureTypography.bodyWeight),
                ),
              ),
              const SizedBox(width: 12),
              Semantics(
                label: '每日温和复习提醒开关',
                toggled: enabled,
                enabled: canToggle,
                child: CupertinoSwitch(
                  value: enabled,
                  activeTrackColor: FixtureTokens.warmAction.resolveFrom(
                    context,
                  ),
                  onChanged: canToggle ? onToggleEnabled : null,
                ),
              ),
            ],
          ),
        ),
        if (_isUnavailable)
          Semantics(
            liveRegion: true,
            child: Text('当前运行环境暂不支持本地通知提醒', style: TextStyle(color: secondary)),
          )
        else if (permissionStatus == DailyReminderPermissionStatus.denied) ...[
          Semantics(
            liveRegion: true,
            child: Text(
              '系统通知权限未开启，请前往系统设置允许 Etyra 发送本地通知',
              style: TextStyle(color: secondary),
            ),
          ),
          FixtureAction(
            label: '打开系统设置',
            onPressed: busy ? null : onOpenSystemSettings,
          ),
        ] else if (enabled && _isPermissionAvailable) ...[
          Text(
            '每天 $formattedTime',
            style: const TextStyle(fontWeight: FixtureTypography.headingWeight),
          ),
          Semantics(
            button: true,
            label: '调整提醒时间，当前每天 $formattedTime',
            child: FixtureAction(
              label: '调整提醒时间',
              onPressed: busy || onPickTime == null
                  ? null
                  : () => _showTimePicker(context),
            ),
          ),
        ],
        if (busy)
          Semantics(
            liveRegion: true,
            child: Text('正在更新提醒设置…', style: TextStyle(color: secondary)),
          ),
        if (statusMessage != null && statusMessage!.isNotEmpty)
          Semantics(
            liveRegion: true,
            child: Text(
              statusMessage!,
              style: TextStyle(
                color: accent,
                fontWeight: FixtureTypography.bodyWeight,
              ),
            ),
          ),
        if (errorMessage != null && errorMessage!.isNotEmpty)
          Semantics(
            liveRegion: true,
            child: Text(
              errorMessage!,
              style: TextStyle(
                color: secondary,
                fontWeight: FixtureTypography.bodyWeight,
              ),
            ),
          ),
      ],
    );
  }
}
