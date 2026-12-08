export const reportStatuses = [
  { value: 1, label: "Ожидает рассмотрения" },
  { value: 2, label: "Рассматривается" },
  { value: 3, label: "Отклонена" },
  { value: 4, label: "Решение о блокировке" },
  { value: 5, label: "Закрыта автоматически" },
  { value: 6, label: "Решение отменено" },
];
export const statusLabel = (id) =>
  reportStatuses.find((s) => s.value === id)?.label || String(id);
