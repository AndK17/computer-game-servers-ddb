-- Применять только на региональных узлах. Индекс UNIQUE остаётся.
DROP INDEX CONCURRENTLY IF EXISTS public.reports_match_reporter_idx;
