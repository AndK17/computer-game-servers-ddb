CREATE TABLE bans (
    player_id integer PRIMARY KEY REFERENCES players(id),
    report_id bigint NOT NULL UNIQUE REFERENCES reports(id),
    created_at timestamptz NOT NULL DEFAULT now(),
    reason text NOT NULL
);
