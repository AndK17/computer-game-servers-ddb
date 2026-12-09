# SELECT-запросы для лабораторных работ

Девять запросов распределены между тремя участниками: № 1–3 — первому,
№ 4–6 — второму, № 7–9 — третьему.

Запросы рассчитаны на схему проекта с настроенными межузловыми подключениями.
ID игроков в примерах можно заменить на нужные. Роли указаны по назначению
запроса; при выполнении в DataGrip действуют права пользователя PostgreSQL.
Все запросы только читают данные.

## 1. История матчей игрока во всех регионах

**Кто выполняет:** игрок  
**Узел:** EU

```sql
SELECT region_id, match_id, result_id, kills, deaths, score
FROM global.player_match_stats
WHERE player_id = 19000001
ORDER BY match_id;
```

**Описание:** показывает результаты игрока в матчах всех регионов. Представление
`global.player_match_stats` самостоятельно объединяет региональные данные.

## 2. Общий рейтинг игроков

**Кто выполняет:** аналитик  
**Узел:** ЦО

```sql
SELECT player_id, SUM(score) AS total_score
FROM global.player_match_stats
GROUP BY player_id
ORDER BY total_score DESC, player_id
LIMIT 20;
```

**Описание:** выводит двадцать игроков с наибольшей суммой очков по всей системе.
Очки одного игрока суммируются независимо от региона.

## 3. Сравнение игровой активности регионов

**Кто выполняет:** аналитик  
**Узел:** ЦО

```sql
SELECT
    region_id,
    COUNT(DISTINCT match_id) AS matches_with_players,
    COUNT(DISTINCT player_id) AS players,
    COUNT(*) AS participations,
    ROUND(AVG(score), 2) AS average_score
FROM global.player_match_stats
GROUP BY region_id
ORDER BY region_id;
```

**Описание:** сравнивает регионы по числу матчей с записанными участиями,
уникальных игроков, участий и средним очкам за участие. Матчи без записей
статистики в этот отчёт не входят.

## 4. Центральный отчёт по решениям модераторов

**Кто выполняет:** администратор ЦО  
**Узел:** ЦО

```sql
SELECT
    region_id,
    worker_id,
    COUNT(*) FILTER (WHERE status_id = 3) AS rejected,
    COUNT(*) FILTER (WHERE status_id = 4) AS ban_decisions,
    COUNT(*) FILTER (WHERE status_id = 6) AS revoked_decisions
FROM public.reports
WHERE status_id IN (3, 4, 6)
GROUP BY region_id, worker_id
ORDER BY region_id, worker_id;
```

**Описание:** показывает число отклонённых жалоб, решений о блокировке
и отменённых решений по каждому исполнителю. Использует центральные копии
жалоб, полученные консолидацией.

## 5. Нагрузка исполнителей модерации

**Кто выполняет:** администратор ЦО  
**Узел:** ЦО

```sql
SELECT
    w.region_id,
    w.id AS worker_id,
    w.model_name,
    COUNT(r.id) AS open_reports
FROM public.workers w
LEFT JOIN public.reports r
    ON r.worker_id = w.id
   AND r.status_id IN (1, 2)
GROUP BY w.region_id, w.id, w.model_name
ORDER BY open_reports DESC, w.id;
```

**Описание:** показывает количество открытых жалоб у исполнителей всех регионов
по данным ЦО. `LEFT JOIN` позволяет включить исполнителей, у которых нет
открытых жалоб.

## 6. Жалобы на выбранного игрока во всех регионах

**Кто выполняет:** администратор ЦО  
**Узел:** ЦО

```sql
SELECT
    r.id AS report_id,
    r.region_id,
    rr.name AS reason,
    r.status_id,
    r.worker_id,
    r.created_at
FROM public.reports r
JOIN public.report_reasons rr ON rr.id = r.reason_id
WHERE r.reported_player_id = 19000001
ORDER BY r.created_at DESC, r.id;
```

**Описание:** показывает жалобы на выбранного игрока из всех регионов: причину,
статус, исполнителя и дату создания. Использует центральные копии жалоб,
полученные при консолидации.

## 7. Заблокированные игроки, участвовавшие в матчах региона

**Кто выполняет:** региональный администратор EU  
**Узел:** EU

```sql
SELECT
    p.id AS player_id,
    p.nickname,
    b.reason AS ban_reason,
    COUNT(*) AS matches_played
FROM public.player_match_stats s
JOIN public.players p ON p.id = s.player_id
JOIN public.bans b ON b.player_id = p.id
GROUP BY p.id, p.nickname, b.reason
ORDER BY matches_played DESC, p.id;
```

**Описание:** показывает игроков с действующей в региональной копии блокировкой
и количество их участий в матчах EU. Соединяет локальную игровую статистику
с учётными записями и блокировками, доставленными из ЦО репликацией.
Участия учитываются за всё время, не только после блокировки.

## 8. Действующие блокировки с основаниями

**Кто выполняет:** администратор ЦО  
**Узел:** ЦО

```sql
SELECT
    b.player_id,
    b.created_at AS banned_at,
    b.reason,
    r.id AS report_id,
    r.region_id,
    r.worker_id
FROM public.bans b
JOIN public.reports r ON r.id = b.report_id
ORDER BY b.created_at DESC, b.player_id;
```

**Описание:** показывает действующие блокировки и сведения о жалобах,
послуживших основанием: регион и исполнителя решения. Связывает результат
региональной модерации с созданным в центре баном.

## 9. Распределение жалоб по причинам и регионам

**Кто выполняет:** аналитик  
**Узел:** ЦО

```sql
SELECT
    r.region_id,
    rr.name AS reason,
    COUNT(*) AS reports_count
FROM public.reports r
JOIN public.report_reasons rr ON rr.id = r.reason_id
GROUP BY r.region_id, rr.id, rr.name
ORDER BY r.region_id, reports_count DESC, rr.id;
```

**Описание:** показывает количество жалоб по каждой представленной причине
в каждом регионе. Использует консолидированные данные ЦО и учитывает жалобы
независимо от их статуса.

## Обозначения

- Регионы: 1 — EU, 2 — AS, 3 — US
- Результаты матчей: 1 — победа, 2 — поражение, 3 — ничья
- Статусы жалоб: 1 — ожидает рассмотрения, 2 — рассматривается,
  3 — отклонена, 4 — решение о блокировке, 5 — закрыта автоматически,
  6 — решение отменено

SQL сверён со структурой проекта, но на запущенной БД не проверялся.
