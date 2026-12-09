import 'package:flutter/material.dart';

import '../../../../shared/presentation/formatters.dart';
import '../../../../shared/presentation/language_selector.dart';
import '../../domain/audio_services.dart';
import '../../domain/message.dart';
import '../../domain/message_repository.dart';

/// Actions disponibles sur une bulle.
class BubbleActions {
  const BubbleActions({
    required this.onPlay,
    required this.onConfirm,
    required this.onCorrect,
    required this.onCancel,
    required this.onRetry,
  });

  final void Function(Message message, AudioKind kind) onPlay;
  final void Function(Message message) onConfirm;
  final void Function(Message message) onCorrect;
  final void Function(Message message) onCancel;
  final void Function(Message message) onRetry;
}

String playbackKey(Message message, AudioKind kind) =>
    '${message.id}:${kind.name}';

String _stageLabel(MessageStatus status) => switch (status) {
  MessageStatus.sending => 'Envoi…',
  MessageStatus.transcribing => 'Reconnaissance vocale…',
  MessageStatus.translating => 'Traduction…',
  MessageStatus.synthesizing => 'Synthèse vocale…',
  _ => '',
};

/// Bulle de message (§8.3) : texte original et traduction affichés
/// séparément, lecture audio, état du traitement et actions de correction.
class MessageBubble extends StatefulWidget {
  const MessageBubble({
    required this.message,
    required this.mine,
    required this.otherName,
    required this.playback,
    required this.actions,
    super.key,
  });

  final Message message;
  final bool mine;
  final String otherName;
  final PlaybackState playback;
  final BubbleActions actions;

  @override
  State<MessageBubble> createState() => _MessageBubbleState();
}

class _MessageBubbleState extends State<MessageBubble> {
  bool _showOriginal = false;

  Message get m => widget.message;

