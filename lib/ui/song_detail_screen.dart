import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/models.dart';
import '../presenter/music_presenter.dart';
import 'common.dart';

class SongDetailScreen extends StatelessWidget {
  const SongDetailScreen({super.key, required this.songId});
  final int songId;

  Future<void> _listen(BuildContext context) => guard(context, () async {
    final opened = await context.read<MusicPresenter>().listen(songId);
    if (!opened && context.mounted) showMessage(context, 'Impossible d’ouvrir YouTube.');
  });

  @override
  Widget build(BuildContext context) {
    final song = context.watch<MusicPresenter>().song(songId);
    final text = Theme.of(context).textTheme;
    final plays = switch (song.playCount) {
      0 => 'Jamais écouté ici',
      1 => 'Écouté 1 fois',
      final n => 'Écouté $n fois',
    };
    return Scaffold(
      appBar: AppBar(actions: [LikeButton(songId)]),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
        children: [
          Center(child: Cover(song.genre, size: 220)),
          const SizedBox(height: 32),
          Text(song.title, style: text.headlineMedium?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text(song.artist, style: text.titleMedium),
          const SizedBox(height: 16),
          Text('${song.album}\n${song.genre} · ${formatDuration(song.durationSeconds)}\n$plays', style: text.bodyLarge),
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: () => _listen(context),
            icon: const Icon(Icons.open_in_new),
            label: const Text('Écouter sur YouTube'),
          ),
        ],
      ),
    );
  }
}
