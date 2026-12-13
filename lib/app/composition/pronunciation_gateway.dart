import 'package:flutter/services.dart';

enum PronunciationStatus { completed, unavailable, failed }

final class PronunciationOutcome {
  const PronunciationOutcome({required this.status, this.errorCode});

  final PronunciationStatus status;
  final String? errorCode;
}

/// Platform boundary for offline English word pronunciation via native iOS
/// `AVSpeechSynthesizer` (zero third-party TTS plugins, never requires network).
abstract interface class PronunciationGateway {
  Future<PronunciationOutcome> speak({
    required String text,
    required String languageTag,
  });

  Future<void> stop();
}

final class MethodChannelPronunciationGateway implements PronunciationGateway {
  const MethodChannelPronunciationGateway({
    this.channel = const MethodChannel(channelName),
  });

  static const channelName = 'com.lovmus.etyra/pronunciation';
  static const allowedLanguages = {'en-US', 'en-GB'};

  final MethodChannel channel;

  @override
  Future<PronunciationOutcome> speak({
    required String text,
    required String languageTag,
  }) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) {
      return const PronunciationOutcome(
        status: PronunciationStatus.failed,
        errorCode: 'pronunciation.empty_text',
      );
    }
    if (!allowedLanguages.contains(languageTag)) {
      return const PronunciationOutcome(
        status: PronunciationStatus.failed,
        errorCode: 'pronunciation.unsupported_language',
      );
    }
    try {
      final raw = await channel.invokeMapMethod<String, Object?>(
        'speak',
        <String, Object?>{'text': trimmed, 'language': languageTag},
      );
      return switch (raw?['status'] as String?) {
        'completed' => const PronunciationOutcome(
          status: PronunciationStatus.completed,
        ),
        'unavailable' => PronunciationOutcome(
          status: PronunciationStatus.unavailable,
          errorCode:
              raw?['errorCode'] as String? ?? 'pronunciation.unavailable',
        ),
        _ => PronunciationOutcome(
          status: PronunciationStatus.failed,
          errorCode:
              raw?['errorCode'] as String? ?? 'pronunciation.speak_failed',
        ),
      };
    } on PlatformException catch (e) {
      return PronunciationOutcome(
        status: PronunciationStatus.failed,
        errorCode: e.code,
      );
    } on MissingPluginException {
      return const PronunciationOutcome(
        status: PronunciationStatus.unavailable,
        errorCode: 'pronunciation.unavailable',
      );
    }
  }

  @override
  Future<void> stop() async {
    try {
      await channel.invokeMethod<void>('stop');
    } on PlatformException {
      // Ignore stop failures on teardown.
    } on MissingPluginException {
      // Safe no-op in non-iOS or test environments.
    }
  }
}
