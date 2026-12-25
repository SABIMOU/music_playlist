import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/models.dart';
import '../presenter/music_presenter.dart';

void showMessage(BuildContext context, String message) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(message)));

/// Exécute une action et affiche son erreur. Renvoie faux si elle a échoué.
Future<bool> guard(BuildContext context, Future<void> Function() action) async {
  try {
    await action();
    return true;
  } on ApiError catch (e) {
    if (context.mounted) showMessage(context, e.message);
    return false;
  }
}

/// Pochette dessinée : un disque dont l'étiquette a la couleur du genre. Aucune image protégée n'est utilisée.
class Cover extends StatelessWidget {
  const Cover(this.genre, {super.key, this.size = 48});
  final String genre;
  final double size;

  static const _colors = {
    'Rock': Color(0xFFD9532C),
    'Pop': Color(0xFFE0A526),
    'Soul': Color(0xFF9C3D6B),
    'Folk': Color(0xFF6E8B3D),
    'Jazz': Color(0xFF2F6DA8),
    'Électro': Color(0xFF6A55C2),
    'Maghreb': Color(0xFF1F8A78),
  };

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(size: Size.square(size), painter: _DiscPainter(_colors[genre] ?? const Color(0xFF777777))),
  );
}

class _DiscPainter extends CustomPainter {
  _DiscPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero), r = size.width / 2;
    canvas.drawCircle(center, r, Paint()..color = const Color(0xFF1C1A19));
    final groove = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = r / 40
      ..color = const Color(0x33FFFFFF);
    for (final k in [0.58, 0.7, 0.82, 0.92]) {
      canvas.drawCircle(center, r * k, groove);
    }
    canvas.drawCircle(center, r * 0.44, Paint()..color = color);
    canvas.drawCircle(center, r * 0.07, Paint()..color = const Color(0xFFF7F3EE));
  }

  @override
  bool shouldRepaint(_DiscPainter old) => old.color != color;
}

class LikeButton extends StatelessWidget {
  const LikeButton(this.songId, {super.key});
  final int songId;

  @override
  Widget build(BuildContext context) {
    final music = context.watch<MusicPresenter>();
    final liked = music.song(songId).liked;
    return IconButton(
      tooltip: liked ? 'Ne plus aimer' : 'Aimer',
      isSelected: liked,
      icon: const Icon(Icons.favorite_border),
      selectedIcon: Icon(Icons.favorite, color: Theme.of(context).colorScheme.primary),
      onPressed: () => guard(context, () => music.toggleLike(songId)),
    );
  }
}

/// Choix de plusieurs genres, à l'inscription et dans le profil.
class GenrePicker extends StatelessWidget {
  const GenrePicker({super.key, required this.genres, required this.selected, required this.onChanged});
  final List<String> genres;
  final Set<String> selected;
  final ValueChanged<Set<String>> onChanged;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final genre in genres)
        FilterChip(
          label: Text(genre),
          selected: selected.contains(genre),
          onSelected: (on) => onChanged(on ? {...selected, genre} : ({...selected}..remove(genre))),
        ),
    ],
  );
}

class ErrorRetry extends StatelessWidget {
  const ErrorRetry({super.key, required this.error, required this.onRetry});
  final ApiError error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(error.message, textAlign: TextAlign.center),
          const SizedBox(height: 16),
          FilledButton(onPressed: onRetry, child: const Text('Réessayer')),
        ],
      ),
    ),
  );
}
