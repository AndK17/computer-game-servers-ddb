-- Одинаковые начальные значения на всех узлах; дальнейший обмен ещё не настроен.
-- ID REPORT_STATUSES используются в CHECK таблицы REPORTS: не перенумеровывать.
INSERT INTO server_statuses (id, name, description) VALUES
    (1, 'ACTIVE', 'Сервер активен'),
    (2, 'MAINTENANCE', 'Техническое обслуживание'),
    (3, 'DISABLED', 'Сервер отключён');

INSERT INTO match_statuses (id, name, description) VALUES
    (1, 'CREATED', 'Матч создан'),
    (2, 'IN_PROGRESS', 'Матч идёт'),
    (3, 'FINISHED', 'Матч завершён'),
    (4, 'ABORTED', 'Матч прерван');

INSERT INTO player_match_results (id, name, description) VALUES
    (1, 'WIN', 'Победа'),
    (2, 'LOSE', 'Поражение'),
    (3, 'DRAW', 'Ничья');

INSERT INTO report_statuses (id, name, description) VALUES
    (1, 'NEW', 'Ожидает рассмотрения'),
    (2, 'IN_REVIEW', 'Рассматривается'),
    (3, 'REJECTED', 'Отклонена'),
    (4, 'BANNED', 'Решение о блокировке'),
    (5, 'AUTO_CLOSED', 'Закрыта автоматически'),
    (6, 'UNBANNED', 'Решение отменено');

INSERT INTO report_reasons (id, name, description) VALUES
    (1, 'CHEATING', 'Использование читов'),
    (2, 'MATCH_FIXING', 'Договорной матч'),
    (3, 'BUG_ABUSE', 'Использование ошибок игры');

INSERT INTO worker_statuses (id, name, description) VALUES
    (1, 'ACTIVE', 'Модератор активен'),
    (2, 'DISABLED', 'Модератор отключён');
