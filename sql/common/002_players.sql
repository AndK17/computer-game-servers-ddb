CREATE TABLE players (
    id integer PRIMARY KEY,
    nickname varchar(32) NOT NULL UNIQUE,
    email varchar(256) NOT NULL UNIQUE,
    created_at timestamptz NOT NULL DEFAULT now(),
    deleted_at timestamptz
);
-- Счётчик ID добавляется только в ЦО. В регионы ID должны приходить из ЦО.
