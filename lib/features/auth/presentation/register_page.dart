import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../core/di/injection.dart';
import '../../../shared/domain/language.dart';
import '../../../shared/presentation/form_widgets.dart';
import '../../../shared/presentation/language_selector.dart';
import '../../../shared/presentation/submit_cubit.dart';
import '../domain/auth_repository.dart';

/// Inscription : nom, adresse, mot de passe et langue de communication.
class RegisterPage extends StatefulWidget {
  const RegisterPage({super.key});

  @override
  State<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends State<RegisterPage> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _submit = SubmitCubit();
  Language? _language;
  bool _languageMissing = false;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    _submit.close();
    super.dispose();
  }

  Future<void> _register() async {
    final formValid = _formKey.currentState!.validate();
    setState(() => _languageMissing = _language == null);
    if (!formValid || _language == null) return;
    await _submit.run(
      () => sl<AuthRepository>().signUp(
        name: _name.text,
        email: _email.text,
        password: _password.text,
        language: _language!,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Créer un compte'),
        leading: BackButton(onPressed: () => context.go(Routes.login)),
      ),
      body: SafeArea(
        child: BlocBuilder<SubmitCubit, SubmitState>(
          bloc: _submit,
          builder: (context, state) => Form(
            key: _formKey,
            child: CenteredForm(
              children: [
                TextFormField(
                  controller: _name,
                  decoration: const InputDecoration(
                    labelText: 'Nom',
                    prefixIcon: Icon(Icons.person_outline),
                  ),
                  textCapitalization: TextCapitalization.words,
                  autofillHints: const [AutofillHints.name],
                  textInputAction: TextInputAction.next,
                  validator: Validators.name,
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _email,
                  decoration: const InputDecoration(
                    labelText: 'Adresse électronique',
                    prefixIcon: Icon(Icons.email_outlined),
                  ),
                  keyboardType: TextInputType.emailAddress,
                  autofillHints: const [AutofillHints.email],
                  textInputAction: TextInputAction.next,
                  validator: Validators.email,
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _password,
                  decoration: const InputDecoration(
                    labelText: 'Mot de passe',
                    helperText: 'Au moins 6 caractères',
                    prefixIcon: Icon(Icons.lock_outline),
                  ),
                  obscureText: true,
                  autofillHints: const [AutofillHints.newPassword],
                  validator: Validators.password,
                ),
                const SizedBox(height: 24),
                Text(
                  'Dans quelle langue parlez-vous ?',
                  style: theme.textTheme.titleSmall,
                ),
                const SizedBox(height: 4),
                Text(
                  'Vous recevrez les messages de votre interlocuteur traduits '
                  'dans cette langue.',
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: 12),
                LanguageSelector(
                  value: _language,
                  onChanged: (l) => setState(() {
                    _language = l;
                    _languageMissing = false;
                  }),
                ),
                if (_languageMissing)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      'Choisissez votre langue.',
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                  ),
                const SizedBox(height: 24),
                if (state.error != null) ...[
                  ErrorBanner(state.error!),
                  const SizedBox(height: 16),
                ],
                SubmitButton(
                  label: 'Créer mon compte',
                  loading: state.isSubmitting,
                  onPressed: _register,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
