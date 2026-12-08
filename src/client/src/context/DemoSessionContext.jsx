import { createContext, useContext, useState } from "react";
import { useQueryClient } from "@tanstack/react-query";

import { isSession, rememberSession } from "../lib/session";

const Context = createContext(null);
function restore() {
  try {
    const value = JSON.parse(sessionStorage.getItem("demo-session"));
    return isSession(value) ? value : null;
  } catch {
    return null;
  }
}

export function DemoSessionProvider({ children }) {
  const [session, setSession] = useState(restore);
  const queryClient = useQueryClient();
  const [recentSessions, setRecentSessions] = useState(() => {
    let recent = [];
    try {
      const stored = JSON.parse(sessionStorage.getItem("demo-recent-sessions"));
      if (Array.isArray(stored)) recent = stored.filter(isSession).slice(0, 10);
    } catch {
      /* History remains available in memory when storage is disabled. */
    }
    return session ? rememberSession(recent, session) : recent;
  });
  async function changeSession(value) {
    await queryClient.cancelQueries();
    queryClient.clear();
    setSession(value);
    const recent = value
      ? rememberSession(recentSessions, value)
      : recentSessions;
    setRecentSessions(recent);
    try {
      if (value) sessionStorage.setItem("demo-session", JSON.stringify(value));
      else sessionStorage.removeItem("demo-session");
      sessionStorage.setItem("demo-recent-sessions", JSON.stringify(recent));
    } catch {
      /* The current tab can keep the session in memory. */
    }
  }
  return (
    <Context.Provider value={{ session, recentSessions, changeSession }}>
      {children}
    </Context.Provider>
  );
}

export function useSession() {
  return useContext(Context);
}
export const roles = {
  player: "Игрок",
  regional_admin: "Администратор региона",
  central_admin: "Администратор ЦО",
  analyst: "Аналитик",
};
export const regions = [
  { value: 1, label: "Европа · EU" },
  { value: 2, label: "Азия · AS" },
  { value: 3, label: "Америка · US" },
];
