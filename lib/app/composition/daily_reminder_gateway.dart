import 'package:flutter/services.dart';

enum DailyReminderPermissionStatus {
  notDetermined,
  authorized,
  denied,
  unavailable,
}

enum DailyReminderActionStatus {
  completed,
  permissionDenied,
  unavailable,
  failed,
}

final class DailyReminderActionOutcome {
  const DailyReminderActionOutcome({required this.status, this.errorCode});

  final DailyReminderActionStatus status;
  final String? errorCode;
}

/// Platform boundary for scheduling/cancelling a single local daily review
/// reminder via native iOS `UNUserNotificationCenter` (zero third-party
/// notification plugins, never requests badge counts).
abstract interface class DailyReminderGateway {
  Future<DailyReminderPermissionStatus> getPermissionStatus();

  Future<DailyReminderPermissionStatus> requestPermission();

  Future<DailyReminderActionOutcome> scheduleDailyReminder({
    required int hour,
    required int minute,
    required String title,
    required String body,
  });

  Future<DailyReminderActionOutcome> cancelDailyReminder();

  Future<bool> openSystemSettings();
}

final class MethodChannelDailyReminderGateway implements DailyReminderGateway {
  const MethodChannelDailyReminderGateway({
    this.channel = const MethodChannel(channelName),
  });

  static const channelName = 'com.lovmus.etyra/daily_reminder';
  final MethodChannel channel;

  @override
  Future<DailyReminderPermissionStatus> getPermissionStatus() async {
    try {
      final raw = await channel.invokeMapMethod<String, Object?>(
        'getPermissionStatus',
      );
      return _parsePermission(raw?['status'] as String?);
    } on PlatformException {
      return DailyReminderPermissionStatus.unavailable;
    } on MissingPluginException {
      return DailyReminderPermissionStatus.unavailable;
    }
  }

  @override
  Future<DailyReminderPermissionStatus> requestPermission() async {
    try {
      final raw = await channel.invokeMapMethod<String, Object?>(
        'requestPermission',
      );
      return _parsePermission(raw?['status'] as String?);
    } on PlatformException {
      return DailyReminderPermissionStatus.unavailable;
    } on MissingPluginException {
      return DailyReminderPermissionStatus.unavailable;
    }
  }

  @override
  Future<DailyReminderActionOutcome> scheduleDailyReminder({
    required int hour,
    required int minute,
    required String title,
    required String body,
  }) async {
    if (hour < 0 || hour > 23 || minute < 0 || minute > 59) {
      return const DailyReminderActionOutcome(
        status: DailyReminderActionStatus.failed,
        errorCode: 'reminder.invalid_time',
      );
    }
    try {
      final raw = await channel.invokeMapMethod<String, Object?>(
        'scheduleDailyReminder',
        <String, Object?>{
          'hour': hour,
          'minute': minute,
          'title': title,
          'body': body,
        },
      );
      return _parseActionOutcome(
        raw,
        fallbackError: 'reminder.schedule_failed',
      );
    } on PlatformException catch (e) {
      return DailyReminderActionOutcome(
        status: DailyReminderActionStatus.failed,
        errorCode: e.code,
      );
    } on MissingPluginException {
      return const DailyReminderActionOutcome(
        status: DailyReminderActionStatus.unavailable,
        errorCode: 'reminder.unavailable',
      );
    }
  }

  @override
  Future<DailyReminderActionOutcome> cancelDailyReminder() async {
    try {
      final raw = await channel.invokeMapMethod<String, Object?>(
        'cancelDailyReminder',
      );
      return _parseActionOutcome(raw, fallbackError: 'reminder.cancel_failed');
    } on PlatformException catch (e) {
      return DailyReminderActionOutcome(
        status: DailyReminderActionStatus.failed,
        errorCode: e.code,
      );
    } on MissingPluginException {
      return const DailyReminderActionOutcome(
        status: DailyReminderActionStatus.unavailable,
        errorCode: 'reminder.unavailable',
      );
    }
  }

  @override
  Future<bool> openSystemSettings() async {
    try {
      final opened = await channel.invokeMethod<bool>('openSystemSettings');
      return opened ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  static DailyReminderPermissionStatus _parsePermission(String? status) =>
      switch (status) {
        'authorized' => DailyReminderPermissionStatus.authorized,
        'denied' => DailyReminderPermissionStatus.denied,
        'notDetermined' => DailyReminderPermissionStatus.notDetermined,
        _ => DailyReminderPermissionStatus.unavailable,
      };

  static DailyReminderActionOutcome _parseActionOutcome(
    Map<String, Object?>? raw, {
    required String fallbackError,
  }) => switch (raw?['status'] as String?) {
    'completed' => const DailyReminderActionOutcome(
      status: DailyReminderActionStatus.completed,
    ),
    'permissionDenied' => DailyReminderActionOutcome(
      status: DailyReminderActionStatus.permissionDenied,
      errorCode: raw?['errorCode'] as String? ?? 'reminder.permission_denied',
    ),
    'unavailable' => DailyReminderActionOutcome(
      status: DailyReminderActionStatus.unavailable,
      errorCode: raw?['errorCode'] as String? ?? 'reminder.unavailable',
    ),
    _ => DailyReminderActionOutcome(
      status: DailyReminderActionStatus.failed,
      errorCode: raw?['errorCode'] as String? ?? fallbackError,
    ),
  };
}
