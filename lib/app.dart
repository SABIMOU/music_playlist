import 'package:material_ui/material_ui.dart';
import 'package:get_it/get_it.dart';
import 'package:provider/provider.dart';

import 'presenter/music_presenter.dart';
import 'presenter/session_presenter.dart';
import 'ui/auth_screen.dart';
import 'ui/home_screen.dart';

class PlaylistApp extends StatelessWidget {
  const PlaylistApp({super.key});

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (_) => GetIt.instance<SessionPresenter>()..restore(),
    child: Consumer<SessionPresenter>(
      builder: (_, session, _) => switch (session.status) {
        SessionStatus.loading => _app(const Scaffold(body: Center(child: CircularProgressIndicator()))),
        SessionStatus.signedOut => _app(const AuthScreen()),
        // L'état musical naît et disparaît avec la session : rien ne passe d'un compte à l'autre.
        SessionStatus.signedIn => ChangeNotifierProvider(
          create: (_) => GetIt.instance<MusicPresenter>()..load(),
          child: _app(const HomeScreen()),
        ),
      },
    ),
  );

  /// La clé recrée la navigation à chaque changement d'espace, donc aucun écran privé ne reste ouvert.
  Widget _app(Widget home) => MaterialApp(
    key: ValueKey(home.runtimeType),
    title: 'Music Playlist',
    debugShowCheckedModeBanner: false,
    theme: _theme(Brightness.light),
    darkTheme: _theme(Brightness.dark),
    home: home,
  );

  ThemeData _theme(Brightness brightness) => ThemeData(
    colorScheme: ColorScheme.fromSeed(
      seedColor: const Color(0xFFB4472E),
      brightness: brightness,
      dynamicSchemeVariant: DynamicSchemeVariant.fidelity,
    ),
    inputDecorationTheme: const InputDecorationTheme(border: OutlineInputBorder()),
  );
}
