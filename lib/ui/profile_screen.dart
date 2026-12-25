import 'package:material_ui/material_ui.dart';
import 'package:get_it/get_it.dart';
import 'package:provider/provider.dart';

import '../data/models.dart';
import '../presenter/music_presenter.dart';
import '../presenter/session_presenter.dart';
import '../repository/session_repository.dart';
import 'common.dart';

class ProfileTab extends StatefulWidget {
  const ProfileTab({super.key});

  @override
  State<ProfileTab> createState() => _ProfileTabState();
}

class _ProfileTabState extends State<ProfileTab> {
  final _repository = GetIt.instance<SessionRepository>();
  final _name = TextEditingController();
  Profile? _profile;
  List<String> _genres = const [];
  Set<String> _favorites = {};
  ApiError? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final profile = await _repository.profile();
      final genres = await _repository.genres();
      if (!mounted) return;
      setState(() {
        _profile = profile;
        _genres = genres;
        _name.text = profile.displayName;
        _favorites = profile.favoriteGenres.toSet();
      });
    } on ApiError catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _save() async {
    setState(() => _busy = true);
    final music = context.read<MusicPresenter>();
    final saved = await guard(context, () => _repository.updateProfile(_name.text.trim(), _favorites.toList()));
    if (!mounted) return;
    setState(() => _busy = false);
    if (!saved) return;
    showMessage(context, 'Profil enregistré.');
    await music.refreshRecommendations();
  }

  Future<void> _deleteAccount() async {
    final password = await showDialog<String>(context: context, builder: (_) => const _DeleteDialog());
    if (password == null || !mounted) return;
    await guard(context, () => context.read<SessionPresenter>().deleteAccount(password));
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (_error != null)
          ErrorRetry(error: _error!, onRetry: _load)
        else if (_profile == null)
          const Center(child: CircularProgressIndicator())
        else ...[
          Text(_profile!.email, style: text.bodyLarge),
          const SizedBox(height: 16),
          TextField(
            controller: _name,
            maxLength: 50,
            decoration: const InputDecoration(labelText: 'Nom affiché', counterText: ''),
          ),
          const SizedBox(height: 20),
          Text('Genres favoris', style: text.titleSmall),
          const SizedBox(height: 8),
          GenrePicker(genres: _genres, selected: _favorites, onChanged: (value) => setState(() => _favorites = value)),
          const SizedBox(height: 16),
          FilledButton(onPressed: _busy ? null : _save, child: const Text('Enregistrer')),
        ],
        const SizedBox(height: 24),
        const Divider(),
        ListTile(
          leading: const Icon(Icons.logout),
          title: const Text('Se déconnecter'),
          onTap: () => context.read<SessionPresenter>().logout(),
        ),
        ListTile(
          leading: const Icon(Icons.delete_forever_outlined),
          title: const Text('Supprimer mon compte'),
          onTap: _deleteAccount,
        ),
      ],
    );
  }
}

class _DeleteDialog extends StatefulWidget {
  const _DeleteDialog();

  @override
  State<_DeleteDialog> createState() => _DeleteDialogState();
}

class _DeleteDialogState extends State<_DeleteDialog> {
  final _password = TextEditingController();

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Supprimer votre compte ?'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text('Profil, likes, écoutes et playlists seront effacés définitivement.'),
        const SizedBox(height: 16),
        TextField(
          controller: _password,
          obscureText: true,
          decoration: const InputDecoration(labelText: 'Mot de passe'),
        ),
      ],
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Annuler')),
      FilledButton(onPressed: () => Navigator.pop(context, _password.text), child: const Text('Supprimer')),
    ],
  );
}
