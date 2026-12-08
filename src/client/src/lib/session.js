export function sessionKey(session) {
  return [session.role, session.region_id ?? "", session.player_id ?? ""].join(
    ":",
  );
}

export function isSession(value) {
  if (!value || typeof value !== "object") return false;
  if (["central_admin", "analyst"].includes(value.role)) {
    return value.region_id == null && value.player_id == null;
  }
  if (
    !["player", "regional_admin"].includes(value.role) ||
    ![1, 2, 3].includes(value.region_id)
  )
    return false;
  return value.role === "player"
    ? Number.isInteger(value.player_id) && value.player_id > 0
    : value.player_id == null;
}

export function rememberSession(recent, session) {
  return [
    session,
    ...recent.filter((item) => sessionKey(item) !== sessionKey(session)),
  ].slice(0, 10);
}

export function destinationForSession(pathname, session) {
  const section = pathname.split("/")[1];
  if (["profile", "history"].includes(section) && session.role !== "player")
    return "/";
  if (section === "players" && session.role !== "central_admin") return "/";
  if (
    ["workers", "catalog", "analytics"].includes(section) &&
    session.role === "player"
  )
    return "/";
  if (
    section === "demo" &&
    !["central_admin", "regional_admin"].includes(session.role)
  )
    return "/";
  // Report ownership and available projections can change with the selected mode.
  if (section === "reports") return "/reports";
  const match = pathname.match(/^\/matches\/(\d+)\//);
  if (
    match &&
    session.role === "regional_admin" &&
    Number(match[1]) !== session.region_id
  )
    return "/matches";
  return pathname;
}
