import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../core/config/app_config.dart';
import '../../../core/di/injection.dart';
import '../../../core/mock/mock_backend.dart';
import '../../../shared/presentation/form_widgets.dart';
import '../../../shared/presentation/submit_cubit.dart';
import '../domain/auth_repository.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _submit = SubmitCubit();
  bool _obscure = true;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _submit.close();
    super.dispose();
  }

  Future<void> _signIn() async {
    if (!_formKey.currentState!.validate()) return;
    // La redirection vers l'accueil est faite par le router.
    await _submit.run(
      () => sl<AuthRepository>().signIn(
        email: _email.text,
        password: _password.text,
      ),
    );
  }

  void _fillDemo() {
    _email.text = MockBackend.demoEmail;
    _password.text = MockBackend.demoPassword;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: BlocBuilder<SubmitCubit, SubmitState>(
          bloc: _submit,
          builder: (context, state) => Form(
            key: _formKey,
            child: AutofillGroup(
              child: CenteredForm(
                children: [
                  Icon(
                    Icons.translate,
                    size: 56,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Calingo',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.headlineMedium,
                  ),
                  Text(
                    'Parlez bamoun, entendez ewondo — et inversement.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 32),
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
                    decoration: InputDecoration(
                      labelText: 'Mot de passe',
                      prefixIcon: const Icon(Icons.lock_outline),
                      suffixIcon: IconButton(
                        tooltip: _obscure ? 'Afficher' : 'Masquer',
                        icon: Icon(
                          _obscure ? Icons.visibility : Icons.visibility_off,
                        ),
                        onPressed: () => setState(() => _obscure = !_obscure),
                      ),
                    ),
                    obscureText: _obscure,
                    autofillHints: const [AutofillHints.password],
                    onFieldSubmitted: (_) => _signIn(),
                    validator: Validators.password,
                  ),
                  const SizedBox(height: 16),
                  if (state.error != null) ...[
                    ErrorBanner(state.error!),
                    const SizedBox(height: 16),
                  ],
                  SubmitButton(
                    label: 'Se connecter',
                    loading: state.isSubmitting,
                    onPressed: _signIn,
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: () => context.go(Routes.register),
                    child: const Text('Pas encore de compte ? Créer un compte'),
                  ),
                  if (sl<AppConfig>().useMocks) ...[
                    const SizedBox(height: 24),
                    _DemoHint(onFill: _fillDemo),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DemoHint extends StatelessWidget {
  const _DemoHint({required this.onFill});

  final VoidCallback onFill;

  @override
  Widget build(BuildContext context) {
    return Card.outlined(
      child: ListTile(
        leading: const Icon(Icons.science_outlined),
        title: const Text('Mode simulé'),
        subtitle: const Text(
          '${MockBackend.demoEmail} / ${MockBackend.demoPassword}',
        ),
        trailing: TextButton(onPressed: onFill, child: const Text('Remplir')),
      ),
    );
  }
}
