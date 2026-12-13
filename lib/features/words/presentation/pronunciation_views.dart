import 'package:flutter/cupertino.dart';

import '../../roots/presentation/widgets/fixture_widgets.dart';

/// Maps native pronunciation error codes to user-friendly Chinese messages
/// without exposing internal keys or stack traces.
String pronunciationErrorMessage(String? code) => switch (code) {
  'pronunciation.empty_text' => '当前条目没有可朗读的英文文本。',
  'pronunciation.unsupported_language' => '当前仅支持美音（en-US）与英音（en-GB）朗读。',
  'pronunciation.unavailable' => '当前运行环境暂不支持系统离线语音朗读。',
  'pronunciation.speak_failed' => '离线语音朗读未能完成，请重试。',
  _ => '发音暂时无法使用，不会影响单词学习记录。',
};

/// Returns the Chinese display label for a supported BCP-47 accent tag.
String pronunciationAccentLabel(String accentTag) => switch (accentTag) {
  'en-GB' => '英音',
  _ => '美音',
};

/// Reusable ADR-023 button for offline English word pronunciation.
class WordPronunciationButton extends StatelessWidget {
  const WordPronunciationButton({
    super.key,
    required this.word,
    this.accentTag = 'en-US',
    this.busy = false,
    this.compact = false,
    this.onPressed,
  });

  final String word;
  final String accentTag;
  final bool busy;
  final bool compact;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final accentLabel = pronunciationAccentLabel(accentTag);
    final accentColor = FixtureTokens.accent(context);
    final enabled = !busy && onPressed != null;
    final labelText = compact ? accentLabel : '朗读 · $accentLabel';

    return Semantics(
      button: true,
      enabled: enabled,
      label: '朗读 $word，$accentLabel',
      child: CupertinoButton(
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 12 : 14,
          vertical: 10,
        ),
        minimumSize: const Size(
          FixtureTokens.touchTarget,
          FixtureTokens.touchTarget,
        ),
        color: FixtureTokens.surface(context),
        borderRadius: BorderRadius.circular(12),
        onPressed: enabled ? onPressed : null,
        child: ExcludeSemantics(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 6,
            children: [
              if (busy && !MediaQuery.disableAnimationsOf(context))
                const CupertinoActivityIndicator(radius: 8)
              else
                Icon(
                  CupertinoIcons.volume_up,
                  size: 18,
                  color: enabled
                      ? accentColor
                      : FixtureTokens.secondary(context),
                ),
              Flexible(
                child: Text(
                  labelText,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: enabled
                        ? accentColor
                        : FixtureTokens.secondary(context),
                    fontWeight: FixtureTypography.bodyWeight,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Honest offline English pronunciation preferences card for SettingsPage.
class PronunciationSettingsCard extends StatelessWidget {
  const PronunciationSettingsCard({
    super.key,
    required this.accentTag,
    required this.autoPlayOnReveal,
    this.busy = false,
    this.statusMessage,
    this.errorMessage,
    this.onSelectAccent,
    this.onToggleAutoPlay,
    this.onTestSpeak,
  });

  final String accentTag;
  final bool autoPlayOnReveal;
  final bool busy;
  final String? statusMessage;
  final String? errorMessage;
  final ValueChanged<String>? onSelectAccent;
  final ValueChanged<bool>? onToggleAutoPlay;
  final VoidCallback? onTestSpeak;

  @override
  Widget build(BuildContext context) {
    final secondary = FixtureTokens.secondary(context);
    final accent = FixtureTokens.accent(context);
    final normalizedAccent = accentTag == 'en-GB' ? 'en-GB' : 'en-US';
    final accentLabel = pronunciationAccentLabel(normalizedAccent);
    final canToggleAutoPlay = !busy && onToggleAutoPlay != null;

    return FixturePanel(
      children: [
        const FixtureHeading('离线英语发音'),
        Text(
          '使用 iOS 系统原生离线语音合成朗读英文单词，无需联网；词根片断不自动拼读。',
          style: TextStyle(color: secondary),
        ),
        const Text(
          '默认口音',
          style: TextStyle(fontWeight: FixtureTypography.headingWeight),
        ),
        CupertinoSlidingSegmentedControl<String>(
          groupValue: normalizedAccent,
          onValueChanged: busy || onSelectAccent == null
              ? (_) {}
              : (value) {
                  if (value != null && value != normalizedAccent) {
                    onSelectAccent!(value);
                  }
                },
          children: const {
            'en-US': Padding(
              padding: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Text('美音'),
            ),
            'en-GB': Padding(
              padding: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Text('英音'),
            ),
          },
        ),
        MergeSemantics(
          child: Row(
            children: [
              const Expanded(
                child: Text(
                  '显示答案时自动朗读单词',
                  style: TextStyle(fontWeight: FixtureTypography.bodyWeight),
                ),
              ),
              const SizedBox(width: 12),
              Semantics(
                label: '显示答案时自动朗读单词开关',
                toggled: autoPlayOnReveal,
                enabled: canToggleAutoPlay,
                child: CupertinoSwitch(
                  value: autoPlayOnReveal,
                  activeTrackColor: FixtureTokens.warmAction.resolveFrom(
                    context,
                  ),
                  onChanged: canToggleAutoPlay ? onToggleAutoPlay : null,
                ),
              ),
            ],
          ),
        ),
        Semantics(
          button: true,
          label: '试听发音，当前$accentLabel',
          child: FixtureAction(
            label: '试听发音',
            onPressed: busy ? null : onTestSpeak,
          ),
        ),
        if (busy)
          Semantics(
            liveRegion: true,
            child: Text('正在朗读示例单词…', style: TextStyle(color: secondary)),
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
