import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../core/di/injection.dart';
import '../../../core/error/failures.dart';
import '../../../shared/presentation/form_widgets.dart';
import '../domain/conversation_repository.dart';

/// Ouverture d'un lien d'invitation `/join/:code` : rejoint la conversation
/// puis l'ouvre.
class JoinLinkPage extends StatefulWidget {
  const JoinLinkPage({required this.code, super.key});

  final String code;

  @override
  State<JoinLinkPage> createState() => _JoinLinkPageState();
}

class _JoinLinkPageState extends State<JoinLinkPage> {
  String? _error;

  @override
  void initState() {
    super.initState();
    _join();
  }

  Future<void> _join() async {
    setState(() => _error = null);
    try {
      final conversation = await sl<ConversationRepository>().join(widget.code);
      if (mounted) context.go(Routes.conversation(conversation.id));
    } on Failure catch (f) {
      if (mounted) setState(() => _error = f.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Invitation')),
      body: _error == null
          ? const Center(child: CircularProgressIndicator())
          : CenteredForm(
              children: [
                ErrorBanner(_error!),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () => context.go(Routes.home),
                  child: const Text('Retour à l’accueil'),
                ),
              ],
            ),
    );
  }
}
