import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/config/app_config.dart';
import '../../../core/di/injection.dart';
import '../../../core/error/failures.dart';
import '../../../shared/presentation/language_selector.dart';
import '../../auth/presentation/auth_cubit.dart';
import '../../conversations/domain/conversation.dart';
import '../../turn_taking/data/mock_session_channel.dart';
import '../../turn_taking/domain/session_channel.dart';
import '../domain/audio_services.dart';
import '../domain/message.dart';
import '../domain/message_repository.dart';
import 'conversation_cubit.dart';
import 'voice_recorder_cubit.dart';
import 'widgets/bottom_bar.dart';
import 'widgets/message_bubble.dart';

/// Écran de conversation, interface principale de l'application (§8.3).
class ConversationPage extends StatelessWidget {
  const ConversationPage({required this.conversationId, super.key});

  final String conversationId;

  @override
  Widget build(BuildContext context) {
    final myId = context.read<AuthCubit>().state.user!.id;
    return MultiBlocProvider(
      providers: [
        BlocProvider(
          create: (_) => ConversationCubit(
            conversationId: conversationId,
            myId: myId,
            conversations: sl(),
            messages: sl(),
            channel: sl<SessionChannel>(),
          )..start(),
        ),
        BlocProvider(
          create: (context) => VoiceRecorderCubit(
            sl(),
            maxDuration: sl<AppConfig>().maxVoiceDuration,
            onRecorded: (r) async {
              await context.read<ConversationCubit>().sendVoice(r);
            },
          ),
        ),
      ],
      child: const _ConversationView(),
    );
  }
}

class _ConversationView extends StatefulWidget {
  const _ConversationView();

  @override
  State<_ConversationView> createState() => _ConversationViewState();
}

class _ConversationViewState extends State<_ConversationView> {
  final AudioPlayerService _player = sl();

  @override
  void dispose() {
    unawaited(_player.stop());
    super.dispose();
  }

  ConversationCubit get _cubit => context.read<ConversationCubit>();

  Future<void> _play(Message message, AudioKind kind) async {
    try {
      await _player.toggle(
        playbackKey(message, kind),
        () => _cubit.audioUrl(message.id, kind),
      );
    } on Failure catch (f) {
      _cubit.notify(f.message, isError: true);
    }
  }