  @override
  Widget build(BuildContext context) {
    if (m.error?.code == ProcessingErrorCode.cancelled) {
      return _SystemLine(widget.mine ? 'Message annulé' : '');
    }
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final background = widget.mine
        ? scheme.primaryContainer
        : scheme.surfaceContainerHigh;
    final foreground = widget.mine
        ? scheme.onPrimaryContainer
        : scheme.onSurface;

    final children = widget.mine
        ? _mineContent(context)
        : _theirContent(context);
    if (children.isEmpty) return const SizedBox.shrink();

    return Align(
      alignment: widget.mine ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * .8 > 480
              ? 480
              : MediaQuery.sizeOf(context).width * .8,
        ),
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
          decoration: BoxDecoration(
            color: background,
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(16),
              topRight: const Radius.circular(16),
              bottomLeft: Radius.circular(widget.mine ? 16 : 4),
              bottomRight: Radius.circular(widget.mine ? 4 : 16),
            ),
          ),
          child: DefaultTextStyle.merge(
            style: TextStyle(color: foreground),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: children,
            ),
          ),
        ),
      ),
    );
  }

  // --- Mes messages ----------------------------------------------------------

  List<Widget> _mineContent(BuildContext context) {
    final theme = Theme.of(context);
    final original = m.originalText;
    return [
      if (m.isVoice) ...[
        _AudioButton(
          label: 'Mon message',
          duration: m.audio?.duration,
          active: widget.playback.isActive(playbackKey(m, AudioKind.original)),
          onPressed: m.audio?.originalAvailable ?? false
              ? () => widget.actions.onPlay(m, AudioKind.original)
              : null,
        ),
        const SizedBox(height: 6),
      ],
      if (original != null)
        Text(original, style: theme.textTheme.bodyLarge)
      else if (m.status == MessageStatus.transcribing)
        _Pending(_stageLabel(m.status)),
      if (m.translation != null) ...[
        const Divider(height: 16),
        _TranslationBlock(translation: m.translation!, compact: true),
      ],
      if (m.status == MessageStatus.needsConfirmation) _confirmation(context),
      if (m.status == MessageStatus.failed) _failure(context),
      const SizedBox(height: 4),
      _Footer(message: m, mine: true),
    ];
  }

  Widget _confirmation(BuildContext context) {
    final confidence = ((m.transcription?.confidence ?? 0) * 100).round();
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: _Callout(
        icon: Icons.help_outline,
        title: 'Avons-nous bien compris ?',
        text:
            'La reconnaissance vocale n’est pas sûre du texte ci-dessus '
            '(confiance $confidence %). Confirmez-le, corrigez-le ou répétez '
            'votre message.',
        actions: [
          FilledButton.tonal(
            onPressed: () => widget.actions.onConfirm(m),
            child: const Text('Confirmer'),
          ),
          OutlinedButton(
            onPressed: () => widget.actions.onCorrect(m),
            child: const Text('Corriger'),
          ),
          TextButton(
            onPressed: () => widget.actions.onCancel(m),
            child: const Text('Répéter'),
          ),
        ],
      ),
    );
  }

  Widget _failure(BuildContext context) {
    final error = m.error;
    final lowConfidence = error?.code == ProcessingErrorCode.asrLowConfidence;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: _Callout(
        icon: lowConfidence ? Icons.hearing_disabled : Icons.error_outline,
        isError: true,
        title: lowConfidence ? 'Message non compris' : 'Échec du traitement',
        text: lowConfidence
            ? 'Réenregistrez votre message, en parlant distinctement et '
                  'près du micro.'
            : (error?.message ?? 'Une erreur est survenue.'),
        actions: [
          if (error?.retryable ?? false)
            FilledButton.tonal(
              onPressed: () => widget.actions.onRetry(m),
              child: const Text('Réessayer'),
            ),
        ],
      ),
    );
  }

  // --- Messages reçus --------------------------------------------------------

  List<Widget> _theirContent(BuildContext context) {
    final theme = Theme.of(context);
    final translation = m.translation;
    final name = widget.otherName;

    if (m.status == MessageStatus.failed) {
      return [
        _Pending(
          'Le message de $name n’a pas pu être transmis.',
          spinner: false,
        ),
      ];
    }
    if (m.status == MessageStatus.needsConfirmation) {
      return [_Pending('$name vérifie son message…')];
    }
    if (translation == null) {
      return [
        _Pending(
          m.isVoice
              ? '$name envoie un message vocal · ${_stageLabel(m.status)}'
              : '$name écrit · ${_stageLabel(m.status)}',
        ),
      ];
    }

    final ttsUnavailable = m.error?.code == ProcessingErrorCode.ttsUnavailable;
    return [
      if (m.audio?.translatedAvailable ?? false) ...[
        _AudioButton(
          label: 'Écouter en ${translation.targetLanguage.label.toLowerCase()}',
          active: widget.playback.isActive(
            playbackKey(m, AudioKind.translated),
          ),
          onPressed: () => widget.actions.onPlay(m, AudioKind.translated),
        ),
        const SizedBox(height: 6),
      ],
      Text(translation.text, style: theme.textTheme.bodyLarge),
      if (translation.confidence < .5 ||
          m.error?.code == ProcessingErrorCode.nmtUncertain)
        const Padding(
          padding: EdgeInsets.only(top: 6),
          child: _WarningChip('Traduction incertaine : vérifiez l’original'),
        ),
      if (ttsUnavailable)
        const Padding(
          padding: EdgeInsets.only(top: 6),
          child: _WarningChip('Audio traduit indisponible'),
        ),
      if (m.status.isProcessing)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: _Pending(_stageLabel(m.status)),
        ),
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          style: TextButton.styleFrom(
            padding: EdgeInsets.zero,
            visualDensity: VisualDensity.compact,
          ),
          icon: Icon(_showOriginal ? Icons.expand_less : Icons.expand_more),
          label: Text(_showOriginal ? 'Masquer l’original' : 'Voir l’original'),
          onPressed: () => setState(() => _showOriginal = !_showOriginal),
        ),
      ),
      if (_showOriginal) ...[
        Row(
          children: [
            LanguageBadge(translation.sourceLanguage),
            if (translation.viaPivot) ...[
              const SizedBox(width: 6),
              Text('via le français', style: theme.textTheme.labelSmall),
            ],
          ],
        ),
        const SizedBox(height: 4),
        if (m.originalText != null)
          Text(
            m.originalText!,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontStyle: FontStyle.italic,
            ),
          ),
        if (m.isVoice && (m.audio?.originalAvailable ?? false))
          _AudioButton(
            label: 'Voix originale',
            duration: m.audio?.duration,
            active: widget.playback.isActive(
              playbackKey(m, AudioKind.original),
            ),
            onPressed: () => widget.actions.onPlay(m, AudioKind.original),
          ),
      ],
      const SizedBox(height: 2),
      _Footer(message: m, mine: false),
    ];
  }
}

