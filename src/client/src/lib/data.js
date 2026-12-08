import { useQuery } from "@tanstack/react-query";
import { request } from "../api/client";
import { useSession } from "../context/DemoSessionContext";

export function useData(path, params, enabled = true) {
  const { session } = useSession();
  return useQuery({
    queryKey: ["api", session, path, params || {}],
    queryFn: ({ signal }) => request(path, { session, params, signal }),
    enabled: Boolean(path) && enabled,
  });
}

export function changedFields(values, original) {
  return Object.fromEntries(
    Object.entries(values).filter(
      ([key, value]) => value !== undefined && value !== original?.[key],
    ),
  );
}

export function formatDate(value) {
  return value ? new Date(value).toLocaleString("ru-RU") : "—";
}

export function localDate(value) {
  if (!value) return "";
  const date = new Date(value);
  return new Date(date.getTime() - date.getTimezoneOffset() * 60000)
    .toISOString()
    .slice(0, 19);
}
