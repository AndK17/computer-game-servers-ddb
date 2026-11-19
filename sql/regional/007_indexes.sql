-- Поиск по (match_id, reporter_id) покрывает индекс UNIQUE из 005_reports.sql.
CREATE INDEX reports_match_reported_player_idx ON reports (match_id, reported_player_id);
CREATE INDEX reports_reported_player_status_idx ON reports (reported_player_id, status_id);
CREATE INDEX reports_worker_status_idx ON reports (worker_id, status_id);
CREATE INDEX player_match_stats_player_idx ON player_match_stats (player_id);
CREATE INDEX servers_status_id_idx ON servers (status_id);
