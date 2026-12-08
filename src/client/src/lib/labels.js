const labels = {
  id: "ID",
  name: "Название",
  host: "Хост",
  port: "Порт",
  status_id: "Состояние",
  model_name: "Модель",
  model_version: "Версия",
  server_id: "Сервер",
  started_at: "Начало",
  finished_at: "Завершение",
  player_id: "Игрок",
  score: "Очки",
  kills: "Убийства",
  created_at: "Создание",
  reported_player_id: "Обвиняемый",
};

export function sortOptions(fields) {
  return fields.map((value) => ({ value, label: labels[value] || value }));
}

export const serverStatus = (id) =>
  ({ 1: "Активен", 2: "Обслуживание", 3: "Отключён" })[id] || String(id);
export const workerStatus = (id) =>
  ({ 1: "Активен", 2: "Отключён" })[id] || String(id);
export const matchStatus = (id) =>
  ({ 1: "Создан", 2: "Идёт", 3: "Завершён", 4: "Прерван" })[id] || String(id);
export const matchResult = (id) =>
  ({ 1: "Победа", 2: "Поражение", 3: "Ничья" })[id] || String(id);
