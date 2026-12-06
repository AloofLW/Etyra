import 'package:flutter/services.dart';

enum BackupFileStatus { completed, cancelled, failed }

final class BackupFileExportOutcome {
  const BackupFileExportOutcome({required this.status, this.errorCode});

  final BackupFileStatus status;
  final String? errorCode;
}

final class BackupFilePickOutcome {
  const BackupFilePickOutcome({
    required this.status,
    this.content,
    this.fileName,
    this.errorCode,
  });

  final BackupFileStatus status;
  final String? content;
  final String? fileName;
  final String? errorCode;
}

/// Platform boundary for exporting/picking offline backup JSON files via the
/// native iOS Files document picker (zero third-party plugins).
abstract interface class BackupFileGateway {
  Future<BackupFileExportOutcome> exportJsonFile({
    required String suggestedFileName,
    required String content,
  });

  Future<BackupFilePickOutcome> pickJsonFile();
}

final class MethodChannelBackupFileGateway implements BackupFileGateway {
  const MethodChannelBackupFileGateway({
    this.channel = const MethodChannel(channelName),
  });

  static const channelName = 'com.lovmus.etyra/backup_files';
  final MethodChannel channel;

  @override
  Future<BackupFileExportOutcome> exportJsonFile({
    required String suggestedFileName,
    required String content,
  }) async {
    try {
      final raw = await channel.invokeMapMethod<String, Object?>(
        'exportJsonFile',
        <String, Object?>{
          'suggestedFileName': suggestedFileName,
          'content': content,
        },
      );
      final status = raw?['status'] as String?;
      if (status == 'completed') {
        return const BackupFileExportOutcome(
          status: BackupFileStatus.completed,
        );
      }
      if (status == 'cancelled') {
        return const BackupFileExportOutcome(
          status: BackupFileStatus.cancelled,
        );
      }
      return BackupFileExportOutcome(
        status: BackupFileStatus.failed,
        errorCode: raw?['errorCode'] as String? ?? 'backup.file_export_failed',
      );
    } on PlatformException catch (e) {
      return BackupFileExportOutcome(
        status: BackupFileStatus.failed,
        errorCode: e.code,
      );
    } on MissingPluginException {
      return const BackupFileExportOutcome(
        status: BackupFileStatus.failed,
        errorCode: 'backup.file_picker_unavailable',
      );
    }
  }

  @override
  Future<BackupFilePickOutcome> pickJsonFile() async {
    try {
      final raw = await channel.invokeMapMethod<String, Object?>(
        'pickJsonFile',
      );
      final status = raw?['status'] as String?;
      if (status == 'completed') {
        final content = raw?['content'] as String?;
        if (content != null) {
          return BackupFilePickOutcome(
            status: BackupFileStatus.completed,
            content: content,
            fileName: raw?['fileName'] as String?,
          );
        }
      }
      if (status == 'cancelled') {
        return const BackupFilePickOutcome(status: BackupFileStatus.cancelled);
      }
      return BackupFilePickOutcome(
        status: BackupFileStatus.failed,
        errorCode: raw?['errorCode'] as String? ?? 'backup.file_read_failed',
      );
    } on PlatformException catch (e) {
      return BackupFilePickOutcome(
        status: BackupFileStatus.failed,
        errorCode: e.code,
      );
    } on MissingPluginException {
      return const BackupFilePickOutcome(
        status: BackupFileStatus.failed,
        errorCode: 'backup.file_picker_unavailable',
      );
    }
  }
}
