import 'package:flutter/services.dart';

enum ContentPackageFileStatus { completed, cancelled, failed }

final class ContentPackageFilePickOutcome {
  const ContentPackageFilePickOutcome({
    required this.status,
    this.content,
    this.fileName,
    this.errorCode,
  });

  final ContentPackageFileStatus status;
  final String? content;
  final String? fileName;
  final String? errorCode;
}

/// Platform boundary for picking offline `etyra-seed-package` UTF-8 JSON files
/// (`.json` or `.etyra`) via the native iOS Files document picker (zero
/// third-party plugins).
abstract interface class ContentPackageFileGateway {
  Future<ContentPackageFilePickOutcome> pickPackageFile();
}

final class MethodChannelContentPackageFileGateway
    implements ContentPackageFileGateway {
  const MethodChannelContentPackageFileGateway({
    this.channel = const MethodChannel(channelName),
  });

  static const channelName = 'com.lovmus.etyra/backup_files';
  final MethodChannel channel;

  @override
  Future<ContentPackageFilePickOutcome> pickPackageFile() async {
    try {
      final raw = await channel.invokeMapMethod<String, Object?>(
        'pickContentPackageFile',
      );
      final status = raw?['status'] as String?;
      if (status == 'completed') {
        final content = raw?['content'] as String?;
        if (content != null) {
          return ContentPackageFilePickOutcome(
            status: ContentPackageFileStatus.completed,
            content: content,
            fileName: raw?['fileName'] as String?,
          );
        }
      }
      if (status == 'cancelled') {
        return const ContentPackageFilePickOutcome(
          status: ContentPackageFileStatus.cancelled,
        );
      }
      return ContentPackageFilePickOutcome(
        status: ContentPackageFileStatus.failed,
        errorCode:
            raw?['errorCode'] as String? ?? 'content_import.file_read_failed',
      );
    } on PlatformException catch (e) {
      return ContentPackageFilePickOutcome(
        status: ContentPackageFileStatus.failed,
        errorCode: e.code,
      );
    } on MissingPluginException {
      return const ContentPackageFilePickOutcome(
        status: ContentPackageFileStatus.failed,
        errorCode: 'content_import.file_picker_unavailable',
      );
    }
  }
}
