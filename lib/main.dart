import 'package:material_ui/material_ui.dart';
import 'package:get_it/get_it.dart';
import 'package:url_launcher/url_launcher.dart';

import 'app.dart';
import 'data/api_client.dart';
import 'data/token_store.dart';
import 'presenter/music_presenter.dart';
import 'presenter/session_presenter.dart';
import 'repository/music_repository.dart';
import 'repository/session_repository.dart';

/// 10.0.2.2 désigne l'ordinateur depuis l'émulateur Android.
const _apiUrl = String.fromEnvironment('API_URL', defaultValue: 'http://10.0.2.2:8080');

void setUpInjection() {
  final di = GetIt.instance;
  di.registerLazySingleton<TokenStore>(SecureTokenStore.new);
  di.registerLazySingleton(() => ApiClient(_apiUrl, di()));
  di.registerLazySingleton<SessionRepository>(() => SessionRepositoryImpl(di()));
  di.registerLazySingleton<MusicRepository>(() => MusicRepositoryImpl(di()));
  di.registerFactory(() => SessionPresenter(di()));
  di.registerFactory(() => MusicPresenter(di(), (uri) => launchUrl(uri, mode: LaunchMode.externalApplication)));
}

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  setUpInjection();
  runApp(const PlaylistApp());
}