class _TranslationBlock extends StatelessWidget {
  const _TranslationBlock({required this.translation, this.compact = false});

  final Translation translation;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(Icons.translate, size: 14),
            const SizedBox(width: 4),
            LanguageBadge(translation.targetLanguage),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          translation.text,
          style: compact
              ? theme.textTheme.bodySmall
              : theme.textTheme.bodyLarge,
        ),
        if (translation.confidence < .5)
          const Padding(
            padding: EdgeInsets.only(top: 4),
            child: _WarningChip('Traduction incertaine'),
          ),
      ],
    );
  }
}

class _Footer extends StatelessWidget {
  const _Footer({required this.message, required this.mine});

  final Message message;
  final bool mine;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = theme.textTheme.labelSmall;
    final processing = message.status.isProcessing;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (mine && processing) ...[
          const SizedBox.square(
            dimension: 10,
            child: CircularProgressIndicator(strokeWidth: 1.5),
          ),
          const SizedBox(width: 6),
          Text(_stageLabel(message.status), style: style),
          const SizedBox(width: 8),
        ],
        Text(Formatters.time(message.sentAt), style: style),
        if (mine && message.status == MessageStatus.delivered) ...[
          const SizedBox(width: 4),
          Icon(Icons.done_all, size: 14, color: theme.colorScheme.primary),
        ],
      ],
    );
  }
}

class _AudioButton extends StatelessWidget {
  const _AudioButton({
    required this.label,
    required this.active,
    required this.onPressed,
    this.duration,
  });

  final String label;
  final bool active;
  final VoidCallback? onPressed;
  final Duration? duration;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton.filledTonal(
          tooltip: active ? 'Arrêter' : 'Écouter',
          visualDensity: VisualDensity.compact,
          icon: Icon(active ? Icons.stop : Icons.play_arrow),
          onPressed: onPressed,
        ),
        const SizedBox(width: 6),
        Flexible(child: Text(label, overflow: TextOverflow.ellipsis)),
        if (duration != null) ...[
          const SizedBox(width: 6),
          Text(
            Formatters.duration(duration!),
            style: Theme.of(context).textTheme.labelSmall,
          ),
        ],
      ],
    );
  }
}

class _Pending extends StatelessWidget {
  const _Pending(this.text, {this.spinner = true});

  final String text;
  final bool spinner;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (spinner) ...[
          const SizedBox.square(
            dimension: 12,
            child: CircularProgressIndicator(strokeWidth: 1.5),
          ),
          const SizedBox(width: 8),
        ],
        Flexible(
          child: Text(
            text,
            style: const TextStyle(fontStyle: FontStyle.italic),
          ),
        ),
      ],
    );
  }
}

class _WarningChip extends StatelessWidget {
  const _WarningChip(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.tertiary;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.warning_amber_rounded, size: 16, color: color),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            text,
            style: Theme.of(
              context,
            ).textTheme.labelSmall?.copyWith(color: color),
          ),
        ),
      ],
    );
  }
}

class _Callout extends StatelessWidget {
  const _Callout({
    required this.icon,
    required this.title,
    required this.text,
    required this.actions,
    this.isError = false,
  });

  final IconData icon;
  final String title;
  final String text;
  final List<Widget> actions;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final bg = isError ? scheme.errorContainer : scheme.secondaryContainer;
    final fg = isError ? scheme.onErrorContainer : scheme.onSecondaryContainer;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: fg),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(color: fg, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(text, style: TextStyle(color: fg)),
          if (actions.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 4, children: actions),
          ],
        ],
      ),
    );
  }
}

class _SystemLine extends StatelessWidget {
  const _SystemLine(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    if (text.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Center(
        child: Text(
          text,
          style: Theme.of(
            context,
          ).textTheme.labelSmall?.copyWith(fontStyle: FontStyle.italic),
        ),
      ),
    );
  }
}
