-- ID значений фиксируются в sql/seeds/002_dictionaries.sql.
CREATE TABLE server_statuses (
    id smallint PRIMARY KEY,
    name varchar(64) NOT NULL UNIQUE,
    description text NOT NULL,
    created_at timestamptz NOT NULL DEFAULT now(),
    deleted_at timestamptz
);

CREATE TABLE match_statuses (
    id smallint PRIMARY KEY,
    name varchar(64) NOT NULL UNIQUE,
    description text NOT NULL,
    created_at timestamptz NOT NULL DEFAULT now(),
    deleted_at timestamptz
);

CREATE TABLE player_match_results (
    id smallint PRIMARY KEY,
    name varchar(64) NOT NULL UNIQUE,
    description text NOT NULL,
    created_at timestamptz NOT NULL DEFAULT now(),
    deleted_at timestamptz
);

CREATE TABLE report_statuses (
    id smallint PRIMARY KEY,
    name varchar(64) NOT NULL UNIQUE,
    description text NOT NULL,
    created_at timestamptz NOT NULL DEFAULT now(),
    deleted_at timestamptz
);

CREATE TABLE report_reasons (
    id smallint PRIMARY KEY,
    name varchar(64) NOT NULL UNIQUE,
    description text NOT NULL,
    created_at timestamptz NOT NULL DEFAULT now(),
    deleted_at timestamptz
);

CREATE TABLE worker_statuses (
    id smallint PRIMARY KEY,
    name varchar(64) NOT NULL UNIQUE,
    description text NOT NULL,
    created_at timestamptz NOT NULL DEFAULT now(),
    deleted_at timestamptz
);
