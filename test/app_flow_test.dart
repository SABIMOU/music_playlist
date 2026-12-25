import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:material_ui/material_ui.dart';
import 'package:playlist_app/app.dart';
import 'package:playlist_app/data/models.dart';
import 'package:playlist_app/presenter/music_presenter.dart';
import 'package:playlist_app/presenter/session_presenter.dart';
import 'package:playlist_app/repository/session_repository.dart';

import 'fakes.dart';

void main() {
  late FakeSessionRepository session;
  late FakeMusicRepository music;

  Future<void> start(WidgetTester tester, {required bool signedIn}) async {
    session = FakeSessionRepository(signedIn: signedIn);
    music = FakeMusicRepository();
    final di = GetIt.instance;
    await di.reset();
    di.registerSingleton<SessionRepository>(session);
    di.registerFactory(() => SessionPresenter(session));
    di.registerFactory(() => MusicPresenter(music, (_) async => true));
    await tester.pumpWidget(const PlaylistApp());
    await tester.pumpAndSettle();
  }

  Finder field(String label) => find.widgetWithText(TextField, label);

  testWidgets('la connexion explique une erreur puis ouvre l’application', (tester) async {
    await start(tester, signedIn: false);
    await tester.enterText(field('Adresse e-mail'), 'sara@test.invalid');
    await tester.enterText(field('Mot de passe'), 'mauvais');
    await tester.tap(find.text('Se connecter'));
    await tester.pumpAndSettle();
    expect(find.text('Adresse e-mail ou mot de passe incorrect.'), findsOneWidget);

    await tester.enterText(field('Mot de passe'), 'bon-mot-de-passe');
    await tester.tap(find.text('Se connecter'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Dans vos goûts : Rock'), findsOneWidget);
  });

  testWidgets('l’inscription transmet les genres choisis', (tester) async {
    await start(tester, signedIn: false);
    await tester.tap(find.text('Créer un compte'));
    await tester.pumpAndSettle();
    await tester.enterText(field('Nom affiché'), 'Adam');
    await tester.enterText(field('Adresse e-mail'), 'adam@test.invalid');
    await tester.enterText(field('Mot de passe'), 'bon-mot-de-passe');
    await tester.tap(find.text('Rock'));
    await tester.scrollUntilVisible(find.text('Créer mon compte'), 100, scrollable: find.byType(Scrollable).first);
    await tester.tap(find.text('Créer mon compte'));
    await tester.pumpAndSettle();
    expect(session.current.favoriteGenres, ['Rock']);
    expect(find.byType(NavigationBar), findsOneWidget);
  });

  testWidgets('aimer une suggestion la retire de la liste', (tester) async {
    await start(tester, signedIn: true);
    expect(find.text('Time'), findsOneWidget);
    await tester.tap(find.descendant(of: find.widgetWithText(ListTile, 'Time'), matching: find.byType(IconButton)));
    await tester.pumpAndSettle();
    expect(find.text('Time'), findsNothing);
  });

  testWidgets('composer, modifier puis supprimer une playlist', (tester) async {
    await start(tester, signedIn: true);
    await tester.tap(find.text('Playlists'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Nouvelle playlist'));
    await tester.pumpAndSettle();
    await tester.enterText(field('Nom de la playlist'), 'Soirée');
    await tester.tap(find.text('Time'));
    await tester.tap(find.text('So What'));
    await tester.pumpAndSettle();
    expect(find.text('2 morceaux · 16:15'), findsOneWidget);
    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();
    expect(music.saved.single.songs.map((s) => s.id), [1, 2]);

    await tester.tap(find.text('Soirée'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Modifier'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Time'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Enregistrer'));
    await tester.pumpAndSettle();
    expect(find.text('1 morceau · 9:22'), findsOneWidget);

    await tester.tap(find.byTooltip('Supprimer'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Supprimer'));
    await tester.pumpAndSettle();
    expect(music.saved, isEmpty);
    expect(find.textContaining('Aucune playlist'), findsOneWidget);
  });

  testWidgets('une session expirée ramène à la connexion, même depuis un écran ouvert', (tester) async {
    await start(tester, signedIn: true);
    await tester.tap(find.text('Time'));
    await tester.pumpAndSettle();
    expect(find.text('Écouter sur YouTube'), findsOneWidget);
    session.expired.add(null);
    await tester.pumpAndSettle();
    expect(find.text('Se connecter'), findsOneWidget);
    expect(find.text('Écouter sur YouTube'), findsNothing);
  });

  testWidgets('sans réseau, un message permet de réessayer', (tester) async {
    await start(tester, signedIn: true);
    music.failure = const ApiError('network');
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(const PlaylistApp());
    await tester.pumpAndSettle();
    expect(find.textContaining('Serveur injoignable'), findsOneWidget);
    music.failure = null;
    await tester.tap(find.text('Réessayer'));
    await tester.pumpAndSettle();
    expect(find.text('Time'), findsOneWidget);
  });
}
