import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../core/config/app_config.dart';
import '../../../core/di/injection.dart';
import '../../../shared/presentation/form_widgets.dart';
import '../../../shared/presentation/submit_cubit.dart';
import '../domain/conversation.dart';
import '../domain/conversation_repository.dart';
import 'invite_link.dart';

/// Création d'une conversation ou participation par code (tableau 14).
class NewConversationPage extends StatefulWidget {
  const NewConversationPage({super.key});

  @override
  State<NewConversationPage> createState() => _NewConversationPageState();
}

class _NewConversationPageState extends State<NewConversationPage> {
  final _createSubmit = SubmitCubit();
  final _joinSubmit = SubmitCubit();
  final _joinForm = GlobalKey<FormState>();
  final _code = TextEditingController();
  Conversation? _created;

  @override
  void dispose() {
    _createSubmit.close();
    _joinSubmit.close();
    _code.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    await _createSubmit.run(() async {
      final conversation = await sl<ConversationRepository>().create();
      if (mounted) setState(() => _created = conversation);
    });
  }

  Future<void> _join() async {
    if (!_joinForm.currentState!.validate()) return;
    Conversation? joined;
    final ok = await _joinSubmit.run(() async {
      joined = await sl<ConversationRepository>().join(_code.text);
    });
    if (ok && mounted) {
      context.pushReplacement(Routes.conversation(joined!.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Nouvelle conversation')),
      body: CenteredForm(
        children: [
          Text('Inviter quelqu’un', style: theme.textTheme.titleMedium),
          const SizedBox(height: 4),
          Text(
            'Créez une conversation puis partagez son code avec une personne '
            'qui parle l’autre langue.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          if (_created == null)
            BlocBuilder<SubmitCubit, SubmitState>(
              bloc: _createSubmit,
              builder: (context, state) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (state.error != null) ...[
                    ErrorBanner(state.error!),
                    const SizedBox(height: 12),
                  ],
                  SubmitButton(
                    label: 'Créer une conversation',
                    loading: state.isSubmitting,
                    onPressed: _create,
                  ),
                ],
              ),
            )
          else
            _InviteCard(
              conversation: _created!,
              onOpen: () =>
                  context.pushReplacement(Routes.conversation(_created!.id)),
            ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Row(
              children: [
                Expanded(child: Divider()),
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: 12),
                  child: Text('ou'),
                ),
                Expanded(child: Divider()),
              ],
            ),
          ),
          Text(
            'Rejoindre une conversation',
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: 12),
          BlocBuilder<SubmitCubit, SubmitState>(
            bloc: _joinSubmit,
            builder: (context, state) => Form(
              key: _joinForm,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextFormField(
                    controller: _code,
                    decoration: const InputDecoration(
                      labelText: 'Code d’invitation',
                      hintText: 'ex. K7QX2M',
                      prefixIcon: Icon(Icons.vpn_key_outlined),
                    ),
                    textCapitalization: TextCapitalization.characters,
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp('[a-zA-Z0-9]')),
                      LengthLimitingTextInputFormatter(6),
                    ],
                    validator: (v) => (v?.trim().length ?? 0) == 6
                        ? null
                        : 'Le code contient 6 caractères.',
                    onFieldSubmitted: (_) => _join(),
                  ),
                  const SizedBox(height: 12),
                  if (state.error != null) ...[
                    ErrorBanner(state.error!),
                    const SizedBox(height: 12),
                  ],
                  SubmitButton(
                    label: 'Rejoindre',
                    loading: state.isSubmitting,
                    onPressed: _join,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _InviteCard extends StatelessWidget {
  const _InviteCard({required this.conversation, required this.onOpen});

  final Conversation conversation;
  final VoidCallback onOpen;

  Future<void> _copy(BuildContext context, String text, String what) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('$what copié.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final link = inviteLink(sl<AppConfig>(), conversation.inviteCode);
    return Card.filled(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Code d’invitation', style: theme.textTheme.labelLarge),
            const SizedBox(height: 8),
            SelectableText(
              conversation.inviteCode,
              textAlign: TextAlign.center,
              style: theme.textTheme.displaySmall?.copyWith(
                letterSpacing: 6,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              children: [
                TextButton.icon(
                  icon: const Icon(Icons.copy),
                  label: const Text('Copier le code'),
                  onPressed: () =>
                      _copy(context, conversation.inviteCode, 'Code'),
                ),
                if (link != null)
                  TextButton.icon(
                    icon: const Icon(Icons.link),
                    label: const Text('Copier le lien'),
                    onPressed: () => _copy(context, link, 'Lien'),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            FilledButton.icon(
              icon: const Icon(Icons.chat_outlined),
              label: const Text('Ouvrir la conversation'),
              onPressed: onOpen,
            ),
          ],
        ),
      ),
    );
  }
}
