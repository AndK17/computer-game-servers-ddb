from random import Random


def generate_stats(player_ids: list[int], seed: int) -> list[dict[str, int]]:
    rng = Random(seed)
    return [
        {
            "player_id": player_id,
            "result_id": 1 if index == 0 else 2,
            "kills": rng.randint(0, 30),
            "deaths": rng.randint(0, 20),
            "assists": rng.randint(0, 25),
            "score": rng.randint(100, 10000),
        }
        for index, player_id in enumerate(player_ids)
    ]
