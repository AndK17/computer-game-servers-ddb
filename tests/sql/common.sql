-- Все тестовые строки откатываются; существующие данные не очищаются.
BEGIN;
CREATE FUNCTION pg_temp.expect_constraint_error(command text, expected_state text)
RETURNS void LANGUAGE plpgsql AS $$
BEGIN
    BEGIN
        EXECUTE command;
    EXCEPTION WHEN OTHERS THEN
        IF SQLSTATE = expected_state THEN
            RETURN;
        END IF;
        RAISE;
    END;
    RAISE EXCEPTION 'Команда не вызвала ожидаемую ошибку %: %', expected_state, command;
END;
$$;

INSERT INTO players (id, nickname, email) VALUES
    (-1001, '__schema_test_a', '__schema_test_a@example.invalid'),
    (-1002, '__schema_test_b', '__schema_test_b@example.invalid'),
    (-1003, '__schema_test_c', '__schema_test_c@example.invalid'),
    (-1004, '__schema_test_d', '__schema_test_d@example.invalid');

SELECT pg_temp.expect_constraint_error(
    $$INSERT INTO players (id, nickname, email)
      VALUES (-1005, '__schema_test_a', '__schema_test_e@example.invalid')$$,
    '23505');

DO $$
BEGIN
    IF (SELECT count(*) FROM report_statuses) <> 6
       OR (SELECT name FROM report_statuses WHERE id = 4) <> 'BANNED'
       OR (SELECT count(*) FROM regions) <> 3 THEN
        RAISE EXCEPTION 'Справочники не соответствуют ожидаемым значениям';
    END IF;
END;
$$;
