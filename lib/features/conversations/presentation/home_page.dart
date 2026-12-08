import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../core/di/injection.dart';
import '../../../shared/presentation/formatters.dart';
import '../../../shared/presentation/language_selector.dart';
import '../../auth/presentation/auth_cubit.dart';
import '../../chat/domain/message.dart';
import '../domain/conversation.dart';
import 'home_cubit.dart';

/// Écran d'accueil : conversations de l'utilisateur (§8.1).
class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => HomeCubit(sl())..load(),
      child: const _HomeView(),
    );
  }
}

class _HomeView extends StatelessWidget {
  const _HomeView();

  Future<void> _open(BuildContext context, String location) async {
    await context.push(location);
    // Au retour, on rafraîchit (derniers messages, statuts).
    if (context.mounted) await context.read<HomeCubit>().load();
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthCubit>().state.user;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Conversations'),
        actions: [
          if (user != null)
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: Center(child: LanguageBadge(user.language)),
            ),
          IconButton(
            tooltip: 'Profil',
            icon: const Icon(Icons.account_circle_outlined),
            onPressed: () => _open(context, Routes.profile),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _open(context, Routes.newConversation),
        icon: const Icon(Icons.add_comment_outlined),
        label: const Text('Nouvelle conversation'),
      ),
      body: BlocBuilder<HomeCubit, HomeState>(
        builder: (context, state) {
          if (state.loading && state.conversations.isEmpty) {
            return const Center(child: CircularProgressIndicator());
          }
          if (state.error != null && state.conversations.isEmpty) {
            return _Message(
              icon: Icons.cloud_off,
              text: state.error!,
              action: TextButton(
                onPressed: context.read<HomeCubit>().load,
                child: const Text('Réessayer'),
              ),
            );
          }
          if (state.conversations.isEmpty) {
            return const _Message(
              icon: Icons.forum_outlined,
              text:
                  'Aucune conversation pour le moment.\n'
                  'Créez-en une ou rejoignez celle d’un proche avec son code.',
            );
          }
          return RefreshIndicator(
            onRefresh: context.read<HomeCubit>().load,
            child: ListView.separated(
              padding: const EdgeInsets.only(bottom: 96),
              itemCount: state.conversations.length,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (context, index) {
                final conversation = state.conversations[index];
                return _ConversationTile(
                  conversation: conversation,
                  myId: user?.id ?? '',
                  onTap: () =>
                      _open(context, Routes.conversation(conversation.id)),
                );
              },
            ),
          );
        },
      ),
    );
  }
}

class _ConversationTile extends StatelessWidget {
  const _ConversationTile({
    required this.conversation,
    required this.myId,
    required this.onTap,
  });

  final Conversation conversation;
  final String myId;
  final VoidCallback onTap;

  String _preview() {
    final last = conversation.lastMessage;
    if (last == null) {
      return switch (conversation.status) {
        ConversationStatus.waiting =>
          'En attente de votre interlocuteur · code ${conversation.inviteCode}',
        _ => 'Aucun message',
      };
    }
    final mine = last.senderId == myId;
    final text = mine
        ? last.originalText
        : (last.translation?.text ?? last.originalText);
    final prefix = mine ? 'Vous : ' : '';
    if (last.isVoice && text == null) return '${prefix}Message vocal';
    if (last.status == MessageStatus.failed) {
      const failed = 'Échec de l’envoi';
      return '$prefix$failed';
    }
    return '$prefix${text ?? '…'}';
  }

  @override
  Widget build(BuildContext context) {
    final other = conversation.otherThan(myId);
    final theme = Theme.of(context);
    final closed = conversation.status == ConversationStatus.closed;
    return ListTile(
      onTap: onTap,
      leading: CircleAvatar(
        backgroundColor: other == null
            ? theme.colorScheme.surfaceContainerHighest
            : languageColor(other.language),
        child: other == null
            ? const Icon(Icons.hourglass_empty)
            : Text(
                other.name.characters.first.toUpperCase(),
                style: const TextStyle(color: Colors.white),
              ),
      ),
      title: Row(
        children: [
          Flexible(
            child: Text(
              other?.name ?? 'Nouvelle conversation',
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (other != null) ...[
            const SizedBox(width: 8),
            LanguageBadge(other.language),
          ],
          if (closed) ...[
            const SizedBox(width: 8),
            Text('Fermée', style: theme.textTheme.labelSmall),
          ],
        ],
      ),
      subtitle: Text(_preview(), maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: Text(
        Formatters.activity(conversation.lastActivity),
        style: theme.textTheme.labelSmall,
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.icon, required this.text, this.action});

  final IconData icon;
  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 56, color: Theme.of(context).colorScheme.outline),
            const SizedBox(height: 16),
            Text(text, textAlign: TextAlign.center),
            ?action,
          ],
        ),
      ),
    );
  }
}
