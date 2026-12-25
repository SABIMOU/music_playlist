CREATE TABLE users (
    id            uuid PRIMARY KEY,
    email         text        NOT NULL,
    password_hash text        NOT NULL,
    display_name  text        NOT NULL,
    created_at    timestamptz NOT NULL DEFAULT now()
);
-- Deux adresses qui ne diffèrent que par la casse désignent le même compte.
CREATE UNIQUE INDEX users_email_unique ON users (lower(email));

CREATE TABLE refresh_tokens (
    id         uuid PRIMARY KEY,
    user_id    uuid        NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    family_id  uuid        NOT NULL,
    token_hash text        NOT NULL UNIQUE,
    expires_at timestamptz NOT NULL,
    used_at    timestamptz,
    revoked_at timestamptz
);
CREATE INDEX refresh_tokens_family ON refresh_tokens (family_id);
CREATE INDEX refresh_tokens_user ON refresh_tokens (user_id);

CREATE TABLE songs (
    id               integer PRIMARY KEY,
    title            text    NOT NULL,
    artist           text    NOT NULL,
    album            text    NOT NULL,
    genre            text    NOT NULL,
    duration_seconds integer NOT NULL CHECK (duration_seconds > 0)
);

CREATE TABLE favorite_genres (
    user_id uuid NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    genre   text NOT NULL,
    PRIMARY KEY (user_id, genre)
);

CREATE TABLE likes (
    user_id uuid    NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    song_id integer NOT NULL REFERENCES songs (id) ON DELETE CASCADE,
    PRIMARY KEY (user_id, song_id)
);
CREATE INDEX likes_song ON likes (song_id);

CREATE TABLE plays (
    id        bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    user_id   uuid        NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    song_id   integer     NOT NULL REFERENCES songs (id) ON DELETE CASCADE,
    played_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX plays_user_song ON plays (user_id, song_id, played_at);

CREATE TABLE playlists (
    id         uuid PRIMARY KEY,
    user_id    uuid        NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    name       text        NOT NULL,
    created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX playlists_user ON playlists (user_id, created_at DESC);

CREATE TABLE playlist_songs (
    playlist_id uuid    NOT NULL REFERENCES playlists (id) ON DELETE CASCADE,
    song_id     integer NOT NULL REFERENCES songs (id) ON DELETE CASCADE,
    position    integer NOT NULL,
    PRIMARY KEY (playlist_id, song_id)
);