  Future<void> _correct(Message message) async {
    final controller = TextEditingController(
      text: message.transcription?.text ?? '',
    );
    final corrected = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Corriger le texte reconnu'),
        content: TextField(
          controller: controller,
          autofocus: true,
          minLines: 2,
          maxLines: 5,
          decoration: const InputDecoration(
            helperText: 'Le texte corrigé sera traduit puis envoyé.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: const Text('Envoyer'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (corrected != null && corrected.isNotEmpty) {
      await _cubit.confirm(message.id, correctedText: corrected);
    }
  }

  Future<void> _confirmClose() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Fermer la conversation ?'),
        content: const Text(
          'Plus aucun message ne pourra être échangé. '
          'L’historique reste consultable.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Fermer'),
          ),
        ],
      ),
    );
    if (ok ?? false) await _cubit.closeConversation();
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<ConversationCubit, ConversationState>(
      listenWhen: (a, b) => a.notice != b.notice && b.notice != null,
      listener: (context, state) {
        final notice = state.notice!;
        final scheme = Theme.of(context).colorScheme;
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(notice.message),
              backgroundColor: notice.isError ? scheme.error : null,
            ),
          );
      },
      builder: (context, state) {
        if (state.loading) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        if (state.fatalError != null) {
          return Scaffold(
            appBar: AppBar(),
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(state.fatalError!, textAlign: TextAlign.center),
              ),
            ),
          );
        }
        final otherName = state.other?.name ?? 'Votre interlocuteur';
        final view = state.turnView;
        return Scaffold(
          appBar: AppBar(
            titleSpacing: 0,
            title: _Title(state: state),
            actions: [_Menu(state: state, onClose: _confirmClose)],
          ),
          body: Column(
            children: [
              if (state.connection == ConnectionStatus.reconnecting ||
                  state.connection == ConnectionStatus.disconnected)
                _Banner(
                  icon: Icons.wifi_off,
                  text: state.connection == ConnectionStatus.reconnecting
                      ? 'Connexion perdue. Reconnexion en cours… '
                            'La conversation sera restaurée.'
                      : 'Hors ligne.',
                  color: Theme.of(context).colorScheme.errorContainer,
                ),
              if (state.conversation?.status == ConversationStatus.waiting)
                _WaitingBanner(code: state.conversation!.inviteCode),
              Expanded(
                child: StreamBuilder<PlaybackState>(
                  stream: _player.states,
                  initialData: _player.current,
                  builder: (context, playback) => _MessageList(
                    state: state,
                    playback: playback.data ?? PlaybackState.idle,
                    actions: BubbleActions(
                      onPlay: _play,
                      onConfirm: (m) => _cubit.confirm(m.id),
                      onCorrect: _correct,
                      onCancel: (m) => _cubit.cancel(m.id),
                      onRetry: (m) => _cubit.retry(m.id),
                    ),
                  ),
                ),
              ),
              ConversationBottomBar(
                view: view,
                otherName: otherName,
                onRequestTurn: _cubit.requestTurn,
                onReleaseTurn: () {
                  unawaited(context.read<VoiceRecorderCubit>().cancel());
                  _cubit.releaseTurn();
                },
                onAccept: _cubit.acceptTurn,
                onDecline: _cubit.declineTurn,
                onSendText: (text, {required audioRequested}) =>
                    _cubit.sendText(text, audioRequested: audioRequested),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _Title extends StatelessWidget {
  const _Title({required this.state});

  final ConversationState state;

  @override
  Widget build(BuildContext context) {
    final other = state.other;
    final theme = Theme.of(context);
    if (other == null) return const Text('Nouvelle conversation');
    return Row(
      children: [
        CircleAvatar(
          radius: 18,
          backgroundColor: languageColor(other.language),
          child: Text(
            other.name.characters.first.toUpperCase(),
            style: const TextStyle(color: Colors.white),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(other.name, overflow: TextOverflow.ellipsis),
              Row(
                children: [
                  Icon(
                    Icons.circle,
                    size: 8,
                    color: state.otherOnline
                        ? Colors.green
                        : theme.colorScheme.outline,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    '${state.otherOnline ? 'En ligne' : 'Hors ligne'} · '
                    '${other.language.label}',
                    style: theme.textTheme.labelSmall,
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

enum _MenuAction { code, simulateLoss, close }

class _Menu extends StatelessWidget {
  const _Menu({required this.state, required this.onClose});

  final ConversationState state;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<ConversationCubit>();
    final channel = cubit.channel;
    final conversation = state.conversation;
    return PopupMenuButton<_MenuAction>(
      tooltip: 'Options',
      onSelected: (action) async {
        switch (action) {
          case _MenuAction.code:
            await Clipboard.setData(
              ClipboardData(text: conversation!.inviteCode),
            );
            cubit.notify('Code ${conversation.inviteCode} copié.');
          case _MenuAction.simulateLoss:
            if (channel is MockSessionChannel) {
              unawaited(channel.simulateConnectionLoss());
            }
          case _MenuAction.close:
            onClose();
        }
      },
      itemBuilder: (context) => [
        if (conversation != null)
          PopupMenuItem(
            value: _MenuAction.code,
            child: Text('Copier le code (${conversation.inviteCode})'),
          ),
        if (channel is MockSessionChannel)
          const PopupMenuItem(
            value: _MenuAction.simulateLoss,
            child: Text('Simuler une coupure réseau'),
          ),
        if (conversation?.status != ConversationStatus.closed)
          const PopupMenuItem(
            value: _MenuAction.close,
            child: Text('Fermer la conversation'),
          ),
      ],
    );
  }
}

class _MessageList extends StatelessWidget {
  const _MessageList({
    required this.state,
    required this.playback,
    required this.actions,
  });

  final ConversationState state;
  final PlaybackState playback;
  final BubbleActions actions;

  @override
  Widget build(BuildContext context) {
    final messages = state.messages;
    if (messages.isEmpty) {
      final me = state.me?.language;
      final other = state.other?.language;
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text(
            me == null || other == null
                ? 'Les messages apparaîtront ici.'
                : 'Vous parlez ${me.label.toLowerCase()}, votre interlocuteur '
                      '${other.label.toLowerCase()}.\nChaque message est '
                      'traduit automatiquement.'
                      '${state.turnView.canCompose ? '' : '\n\nDemandez la parole pour commencer.'}',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    final otherName = state.other?.name ?? 'Votre interlocuteur';
    return ListView.builder(
      reverse: true,
      padding: const EdgeInsets.symmetric(vertical: 8),
      itemCount: messages.length,
      itemBuilder: (context, index) {
        final message = messages[messages.length - 1 - index];
        return MessageBubble(
          key: ValueKey(message.id),
          message: message,
          mine: message.senderId == state.myId,
          otherName: otherName,
          playback: playback,
          actions: actions,
        );
      },
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({required this.icon, required this.text, required this.color});

  final IconData icon;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          children: [
            Icon(icon, size: 18),
            const SizedBox(width: 10),
            Expanded(child: Text(text)),
          ],
        ),
      ),
    );
  }
}

class _WaitingBanner extends StatelessWidget {
  const _WaitingBanner({required this.code});

  final String code;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.secondaryContainer,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
        child: Row(
          children: [
            const Icon(Icons.person_add_alt, size: 18),
            const SizedBox(width: 10),
            Expanded(
              child: Text('Partagez le code $code avec votre interlocuteur.'),
            ),
            IconButton(
              tooltip: 'Copier le code',
              icon: const Icon(Icons.copy, size: 18),
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: code));
                if (context.mounted) {
                  context.read<ConversationCubit>().notify('Code copié.');
                }
              },
            ),
          ],
        ),
      ),
    );
  }
}
