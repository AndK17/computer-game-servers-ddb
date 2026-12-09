#!/usr/bin/env python3
"""Emit PostgreSQL statements for one node of the synthetic season."""

import argparse
import math
import random
from collections import Counter
from datetime import datetime, timedelta, timezone

REGIONS = {
    "eu": (1, 1, ("Frankfurt", "Warsaw", "Stockholm"), (
        "Frost Echo Kestrel Vanta Sable Lumen Arden Nova Mira Flint Rune Alder",
        "Harbor Fjord Vale Circuit Wolf Drift Lynx Crest Lane",
    )),
    "as": (2, 9, ("Tokyo", "Seoul", "Singapore"), (
        "Kumo Nami Sora Tori Hoshi Yoru Mikan Aki Riku Mei Yuki Kiri",
        "Bloom Cedar Crane Tide Sky Grid Dusk Ray Leaf",
    )),
    "us": (3, -5, ("Virginia", "Ohio", "Oregon"), (
        "Copper Mesa Juno Rook Ash Clay Pike Wren Sage Sol Riff Sienna",
        "Trail Ridge Rush Scout Burn Spark Finch Peak Yard",
    )),
}
PLAYER_COUNT = 120
LOBBY_SIZE = 60
MATCH_COUNT = 100
PLAYER_OFFSET = 9_000_000
BIG_OFFSET = 900_000_000_000_000


def players(region, anchor, rng):
    region_id, _, _, words = REGIONS[region]
    roots, tails = (part.split() for part in words)
    names = [f"{root}{tail}" for root in roots for tail in tails]
    names.extend(f"{root}fps" for root in roots)
    rng.shuffle(names)
    for position, name in enumerate(names, 1):
        age = timedelta(days=rng.randint(10, 720), minutes=rng.randrange(1440))
        # The seeder reconstructs the original anchor from this registration.
        joined = anchor - (timedelta(days=730) if region == "eu" and position == 1 else age)
        yield (region_id * 10_000_000 + PLAYER_OFFSET + position, name,
               f"{name.lower()}@{region}.arena.example", joined)


def sql_value(value):
    if isinstance(value, datetime):
        return f"TIMESTAMPTZ '{value.isoformat()}'"
    if isinstance(value, str):
        return "'" + value.replace("'", "''") + "'"
    return str(value)


def fixture(table, columns, rows, apply=True):
    """Stage rows and fail on an unrelated primary key rather than overwriting it."""
    fields = ", ".join(columns.split())
    expected = f"demo_{table}"
    print(f"CREATE TEMP TABLE {expected} ON COMMIT DROP AS "
          f"SELECT {fields} FROM public.{table} WITH NO DATA;")
    print(f"INSERT INTO {expected} VALUES")
    print(",\n".join("    (" + ", ".join(map(sql_value, row)) + ")" for row in rows) + ";")
    if apply:
        insert_fixture(table, fields)


def insert_fixture(table, fields):
    print(f"INSERT INTO public.{table} ({fields}) SELECT {fields} FROM demo_{table} "
          "ORDER BY id ON CONFLICT (id) DO NOTHING;")
    check_fixture(table, fields)


def check_fixture(table, fields, present_only=False):
    expected = f"demo_{table}"
    present = f"WHERE id IN (SELECT id FROM public.{table})" if present_only else ""
    print(f"""DO $$
BEGIN
    IF EXISTS (
        SELECT {fields} FROM {expected} {present}
        EXCEPT
        SELECT {fields} FROM public.{table} WHERE id IN (SELECT id FROM {expected})
    ) THEN
        RAISE EXCEPTION 'Conflicting demo fixture in {table}';
    END IF;
END
$$;""")


def battle(roster, skill, rng, assist_rng):
    """Resolve each elimination while its killer, victim and helpers are still alive."""
    kills = Counter()
    assists = Counter()
    alive = list(roster)
    places = {}
    while len(alive) > 1:
        left, right = rng.sample(alive, 2)
        if rng.random() < skill[left] / (skill[left] + skill[right]):
            killer, victim = left, right
        else:
            killer, victim = right, left
        # A third player sometimes wounds the victim before the finishing shot.
        if len(alive) > 2 and assist_rng.random() < 0.30:
            helper = assist_rng.choice([p for p in alive if p != killer and p != victim])
            assists[helper] += 1
        kills[killer] += 1
        places[victim] = len(alive)
        alive.remove(victim)
    places[alive[0]] = 1

    results = {}
    for player in roster:
        place = places[player]
        score = (len(roster) - place) * 12 + kills[player] * 100
        results[player] = (1 if place == 1 else 2, kills[player], int(place != 1), assists[player], score)
    return results


