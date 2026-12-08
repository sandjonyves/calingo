import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/di/injection.dart';
import '../../../shared/domain/language.dart';
import '../../../shared/presentation/form_widgets.dart';
import '../../../shared/presentation/language_selector.dart';
import '../../../shared/presentation/submit_cubit.dart';
import '../../auth/domain/auth_repository.dart';
import '../../auth/presentation/auth_cubit.dart';

/// Profil et paramètres : nom, langue préférée, déconnexion.
class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key});

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  final _formKey = GlobalKey<FormState>();
  final _submit = SubmitCubit();
  late final TextEditingController _name;
  late Language _language;

  @override
  void initState() {
    super.initState();
    final user = context.read<AuthCubit>().state.user!;
    _name = TextEditingController(text: user.name);
    _language = user.language;
  }

  @override
  void dispose() {
    _name.dispose();
    _submit.close();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final ok = await _submit.run(
      () => sl<AuthRepository>().updateProfile(
        name: _name.text,
        language: _language,
      ),
    );
    if (ok && mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Profil enregistré.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthCubit>().state.user;
    if (user == null) return const SizedBox.shrink();
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Profil')),
      body: BlocBuilder<SubmitCubit, SubmitState>(
        bloc: _submit,
        builder: (context, state) => Form(
          key: _formKey,
          child: CenteredForm(
            children: [
              CircleAvatar(
                radius: 36,
                backgroundColor: languageColor(user.language),
                child: Text(
                  user.name.characters.first.toUpperCase(),
                  style: theme.textTheme.headlineMedium?.copyWith(
                    color: Colors.white,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                user.email,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium,
              ),
              const SizedBox(height: 24),
              TextFormField(
                controller: _name,
                decoration: const InputDecoration(labelText: 'Nom'),
                validator: Validators.name,
              ),
              const SizedBox(height: 24),
              Text(
                'Langue de communication',
                style: theme.textTheme.titleSmall,
              ),
              const SizedBox(height: 4),
              Text(
                'Le changement s’applique aux nouvelles conversations.',
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: 12),
              LanguageSelector(
                value: _language,
                onChanged: (l) => setState(() => _language = l),
              ),
              const SizedBox(height: 24),
              if (state.error != null) ...[
                ErrorBanner(state.error!),
                const SizedBox(height: 16),
              ],
              SubmitButton(
                label: 'Enregistrer',
                loading: state.isSubmitting,
                onPressed: _save,
              ),
              const SizedBox(height: 32),
              OutlinedButton.icon(
                icon: const Icon(Icons.logout),
                label: const Text('Se déconnecter'),
                onPressed: () => context.read<AuthCubit>().signOut(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
