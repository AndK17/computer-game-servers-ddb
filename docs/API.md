# HTTP API

Префикс `/api/v1`. Полные поля, ограничения и схемы ответов: [openapi.json](openapi.json).
Интерактивная документация после запуска пользователем: `/docs`.
JSON можно обновить без запуска HTTP и пулов БД:

```bash
src/server/.venv/bin/python scripts/export-openapi.py
```

Контекст передаётся заголовками `X-Demo-Role`, `X-Demo-Region-Id`, `X-Demo-Player-Id`.
Регион обязателен только для player/regional_admin; player_id — только для player.
Роли ЦО не передают регион контекста. Контекст не подтверждает личность.

Ответ записи: `data`. Список: `data`, `total`, `page`, `page_size`.
Ошибка: `error.code`, `error.message`, `error.fields`. Bigint матчей, участий и жалоб — строки.
Даты — ISO 8601 с часовым поясом. PATCH различает отсутствие поля и null;
null допустим только для started_at/finished_at. Пустое тело PATCH запрещено.

Коды: 200 чтение/изменение/удаление, 201 создание, 403 права, 404 отсутствие,
405 метод, 409 ограничения/состояние, 422 поля/контекст, 503 подключение к узлу,
500 SQL или непредвиденная ошибка. История не скрывает ошибку функции/схемы;
межузловой обмен возвращает независимый результат каждого региона.

