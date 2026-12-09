import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../shared/presentation/formatters.dart';
import '../../../turn_taking/presentation/turn_view.dart';
import '../voice_recorder_cubit.dart';

/// Barre inférieure de la conversation : état du tour de parole et zone de
/// saisie (texte ou voix), active seulement quand l'utilisateur a la parole.
class ConversationBottomBar extends StatelessWidget {
  const ConversationBottomBar({
    required this.view,
    required this.otherName,
    required this.onRequestTurn,
    required this.onReleaseTurn,
    required this.onAccept,
    required this.onDecline,
    required this.onSendText,
    super.key,
  });

  final TurnView view;
  final String otherName;
  final VoidCallback onRequestTurn;
  final VoidCallback onReleaseTurn;
  final VoidCallback onAccept;
  final VoidCallback onDecline;
  final Future<bool> Function(String text, {required bool audioRequested})
  onSendText;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surfaceContainer,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
          child: AnimatedSize(
            duration: const Duration(milliseconds: 200),
            child: view.canCompose
                ? _Composer(onSendText: onSendText, onRelease: onReleaseTurn)
                : _TurnStatus(
                    view: view,
                    otherName: otherName,
                    onRequestTurn: onRequestTurn,
                    onAccept: onAccept,
                    onDecline: onDecline,
                  ),
          ),
        ),
      ),
    );
  }
}

class _TurnStatus extends StatelessWidget {
  const _TurnStatus({
    required this.view,
    required this.otherName,
    required this.onRequestTurn,
    required this.onAccept,
    required this.onDecline,
  });

  final TurnView view;
  final String otherName;
  final VoidCallback onRequestTurn;
  final VoidCallback onAccept;
  final VoidCallback onDecline;

  @override
  Widget build(BuildContext context) {
    switch (view.kind) {
      case TurnViewKind.free:
        return SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            icon: const Icon(Icons.pan_tool_alt_outlined),
            label: const Text('Demander la parole'),
            onPressed: onRequestTurn,
          ),
        );
      case TurnViewKind.invitedMe:
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _StatusLine(
              icon: Icons.record_voice_over,
              text: '$otherName vous invite à répondre',
              trailing: view.expiresAt == null
                  ? null
                  : Countdown(until: view.expiresAt!),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: onDecline,
                    child: const Text('Plus tard'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton.icon(
                    icon: const Icon(Icons.mic),
                    label: const Text('Répondre'),
                    onPressed: onAccept,
                  ),
                ),
              ],
            ),
          ],
        );
      case TurnViewKind.requesting:
        return const _StatusLine(
          icon: Icons.hourglass_top,
          text: 'Demande de parole…',
          busy: true,
        );
      case TurnViewKind.myProcessing:
        return const _StatusLine(
          icon: Icons.translate,
          text: 'Traitement de votre message…',
          busy: true,
        );
      case TurnViewKind.otherSpeaking:
        return _StatusLine(
          icon: Icons.mic_none,
          text: '$otherName a la parole…',
        );
      case TurnViewKind.otherProcessing:
        return _StatusLine(
          icon: Icons.translate,
          text: 'Traduction du message de $otherName…',
          busy: true,
        );
      case TurnViewKind.waitingOtherReply:
        return _StatusLine(
          icon: Icons.schedule,
          text: 'En attente de la réponse de $otherName',
          trailing: view.expiresAt == null
              ? null
              : Countdown(until: view.expiresAt!),
        );
      case TurnViewKind.waitingParticipant:
        return const _StatusLine(
          icon: Icons.person_add_alt,
          text: 'En attente de votre interlocuteur',
        );
      case TurnViewKind.offline:
        return const _StatusLine(
          icon: Icons.cloud_off,
          text: 'Connexion en cours…',
          busy: true,
        );
      case TurnViewKind.closed:
        return const _StatusLine(
          icon: Icons.lock_outline,
          text: 'Conversation fermée',
        );
      case TurnViewKind.mySpeaking:
        return const SizedBox.shrink();
    }
  }
}

class _StatusLine extends StatelessWidget {
  const _StatusLine({
    required this.icon,
    required this.text,
    this.busy = false,
    this.trailing,
  });

  final IconData icon;
  final String text;
  final bool busy;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 40,
      child: Row(
        children: [
          if (busy)
            const SizedBox.square(
              dimension: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          else
            Icon(icon, size: 20),
          const SizedBox(width: 12),
          Expanded(child: Text(text)),
          ?trailing,
        ],
      ),
    );
  }
}

