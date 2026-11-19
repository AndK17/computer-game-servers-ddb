-- Проекция без report_id: жалоба-основание может принадлежать другому региону.
CREATE TABLE bans (
    player_id integer PRIMARY KEY REFERENCES players(id),
    created_at timestamptz NOT NULL DEFAULT now(),
    reason text NOT NULL
);