Списки: page ≥ 1, page_size 1–100 (по умолчанию 20), q, sort, order asc/desc.
Допустимые поля sort перечислены ниже; неизвестные фильтры status_id, region_id или ids
для неподходящего списка отклоняются. ids — повторяемый параметр, максимум 100 значений,
для серверов и регионального поиска игроков. Поиск `%`, `_` и `\` буквальный.
В списке матчей q ищет точный ID матча или текст названия/хоста сервера.

| Список | sort | Дополнительные фильтры |
| --- | --- | --- |
| Игроки ЦО | id, nickname, email, created_at | — |
| Игроки для выбора | id, nickname | ids только в региональном lookup |
| Серверы | id, name, host, port, status_id | status_id, ids |
| Исполнители | id, host, port, model_name, model_version, status_id, region_id | status_id; region_id только в ЦО |
| Матчи | id, server_id, status_id, started_at, finished_at | status_id |
| Участия | id, player_id, result_id, kills, deaths, assists, score | вложенный match_id |
| Жалобы | id, created_at, resolved_at, status_id, region_id, reported_player_id | status_id; region_id только в ЦО |
| Баны | player_id (или id), created_at | собственный игрок определяется контекстом |
| История | id, match_id | только пагинация и порядок, без q |

## Маршруты и права

| Метод | Путь | Права и поведение |
| --- | --- | --- |
| GET | `/api/v1/health` | Без контекста. Проверяет HTTP-приложение без подключения к БД. |
| GET | `/api/v1/health/nodes/{node}` | central_admin и analyst: любой узел. regional_admin: только собственный регион. player: запрещено. |
| GET | `/api/v1/regions` | Без выбора режима. Действующие регионы из ЦО. |
| GET | `/api/v1/demo/players` | Без выбора режима. Поиск по нику или точному ID; email не возвращается. |
| POST | `/api/v1/demo/players` | Без выбора режима. Создаёт демонстрационного игрока в ЦО. |
| POST | `/api/v1/demo/context` | Проверяет заголовки контекста и существование региональных данных. Это не аутентификация. |
| GET | `/api/v1/players/me` | Только player. ID владельца определяется контекстом; чтение региональной копии. |
| PATCH | `/api/v1/players/me` | Только player. Изменение собственного оригинала в ЦО; доставка в регион асинхронна. Передаются только изменённые поля; пустой PATCH и неизвестные поля запрещены. null разрешён только для дат матча. |
| GET | `/api/v1/players/me/source` | Только player. Чтение собственного центрального оригинала перед редактированием. |
| GET | `/api/v1/players/me/history` | Только player. Вызов public.player_history на выбранном региональном узле; недоступные регионы возвращаются отдельно. |
| GET | `/api/v1/players` | Только central_admin. Центральные оригиналы игроков. |
| POST | `/api/v1/players` | Только central_admin. Центральные оригиналы игроков. |
| GET | `/api/v1/players/{player_id}` | Только central_admin. Центральные оригиналы игроков. |
| PATCH | `/api/v1/players/{player_id}` | Только central_admin. Центральные оригиналы игроков. Передаются только изменённые поля; пустой PATCH и неизвестные поля запрещены. null разрешён только для дат матча. |
| GET | `/api/v1/regions/{r}/servers` | Чтение: все роли; regional_admin ограничен своим регионом. |
| POST | `/api/v1/regions/{r}/servers` | Запись: только regional_admin своего региона. Одна локальная транзакция. |
| GET | `/api/v1/regions/{r}/servers/{server_id}` | Чтение: все роли; regional_admin ограничен своим регионом. |
| PATCH | `/api/v1/regions/{r}/servers/{server_id}` | Запись: только regional_admin своего региона. Одна локальная транзакция. Передаются только изменённые поля; пустой PATCH и неизвестные поля запрещены. null разрешён только для дат матча. |
| DELETE | `/api/v1/regions/{r}/servers/{server_id}` | Запись: только regional_admin своего региона. Одна локальная транзакция. |
| GET | `/api/v1/workers` | Только central_admin и analyst. Сводная копия ЦО. |
| GET | `/api/v1/workers/{worker_id}` | Только central_admin и analyst. Сводная копия ЦО. |
| GET | `/api/v1/regions/{r}/workers` | Только regional_admin своего региона. Записи источника; отключение через PATCH, удаления нет. |
| POST | `/api/v1/regions/{r}/workers` | Только regional_admin своего региона. Записи источника; отключение через PATCH, удаления нет. |
| GET | `/api/v1/regions/{r}/workers/{worker_id}` | Только regional_admin своего региона. Записи источника; отключение через PATCH, удаления нет. |
| PATCH | `/api/v1/regions/{r}/workers/{worker_id}` | Только regional_admin своего региона. Записи источника; отключение через PATCH, удаления нет. Передаются только изменённые поля; пустой PATCH и неизвестные поля запрещены. null разрешён только для дат матча. |
| GET | `/api/v1/regions/{r}/matches` | Чтение: все роли; regional_admin ограничен своим регионом. |
| POST | `/api/v1/regions/{r}/matches` | Запись: только regional_admin своего региона. Одна локальная транзакция. |
| GET | `/api/v1/regions/{r}/matches/{match_id}` | Чтение: все роли; regional_admin ограничен своим регионом. |
| PATCH | `/api/v1/regions/{r}/matches/{match_id}` | Запись: только regional_admin своего региона. Одна локальная транзакция. Передаются только изменённые поля; пустой PATCH и неизвестные поля запрещены. null разрешён только для дат матча. |
| DELETE | `/api/v1/regions/{r}/matches/{match_id}` | Запись: только regional_admin своего региона. Одна локальная транзакция. |
| GET | `/api/v1/regions/{r}/matches/{match_id}/participants` | Чтение: все роли; regional_admin ограничен своим регионом. |
| POST | `/api/v1/regions/{r}/matches/{match_id}/participants` | Запись: только regional_admin своего региона. Одна локальная транзакция. |
| GET | `/api/v1/regions/{r}/matches/{match_id}/participants/{stat_id}` | Чтение: все роли; regional_admin ограничен своим регионом. |
| PATCH | `/api/v1/regions/{r}/matches/{match_id}/participants/{stat_id}` | Запись: только regional_admin своего региона. Одна локальная транзакция. Передаются только изменённые поля; пустой PATCH и неизвестные поля запрещены. null разрешён только для дат матча. |
| DELETE | `/api/v1/regions/{r}/matches/{match_id}/participants/{stat_id}` | Запись: только regional_admin своего региона. Одна локальная транзакция. |
| GET | `/api/v1/reports` | Только central_admin и analyst. Центральная проекция; отсутствующие региональные поля не добавляются. |
| GET | `/api/v1/reports/{report_id}` | Только central_admin и analyst. Центральная проекция; отсутствующие региональные поля не добавляются. |
| GET | `/api/v1/regions/{r}/reports` | Только player и regional_admin своего региона; игрок видит и изменяет только свои жалобы/читает свой бан. Изменение и удаление жалобы допустимы только в NEW/IN_REVIEW. |
| POST | `/api/v1/regions/{r}/reports` | Только player своего региона. Автор определяется контекстом. Оба игрока должны участвовать в матче; назначение выполняет триггер. |
| GET | `/api/v1/regions/{r}/reports/{report_id}` | Только player и regional_admin своего региона; игрок видит и изменяет только свои жалобы/читает свой бан. Изменение и удаление жалобы допустимы только в NEW/IN_REVIEW. |
| PATCH | `/api/v1/regions/{r}/reports/{report_id}` | Только player и regional_admin своего региона; игрок видит и изменяет только свои жалобы/читает свой бан. Изменение и удаление жалобы допустимы только в NEW/IN_REVIEW. Передаются только изменённые поля; пустой PATCH и неизвестные поля запрещены. null разрешён только для дат матча. |
| DELETE | `/api/v1/regions/{r}/reports/{report_id}` | Только player и regional_admin своего региона; игрок видит и изменяет только свои жалобы/читает свой бан. Изменение и удаление жалобы допустимы только в NEW/IN_REVIEW. |
| POST | `/api/v1/regions/{r}/reports/{report_id}/decision` | Только regional_admin своего региона. Назначение и состояние повторно проверяются под блокировкой. start: NEW→IN_REVIEW; reject/ban: только из IN_REVIEW. |
| GET | `/api/v1/bans` | Только central_admin и analyst. Центральная проекция; отсутствующие региональные поля не добавляются. |
| GET | `/api/v1/regions/{r}/bans` | Только player и regional_admin своего региона; игрок видит и изменяет только свои жалобы/читает свой бан. Изменение и удаление жалобы допустимы только в NEW/IN_REVIEW. |
| POST | `/api/v1/bans/{player_id}/revoke` | Только central_admin. Вызывает public.unban_player. При ошибке удалённые изменения могут быть частично завершены; общий откат не гарантируется. |
| GET | `/api/v1/dictionaries/{name}` | ЦО: central_admin и analyst. Региональный снимок: только regional_admin своего региона. |
| GET | `/api/v1/regions/{r}/dictionaries/{name}` | ЦО: central_admin и analyst. Региональный снимок: только regional_admin своего региона. |
| PATCH | `/api/v1/dictionaries/{name}/{item_id}` | Только central_admin. Центральный оригинал. Добавление доступно только для report_reasons; удаление заменяется active=false. Передаются только изменённые поля; пустой PATCH и неизвестные поля запрещены. null разрешён только для дат матча. |
| POST | `/api/v1/dictionaries/report_reasons` | Только central_admin. Центральный оригинал. Добавление доступно только для report_reasons; удаление заменяется active=false. |
| GET | `/api/v1/regions/{r}/lookups/{name}` | Региональные связанные значения доступны всем ролям с региональным ограничением администратора. Центральный справочник исполнителей: central_admin и analyst. |
| GET | `/api/v1/lookups/worker-statuses` | Региональные связанные значения доступны всем ролям с региональным ограничением администратора. Центральный справочник исполнителей: central_admin и analyst. |
| POST | `/api/v1/regions/{r}/demo/matches` | Только regional_admin своего региона. Завершённый матч и все участия сохраняются атомарно; seed повторяет показатели при том же порядке игроков. |
| POST | `/api/v1/demo/consolidate` | Только central_admin. Для каждого региона отдельная транзакция и результат; ошибка одного не отменяет успех остальных. |
| POST | `/api/v1/demo/dictionaries` | Только central_admin. Для каждого региона отдельная транзакция и результат; ошибка одного не отменяет успех остальных. |
| GET | `/api/v1/analytics` | ЦО: central_admin и analyst. Модерация читается из локального снимка ЦО, число матчей — из `global.matches` по всем регионам. Для числа матчей нужны три доступных региона. |
| GET | `/api/v1/regions/{r}/analytics` | ЦО: central_admin и analyst. Регион: также regional_admin своего региона. Все части отчёта читаются из одного локального снимка. |