/// Compte à rebours jusqu'à [until] (délai de réponse, RG10).
class Countdown extends StatefulWidget {
  const Countdown({required this.until, super.key});

  final DateTime until;

  @override
  State<Countdown> createState() => _CountdownState();
}

class _CountdownState extends State<Countdown> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final remaining = widget.until.difference(DateTime.now());
    final seconds = remaining.isNegative ? 0 : remaining.inSeconds;
    return Chip(
      visualDensity: VisualDensity.compact,
      avatar: const Icon(Icons.timer_outlined, size: 16),
      label: Text('$seconds s'),
    );
  }
}

class _Composer extends StatefulWidget {
  const _Composer({required this.onSendText, required this.onRelease});

  final Future<bool> Function(String text, {required bool audioRequested})
  onSendText;
  final VoidCallback onRelease;

  @override
  State<_Composer> createState() => _ComposerState();
}

class _ComposerState extends State<_Composer> {
  final _text = TextEditingController();
  bool _audioRequested = false;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _text.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _text.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    final ok = await widget.onSendText(text, audioRequested: _audioRequested);
    if (!mounted) return;
    setState(() => _sending = false);
    if (ok) _text.clear();
  }

  @override
  Widget build(BuildContext context) {
    final recorder = context.watch<VoiceRecorderCubit>();
    final recording = recorder.state;
    if (recording.isActive) {
      return _RecordingRow(state: recording, cubit: recorder);
    }
    final hasText = _text.text.trim().isNotEmpty;
    final theme = Theme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Icon(Icons.mic, size: 16, color: theme.colorScheme.primary),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                'Vous avez la parole',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: theme.colorScheme.primary,
                ),
              ),
            ),
            TextButton(
              onPressed: widget.onRelease,
              child: const Text('Rendre la parole'),
            ),
          ],
        ),
        if (recording.error != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text(
              recording.error!,
              style: TextStyle(color: theme.colorScheme.error),
            ),
          ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            IconButton(
              tooltip: _audioRequested
                  ? 'Audio traduit : activé'
                  : 'Audio traduit : désactivé',
              isSelected: _audioRequested,
              icon: const Icon(Icons.volume_off_outlined),
              selectedIcon: const Icon(Icons.volume_up),
              onPressed: () =>
                  setState(() => _audioRequested = !_audioRequested),
            ),
            Expanded(
              child: TextField(
                controller: _text,
                minLines: 1,
                maxLines: 5,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => _send(),
                decoration: const InputDecoration(
                  hintText: 'Écrire un message…',
                  isDense: true,
                ),
              ),
            ),
            const SizedBox(width: 8),
            if (hasText)
              IconButton.filled(
                tooltip: 'Envoyer',
                icon: _sending
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.send),
                onPressed: _sending ? null : _send,
              )
            else
              IconButton.filled(
                tooltip: 'Enregistrer un message vocal',
                icon: const Icon(Icons.mic),
                onPressed: recorder.start,
              ),
          ],
        ),
      ],
    );
  }
}

class _RecordingRow extends StatelessWidget {
  const _RecordingRow({required this.state, required this.cubit});

  final RecorderState state;
  final VoiceRecorderCubit cubit;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final max = cubit.maxDuration;
    final progress = max.inMilliseconds == 0
        ? 0.0
        : state.elapsed.inMilliseconds / max.inMilliseconds;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        LinearProgressIndicator(value: progress.clamp(0, 1)),
        const SizedBox(height: 8),
        Row(
          children: [
            IconButton(
              tooltip: 'Annuler',
              icon: const Icon(Icons.delete_outline),
              onPressed: cubit.cancel,
            ),
            Icon(Icons.fiber_manual_record, color: scheme.error, size: 16),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                state.status == RecorderStatus.recording
                    ? 'Enregistrement · ${Formatters.duration(state.elapsed)}'
                          ' / ${Formatters.duration(max)}'
                    : 'Préparation…',
              ),
            ),
            IconButton.filled(
              tooltip: 'Envoyer le message vocal',
              icon: state.status == RecorderStatus.stopping
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.send),
              onPressed: state.status == RecorderStatus.recording
                  ? cubit.stopAndSend
                  : null,
            ),
          ],
        ),
      ],
    );
  }
}
