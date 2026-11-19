-- Консолидированная копия, ID сохраняются из регионов.
CREATE TABLE workers (
    id integer PRIMARY KEY,
    region_id smallint NOT NULL REFERENCES regions(id),
    status_id smallint NOT NULL REFERENCES worker_statuses(id),
    host varchar(256) NOT NULL,
    port integer NOT NULL CHECK (port BETWEEN 1 AND 65535),
    model_name varchar(128) NOT NULL,
    model_version varchar(32) NOT NULL,
    UNIQUE (id, region_id),
    UNIQUE (host, port)
);
