import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../data/models.dart';
import '../presenter/music_presenter.dart';
import 'common.dart';
import 'home_screen.dart' show CatalogFilters;

Future<Playlist?> openEditor(BuildContext context, [Playlist? playlist]) =>
    Navigator.of(context).push<Playlist>(MaterialPageRoute(builder: (_) => PlaylistEditor(playlist: playlist)));

String _summary(int songs, int seconds) => '$songs ${songs > 1 ? 'morceaux' : 'morceau'} · ${formatDuration(seconds)}';

class PlaylistsTab extends StatelessWidget {
  const PlaylistsTab({super.key});

  @override
  Widget build(BuildContext context) {
    final playlists = context.watch<MusicPresenter>().playlists;
    if (playlists.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: Text('Aucune playlist pour l’instant. Composez la première.', textAlign: TextAlign.center),
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.only(bottom: 88),
      children: [
        for (final p in playlists)
          ListTile(
            leading: const Icon(Icons.queue_music),
            title: Text(p.name),
            subtitle: Text(_summary(p.songCount, p.durationSeconds)),
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => PlaylistScreen(id: p.id))),
          ),
      ],
    );
  }
}

class PlaylistScreen extends StatefulWidget {
  const PlaylistScreen({super.key, required this.id});
  final String id;

  @override
  State<PlaylistScreen> createState() => _PlaylistScreenState();
}

class _PlaylistScreenState extends State<PlaylistScreen> {
  Playlist? _playlist;
  ApiError? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final playlist = await context.read<MusicPresenter>().playlist(widget.id);
      if (mounted) setState(() => _playlist = playlist);
    } on ApiError catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _edit() async {
    final saved = await openEditor(context, _playlist);
    if (saved != null && mounted) setState(() => _playlist = saved);
  }

  Future<void> _delete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Supprimer « ${_playlist!.name} » ?'),
        content: const Text('Cette action est définitive.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Supprimer')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final deleted = await guard(context, () => context.read<MusicPresenter>().deletePlaylist(widget.id));
    if (deleted && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final playlist = _playlist;
    if (playlist == null) {
      return Scaffold(
        appBar: AppBar(),
        body: _error == null
            ? const Center(child: CircularProgressIndicator())
            : ErrorRetry(error: _error!, onRetry: _load),
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(playlist.name),
        actions: [
          IconButton(
            tooltip: 'Partager',
            icon: const Icon(Icons.share),
            onPressed: () => SharePlus.instance.share(ShareParams(text: playlist.shareText, subject: playlist.name)),
          ),
          IconButton(tooltip: 'Modifier', icon: const Icon(Icons.edit_outlined), onPressed: _edit),
          IconButton(tooltip: 'Supprimer', icon: const Icon(Icons.delete_outline), onPressed: _delete),
        ],
      ),
      body: ListView(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: Text(_summary(playlist.songs.length, totalDuration(playlist.songs))),
          ),
          for (final song in playlist.songs)
            ListTile(
              leading: Cover(song.genre),
              title: Text(song.title),
              subtitle: Text(song.artist),
              trailing: Text(formatDuration(song.durationSeconds)),
            ),
        ],
      ),
    );
  }
}

/// Composition : cases à cocher, durée totale en direct, puis nom. L'ordre de sélection devient l'ordre d'écoute.
class PlaylistEditor extends StatefulWidget {
  const PlaylistEditor({super.key, this.playlist});
  final Playlist? playlist;

  @override
  State<PlaylistEditor> createState() => _PlaylistEditorState();
}

class _PlaylistEditorState extends State<PlaylistEditor> {
  late final _name = TextEditingController(text: widget.playlist?.name);
  late final _selected = [...?widget.playlist?.songs.map((s) => s.id)];
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _busy = true);
    Playlist? saved;
    await guard(context, () async {
      saved = await context.read<MusicPresenter>().savePlaylist(widget.playlist?.id, _name.text.trim(), _selected);
    });
    if (!mounted) return;
    setState(() => _busy = false);
    if (saved != null) Navigator.of(context).pop(saved);
  }

  @override
  Widget build(BuildContext context) {
    final music = context.watch<MusicPresenter>();
    final songs = music.visibleSongs;
    final ready = !_busy && _selected.isNotEmpty && _name.text.trim().isNotEmpty;
    return Scaffold(
      appBar: AppBar(title: Text(widget.playlist == null ? 'Nouvelle playlist' : 'Modifier la playlist')),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: TextField(
                controller: _name,
                maxLength: 80,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(labelText: 'Nom de la playlist', counterText: ''),
              ),
            ),
            const CatalogFilters(),
            Expanded(
              child: ListView.builder(
                itemCount: songs.length,
                itemBuilder: (_, i) {
                  final song = songs[i];
                  return CheckboxListTile(
                    controlAffinity: ListTileControlAffinity.leading,
                    value: _selected.contains(song.id),
                    onChanged: (on) => setState(() => on! ? _selected.add(song.id) : _selected.remove(song.id)),
                    title: Text(song.title),
                    subtitle: Text('${song.artist} · ${formatDuration(song.durationSeconds)}'),
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Expanded(child: Text(_summary(_selected.length, totalDuration(_selected.map(music.song))))),
                  FilledButton(onPressed: ready ? _save : null, child: const Text('Enregistrer')),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
