# Music Playlist

Application mobile Flutter pour composer des playlists et recevoir des suggestions selon ses likes, ses écoutes et ses genres favoris. Elle s'appuie sur une API Kotlin et PostgreSQL.

| Pour vous | Catalogue | Composer | Playlist |
|---|---|---|---|
| ![Suggestions et leur raison](docs/captures/pour-vous.png) | ![Recherche, genres et tri](docs/captures/catalogue.png) | ![Sélection et durée totale](docs/captures/composer.png) | ![Playlist enregistrée](docs/captures/playlist.png) |

Le projet a commencé en octobre 2025 par un travail pratique : composer une playlist parmi huit morceaux, sans serveur. Les comptes, l'API, la base de données et les recommandations ont été ajoutés en décembre 2026.

## Lancer le projet

Il faut Docker et Flutter 3.50.

```bash
docker compose up --build        # API sur le port 8080, avec PostgreSQL
flutter pub get
flutter run                      # émulateur Android
```

Ailleurs que sur l'émulateur Android, indiquez l'adresse de l'API :

```bash
flutter run --dart-define=API_URL=http://192.168.1.20:8080   # téléphone sur le même réseau
```

La version de débogage accepte le HTTP local. La version release exige une adresse HTTPS.

## Fonctions

- Création de compte, connexion, profil avec genres favoris, suppression du compte
- Catalogue avec recherche, filtre par genre et tri par titre, artiste ou durée
- Likes et historique d'écoutes
- Playlists : création avec durée totale en direct, modification, suppression, partage
- Suggestions personnalisées, chacune avec sa raison

L'application n'héberge pas de musique. « Écouter » ouvre une recherche YouTube et compte une écoute.

## Architecture

```
lib/                Flutter · Provider · GetIt
  data/             modèles, client HTTP, jetons
  repository/       contrats d'accès aux données et leur version HTTP
  presenter/        état des écrans (ChangeNotifier)
  ui/               écrans
api/                Kotlin · Ktor · SQL · Flyway
  Accounts          comptes, sessions, profils
  Library           catalogue, likes, écoutes, playlists
  Recommender       calcul des suggestions, sans dépendance technique
```

Les présentateurs ne connaissent que les contrats de `repository/`. Les tests remplacent donc le serveur sans toucher aux écrans.

## Comment les suggestions sont calculées

1. Chaque morceau connu reçoit un poids : like (3), présence dans une playlist (2), écoutes (croissance logarithmique). Une écoute perd de son poids avec le temps, environ deux tiers en 30 jours.
2. Ces poids donnent un goût par genre et par artiste. Les genres favoris du profil s'y ajoutent.
3. Chaque morceau restant est noté : 60 % genre, 30 % artiste, 10 % popularité auprès de tous les comptes. Un morceau déjà très écouté recule.
4. Un artiste occupe deux places au maximum.

Ce sont des règles explicites, pas de l'apprentissage automatique. Un nouveau compte reçoit des suggestions grâce à ses genres favoris.

## Sécurité

- Mots de passe hachés avec Argon2id, tentatives de connexion limitées par adresse IP
- Jeton d'accès de 15 minutes. Le jeton de renouvellement sert une seule fois, et sa réutilisation révoque la session
- Jetons conservés dans le Keystore Android ou le trousseau iOS
- La playlist d'un autre compte répond « introuvable »
- La suppression du compte efface profil, likes, écoutes et playlists
- En production (`APP_ENV=production`), l'API refuse de démarrer sans `DB_PASSWORD` et `JWT_SECRET`

## Tests

```bash
flutter test
cd api && ./gradlew test         # vide la base playlist_test, à créer au préalable
flutter test test_e2e --dart-define=API_URL=http://localhost:8080   # avec l'API démarrée
```

Les tests de l'API utilisent un vrai PostgreSQL (`TEST_DB_URL` pour changer d'adresse). GitHub Actions lance tous les tests à chaque pull request, démarre l'image Docker et compile l'APK. Il n'y a pas de déploiement automatique.

## Limites connues

- Catalogue d'exemple de 34 morceaux, aux durées indicatives
- L'inscription ne vérifie pas l'adresse e-mail, et le mot de passe oublié n'est pas géré
- La version iOS n'a pas été compilée
- L'application n'est pas publiée sur les stores
