"""Fixed-width inputs for the native movement and gathering interface."""
from functools import lru_cache
from zlib import crc32

ACTIONS = 34
TARGETS = 24
WIDTH = 16 + 5 * TARGETS


@lru_cache(maxsize=8192)
def token(name):
    # Deterministic feature only. Native actions always use the original index.
    return (1 + crc32(name.encode()) % 65535) / 65536


def encode(obs, row, allowed):
    """Fill a float32 feature row and a boolean action mask in place."""
    inv = obs["inventory"]
    pending = obs["receipt"] == "pending"
    items = sum(inv.values())
    row[:16] = (obs["hp"]/150, obs["hunger"]/150, obs["sanity"]/250,
                obs["time"], obs["lit"], obs.get("shard") == "Caves",
                token(obs["sg"]), token(obs["hand"]), obs.get("fuel", 0),
                items/40, inv.get("twigs", 0)/40, inv.get("cutgrass", 0)/40,
                inv.get("flint", 0)/40, pending, obs["clockphase"] == "night",
                obs["clockphase"] == "dusk")
    allowed.fill(False)
    allowed[:1 if pending else 10] = True
    pos = 16
    for slot, (name, dx, dz, hint) in enumerate(obs["nearby"]):
        row[pos:pos+5] = (token(name), dx/20, dz/20, hint == 1, hint == 2)
        pos += 5
        if hint and not pending:
            allowed[10+slot] = True
    row[pos:] = 0
    return items
