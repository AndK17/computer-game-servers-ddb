import { request } from "./client";

export function simulateMatch(session, region, values) {
  return request(`/regions/${region}/demo/matches`, {
    session,
    method: "POST",
    body: {
      server_id: values.server_id,
      player_ids: [values.first, values.second],
      seed: values.seed,
    },
  });
}

export function exchange(session, operation, regionIds) {
  return request(`/demo/${operation}`, {
    session,
    method: "POST",
    body: { region_ids: regionIds },
  });
}
