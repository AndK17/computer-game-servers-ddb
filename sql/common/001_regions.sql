-- Общая таблица: основная копия в ЦО, будущие реплики в регионах.
CREATE TABLE regions (
    id smallint PRIMARY KEY,
    code char(2) NOT NULL UNIQUE,
    name varchar(64) NOT NULL UNIQUE,
    created_at timestamptz NOT NULL DEFAULT now(),
    deleted_at timestamptz
);
