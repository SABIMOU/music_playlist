import 'package:material_ui/material_ui.dart';
import 'package:get_it/get_it.dart';
import 'package:provider/provider.dart';

import '../data/models.dart';
import '../presenter/session_presenter.dart';
import '../repository/session_repository.dart';
import 'common.dart';

/// Connexion et création de compte.
class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController(), _email = TextEditingController(), _password = TextEditingController();
  bool _creating = false, _busy = false;
  List<String> _genres = const [];
  Set<String> _favorites = {};

  @override
  void dispose() {
    for (final c in [_name, _email, _password]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _switchMode() async {
    setState(() => _creating = !_creating);
    if (!_creating || _genres.isNotEmpty) return;
    try {
      final genres = await GetIt.instance<SessionRepository>().genres();
      if (mounted) setState(() => _genres = genres);
    } on ApiError {
      // Le choix des genres est facultatif : il reste possible depuis le profil.
    }
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    final session = context.read<SessionPresenter>();
    await guard(
      context,
      () => _creating
          ? session.register(_email.text.trim(), _password.text, _name.text.trim(), _favorites.toList())
          : session.login(_email.text.trim(), _password.text),
    );
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Form(
              key: _form,
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.all(24),
                children: [
                  const Align(alignment: Alignment.centerLeft, child: Cover('Rock', size: 88)),
                  const SizedBox(height: 24),
                  Text('Music Playlist', style: text.headlineMedium?.copyWith(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 4),
                  Text('Vos playlists, et des suggestions selon ce que vous aimez.', style: text.bodyLarge),
                  const SizedBox(height: 24),
                  if (_creating) ...[
                    TextFormField(
                      controller: _name,
                      decoration: const InputDecoration(labelText: 'Nom affiché'),
                      textInputAction: TextInputAction.next,
                      validator: (v) => v!.trim().isEmpty ? 'Indiquez un nom.' : null,
                    ),
                    const SizedBox(height: 16),
                  ],
                  TextFormField(
                    controller: _email,
                    decoration: const InputDecoration(labelText: 'Adresse e-mail'),
                    keyboardType: TextInputType.emailAddress,
                    autofillHints: const [AutofillHints.email],
                    textInputAction: TextInputAction.next,
                    validator: (v) => v!.contains('@') ? null : 'Indiquez une adresse e-mail valide.',
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _password,
                    decoration: InputDecoration(
                      labelText: 'Mot de passe',
                      helperText: _creating ? '10 caractères au minimum' : null,
                    ),
                    obscureText: true,
                    autofillHints: [_creating ? AutofillHints.newPassword : AutofillHints.password],
                    onFieldSubmitted: (_) => _submit(),
                    validator: (v) => v!.isEmpty || (_creating && v.length < 10)
                        ? 'Indiquez un mot de passe${_creating ? ' d’au moins 10 caractères' : ''}.'
                        : null,
                  ),
                  if (_creating && _genres.isNotEmpty) ...[
                    const SizedBox(height: 20),
                    Text('Vos genres favoris (facultatif)', style: text.titleSmall),
                    const SizedBox(height: 8),
                    GenrePicker(
                      genres: _genres,
                      selected: _favorites,
                      onChanged: (value) => setState(() => _favorites = value),
                    ),
                  ],
                  const SizedBox(height: 24),
                  FilledButton(
                    onPressed: _busy ? null : _submit,
                    child: Text(_creating ? 'Créer mon compte' : 'Se connecter'),
                  ),
                  TextButton(
                    onPressed: _busy ? null : _switchMode,
                    child: Text(_creating ? 'J’ai déjà un compte' : 'Créer un compte'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
