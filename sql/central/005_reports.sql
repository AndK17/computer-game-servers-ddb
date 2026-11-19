-- Проекция без match_id: MATCHES в ЦО не хранится.
CREATE TABLE reports (
    id bigint PRIMARY KEY,
    region_id smallint NOT NULL REFERENCES regions(id),
    reporter_id integer NOT NULL REFERENCES players(id),
    reported_player_id integer NOT NULL REFERENCES players(id),
    status_id smallint NOT NULL DEFAULT 1 REFERENCES report_statuses(id),
    worker_id integer,
    reason_id smallint NOT NULL REFERENCES report_reasons(id),
    created_at timestamptz NOT NULL DEFAULT now(),
    resolved_at timestamptz,
    comment text NOT NULL,
    FOREIGN KEY (worker_id, region_id) REFERENCES workers(id, region_id),
    CHECK (reporter_id <> reported_player_id),
    CHECK (resolved_at >= created_at),
    -- 1=NEW, 2=IN_REVIEW, 3=REJECTED, 4=BANNED, 5=AUTO_CLOSED, 6=UNBANNED.
    CHECK ((resolved_at IS NOT NULL) = (status_id IN (3, 4, 5, 6)))
);
