import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/models.dart';
import '../presenter/music_presenter.dart';
import 'common.dart';
import 'playlist_screens.dart';
import 'profile_screen.dart';
import 'song_detail_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final music = context.watch<MusicPresenter>();
    final tabs = [const _ForYouTab(), const _CatalogTab(), const PlaylistsTab(), const ProfileTab()];
    final Widget body;
    if (_tab == 3) {
      // Le profil et la déconnexion restent accessibles même si la musique ne charge pas.
      body = tabs[3];
    } else if (music.loading) {
      body = const Center(child: CircularProgressIndicator());
    } else if (music.error != null && music.songs.isEmpty) {
      body = ErrorRetry(error: music.error!, onRetry: music.load);
    } else {
      body = tabs[_tab];
    }
    return Scaffold(
      appBar: AppBar(title: Text(const ['Pour vous', 'Catalogue', 'Mes playlists', 'Profil'][_tab])),
      body: SafeArea(child: body),
      floatingActionButton: _tab == 2 && music.songs.isNotEmpty
          ? FloatingActionButton.extended(
              onPressed: () => openEditor(context),
              icon: const Icon(Icons.add),
              label: const Text('Nouvelle playlist'),
            )
          : null,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.explore_outlined), label: 'Pour vous'),
          NavigationDestination(icon: Icon(Icons.library_music_outlined), label: 'Catalogue'),
          NavigationDestination(icon: Icon(Icons.queue_music), label: 'Playlists'),
          NavigationDestination(icon: Icon(Icons.person_outline), label: 'Profil'),
        ],
      ),
    );
  }
}

class _SongTile extends StatelessWidget {
  const _SongTile(this.song, {this.note});
  final Song song;
  final String? note;

  @override
  Widget build(BuildContext context) => ListTile(
    leading: Cover(song.genre),
    title: Text(song.title, maxLines: 1, overflow: TextOverflow.ellipsis),
    subtitle: Text(note == null ? '${song.artist} · ${formatDuration(song.durationSeconds)}' : '${song.artist}\n$note'),
    isThreeLine: note != null,
    trailing: LikeButton(song.id),
    onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => SongDetailScreen(songId: song.id))),
  );
}

class _ForYouTab extends StatelessWidget {
  const _ForYouTab();

  @override
  Widget build(BuildContext context) {
    final music = context.watch<MusicPresenter>();
    return RefreshIndicator(
      onRefresh: music.load,
      child: ListView(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: Text(
              'Aimez, écoutez ou ajoutez des morceaux à vos playlists : cette liste s’adapte.',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ),
          if (music.recommendations.isEmpty)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Text('Vous connaissez déjà tout le catalogue.', textAlign: TextAlign.center),
            ),
          for (final r in music.recommendations) _SongTile(r.song, note: r.reason),
        ],
      ),
    );
  }
}

class _CatalogTab extends StatelessWidget {
  const _CatalogTab();

  @override
  Widget build(BuildContext context) {
    final songs = context.watch<MusicPresenter>().visibleSongs;
    return Column(
      children: [
        const CatalogFilters(),
        Expanded(
          child: songs.isEmpty
              ? const Center(child: Text('Aucun morceau ne correspond.'))
              : ListView.builder(itemCount: songs.length, itemBuilder: (_, i) => _SongTile(songs[i])),
        ),
      ],
    );
  }
}

/// Recherche, genre et tri, partagés par le catalogue et la composition de playlist.
class CatalogFilters extends StatelessWidget {
  const CatalogFilters({super.key});

  @override
  Widget build(BuildContext context) {
    final music = context.watch<MusicPresenter>();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  initialValue: music.search,
                  onChanged: music.setSearch,
                  decoration: const InputDecoration(
                    hintText: 'Titre, artiste ou album',
                    prefixIcon: Icon(Icons.search),
                    isDense: true,
                  ),
                ),
              ),
              PopupMenuButton<SongSort>(
                tooltip: 'Trier',
                icon: const Icon(Icons.sort),
                initialValue: music.sort,
                onSelected: music.setSort,
                itemBuilder: (_) => const [
                  PopupMenuItem(value: SongSort.title, child: Text('Titre')),
                  PopupMenuItem(value: SongSort.artist, child: Text('Artiste')),
                  PopupMenuItem(value: SongSort.duration, child: Text('Durée')),
                ],
              ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                for (final genre in music.genres)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(genre),
                      selected: music.genre == genre,
                      onSelected: (on) => music.setGenre(on ? genre : null),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