def matches(region, player_ids, anchor, rng):
    region_id, offset, _cities, _words = REGIONS[region]
    small = region_id * 10_000_000 + PLAYER_OFFSET
    big = region_id * 10**15 + BIG_OFFSET
    local = timezone(timedelta(hours=offset))
    first = datetime.combine(anchor.date(), datetime.min.time(), local) + timedelta(hours=19)
    skill = {player: math.exp(rng.gauss(0, 0.65)) for player in player_ids}
    match_rows, stat_rows, rosters_by_match = [], [], []
    rng.shuffle(player_ids)
    regulars = player_ids[:40]
    occasional = player_ids[40:]
    for session in range(MATCH_COUNT // 2):
        if session == 6:
            # Keep the original twelve matches and the RNG used by reports intact.
            rng = random.Random(7200 + region_id)
        if session < 2:
            rng.shuffle(player_ids)
            rosters = [player_ids[:LOBBY_SIZE], player_ids[LOBBY_SIZE:]]
        else:
            rosters = [rng.sample(regulars, rng.randint(26, 34)) for _ in range(2)]
            for roster in rosters:
                roster.extend(rng.sample(occasional, LOBBY_SIZE - len(roster)))
                rng.shuffle(roster)
        for lobby in range(2):
            index = session * 2 + lobby
            start = first + timedelta(days=session, minutes=rng.randrange(8))
            if session >= 6:
                # Extra pairs occupy 00:00..15:59 over the same six days;
                # the original evening matches still start at 19:00.
                day, slot = divmod(session - 6, 8)
                start = first + timedelta(days=day, hours=slot * 2 - 19,
                                          minutes=start.minute)
            if session >= 2 and lobby == 1:
                start += timedelta(minutes=rng.randint(33, 75))
            end = start + timedelta(minutes=rng.randint(17, 25), seconds=rng.randrange(60))
            match_id = big + index + 1
            server_id = small + (session + lobby) % 3 + 1
            match_rows.append((match_id, 3, server_id, region_id, start, end))
            roster = rosters[lobby]
            # Keep the existing solo results reproducible when simulating assists.
            results = battle(roster, skill, rng, random.Random(match_id))
            rosters_by_match.append(roster)
            stat_rows.extend((big + len(stat_rows) + 1, match_id, player, region_id,
                              *results[player]) for player in roster)
    return match_rows, stat_rows, rosters_by_match


REPORT_SCENARIOS = (
    (1, 1, "The spectator replay showed quick aim snaps between the ridge and the roof."),
    (2, 3, "From below the ramp I could see their shots passing through a closed door."),
    (3, 1, "The replay shows them tracking a player behind the truck. Check whether a scan revealed the player."),
    (1, 2, "Two solo players shared a building across two ring closures and took turns watching the door."),
    (3, 2, "They dropped a shield for another player near the ridge and walked away without fighting."),
    (2, 1, "I marked the clip where they swapped targets during the final fight."),
    (3, 3, "Their character clipped into the supply bin during a fight beside it."),
    (1, 3, "They kept getting into the space under the stairs from the same corner."),
    (4, 1, "In the last ring they tracked a player through the ridge and snapped to another target behind the roof."),
    (5, 1, "Another angle from the final ring shows the same abrupt target switches."),
)


REGIONAL_COMMENTS = {
    "as": (
        "The replay shows them tracking a player from the bridge to cover without line of sight.",
        "The cable car doors were closed, but their bullets still came through.",
        "They found a player behind the crates. Check whether the player had made noise climbing over them.",
        "Two solo players held opposite ends of the bridge and signaled before moving through the same gate.",
        "They traded ammo with another player at the waterfall and both ignored each other while shooting at a third.",
        "I saved the clip where they eliminated a player on the road and flicked to the tower.",
        "They disappeared into the rocks by the uphill zipline during the fight.",
        "They reached the outside of the tram roof by repeatedly climbing the same rail.",
        "The replay shows them tracking two opponents through different walls in the tunnel.",
        "The stairwell camera shows the same player turn and hit an opponent through smoke.",
    ),
    "us": (
        "Watch the replay from the water tower. They kept hitting headshots through the smoke.",
        "They fired from inside the cargo pod while the lid was still shut.",
        "They pre-aimed the corner of the trailer. The replay audio may pick up the opponent's footsteps.",
        "Two solo players waited by the gas station and split the loot from an ambush.",
        "They let a player on the roof heal, then both advanced on the same opponent.",
        "I clipped the fight at the checkpoint where their aim jumps from window to window.",
        "They stood under the catwalk where the other player's shots could not reach them.",
        "They repeatedly slipped beneath the loading dock through the same opening.",
        "The replay shows them tracking a player through the concrete corner and hitting every shot as the player stepped out.",
        "The view from the overpass shows the same player firing before their opponent cleared the wall.",
    ),
}


def reports(region, match_rows, stat_rows, rosters_by_match, rng):
    rows, decisions = [], {2: [], 3: [], 4: []}
    used = set()
    for index, (status, reason, comment) in enumerate(REPORT_SCENARIOS):
        if region in REGIONAL_COMMENTS:
            comment = REGIONAL_COMMENTS[region][index]
        match_index = index if index < 8 else 11
        match_id, _, _, region_id, _, end = match_rows[match_index]
        roster = rosters_by_match[match_index]
        if index != 9:
            candidates = [s for s in stat_rows if s[1] == match_id and s[2] not in used]
            target = max(candidates, key=lambda s: s[5])[2] if reason == 1 else rng.choice(candidates)[2]
            used.add(target)
            witnesses = [player for player in roster if player != target]
            rng.shuffle(witnesses)
        report_id = match_rows[0][0] + index
        rows.append((report_id, match_id, region_id, witnesses.pop(), target, reason,
                     end + timedelta(minutes=index + 1), comment))
        if status in decisions:
            decisions[status].append(report_id)
    return rows, decisions


def regional_sql(region, player_rows, anchor, rng):
    region_id, _, cities, _ = REGIONS[region]
    first = region_id * 10_000_000 + PLAYER_OFFSET
    servers = [(first + i, region_id, 1, f"{city} Arena {i:02d}",
                f"br-{i:02d}.{region}.arena.example", 37015) for i, city in enumerate(cities, 1)]
    workers = [(first + i, region_id, 2 if i == 3 else 1,
                f"mod-{i:02d}.{region}.arena.example", 8443, model, version)
               for i, (model, version) in enumerate(
                   (("Replay Review", "2.4.1"), ("Replay Review", "2.4.1"),
                    ("Replay Review", "2.3.8")), 1)]
    match_rows, stat_rows, rosters = matches(region, [row[0] for row in player_rows], anchor, rng)
    report_rows, decisions = reports(region, match_rows, stat_rows, rosters, rng)
    fixture("servers", "id region_id status_id name host port", servers)
    worker_fields = "id region_id status_id host port model_name model_version"
    fixture("workers", worker_fields, workers, apply=False)
    print("""DO $$
BEGIN
    IF EXISTS (
        SELECT FROM public.reports WHERE status_id IN (1, 2) AND worker_id IS NULL
    ) AND EXISTS (
        SELECT FROM demo_workers d WHERE d.status_id = 1
        AND NOT EXISTS (SELECT FROM public.workers w WHERE w.id = d.id)
    ) THEN
        RAISE EXCEPTION 'Loading demo workers would reassign existing reports';
    END IF;
END
$$;""")
    insert_fixture("workers", ", ".join(worker_fields.split()))
    fixture("matches", "id status_id server_id region_id started_at finished_at", match_rows)
    stats_fields = "id match_id player_id region_id result_id kills deaths assists score"
    fixture("player_match_stats", stats_fields, stat_rows, apply=False)
    # Upgrade prior solo fixtures. The subsequent equality check rolls back the
    # transaction if any other statistic or participant differs.
    print("""UPDATE public.player_match_stats s SET assists = d.assists
FROM demo_player_match_stats d
WHERE s.id = d.id AND s.assists = 0 AND d.assists > 0;""")
    insert_fixture("player_match_stats", ", ".join(stats_fields.split()))
    report_fields = "id match_id region_id reporter_id reported_player_id reason_id created_at comment"
    fixture("reports", report_fields, report_rows, apply=False)
    fields = ", ".join(report_fields.split())
    check_fixture("reports", fields, present_only=True)
    # Transition only newly inserted reports. Repeated runs preserve prior decisions.
    print(f"""CREATE TEMP TABLE demo_new_reports ON COMMIT DROP AS
WITH inserted AS (
    INSERT INTO public.reports ({fields})
    SELECT {fields} FROM demo_reports d
    WHERE NOT EXISTS (SELECT FROM public.reports r WHERE r.id = d.id)
    ORDER BY created_at, id
    RETURNING id
)
SELECT id FROM inserted;""")
    review = decisions[2] + decisions[3] + decisions[4]
    for status, ids in ((2, review), (3, decisions[3]), (4, decisions[4])):
        formatted = ", ".join(map(str, ids))
        print(f"UPDATE public.reports SET status_id = {status} "
              f"WHERE id IN ({formatted}) AND id IN (SELECT id FROM demo_new_reports);")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("node", choices=("central", *REGIONS))
    parser.add_argument("--anchor", type=datetime.fromisoformat,
                        default="2026-04-10T00:00:00+00:00",
                        help="session week anchor as an ISO 8601 timestamp")
    args = parser.parse_args()
    node, anchor = args.node, args.anchor
    if anchor.utcoffset() is None:
        parser.error("--anchor requires an explicit UTC offset")
    anchor = anchor.astimezone(timezone.utc)
    seeded = {region: random.Random(7100 + values[0]) for region, values in REGIONS.items()}
    player_rows = {region: list(players(region, anchor, rng)) for region, rng in seeded.items()}
    assert all(len(rows) == PLAYER_COUNT for rows in player_rows.values())
    print("\\set ON_ERROR_STOP on")
    print("BEGIN;")
    print("SELECT pg_advisory_xact_lock(7244, 0);")
    if node == "central":
        fixture("players", "id nickname email created_at",
                [row for rows in player_rows.values() for row in rows])
    else:
        # Match the order of the application's moderation writes.
        print("SELECT pg_advisory_xact_lock(7240, 0);")
        regional_sql(node, player_rows[node], anchor, seeded[node])
    print("COMMIT;")


if __name__ == "__main__":
    main()
