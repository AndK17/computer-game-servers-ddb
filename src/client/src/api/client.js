export class ApiError extends Error {
  constructor(status, error) {
    super(error?.message || `Ошибка HTTP ${status}`);
    this.status = status;
    this.code = error?.code;
    this.fields = error?.fields || {};
  }
}

export function contextHeaders(session) {
  if (!session) return {};
  return {
    "X-Demo-Role": session.role,
    ...(session.region_id != null
      ? { "X-Demo-Region-Id": String(session.region_id) }
      : {}),
    ...(session.player_id != null
      ? { "X-Demo-Player-Id": String(session.player_id) }
      : {}),
  };
}

export async function request(
  path,
  { session, method = "GET", body, params, signal } = {},
) {
  const query = new URLSearchParams();
  Object.entries(params || {}).forEach(([key, value]) => {
    if (value !== undefined && value !== null && value !== "") {
      (Array.isArray(value) ? value : [value]).forEach((item) =>
        query.append(key, String(item)),
      );
    }
  });
  let response;
  try {
    response = await fetch(`/api/v1${path}${query.size ? `?${query}` : ""}`, {
      method,
      signal,
      headers: {
        ...contextHeaders(session),
        ...(body !== undefined ? { "Content-Type": "application/json" } : {}),
      },
      ...(body !== undefined ? { body: JSON.stringify(body) } : {}),
    });
  } catch (error) {
    if (error.name === "AbortError") throw error;
    throw new ApiError(0, {
      message:
        "Не удалось связаться с API. Проверьте подключение и повторите запрос",
    });
  }
  const result = await response.json().catch(() => null);
  if (!response.ok) throw new ApiError(response.status, result?.error);
  if (result === null)
    throw new ApiError(500, { message: "API вернул некорректный ответ" });
  return result;
}
