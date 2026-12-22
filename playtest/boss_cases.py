"""One live encounter per private world. Keys used by the original CLI stay valid."""
from pathlib import Path
import re

# Multi-target encounters must account for every participant, in any order.
GROUPS = {
    "twins": ["twinofterror1", "twinofterror2"],
    "chess": ["shadow_knight", "shadow_bishop", "shadow_rook"],
    "towers": ["vault_pillar_guard"] * 4,
}
SPECIAL = dict(champion="alterguardian_phase1", scion="alterguardian_phase4_lunarrift",
               abomination="shrouden", fuelweaver="stalker_atrium")
SOLO = """antlion bearger beequeen crabking daywalker daywalker2 deerclops dragonfly
eyeofterror klaus leif lordfruitfly malbatross minotaur moose mutatedbearger
mutateddeerclops mutatedwarg sharkboi spiderqueen stalker stalker_forest toadstool
toadstool_dark worm_boss worm_boss_shadow rocky_boss_shadow bat_boss_shadow
alterguardian_phase1_lunarrift wagboss_robot charlie_boss""".split()
EXTRA = "leif_sparse warg rocky_boss bat_boss".split()
CASES = {**{k: [k] for k in SOLO + EXTRA}, **GROUPS, **{k: [v] for k, v in SPECIAL.items()}}
SEA = {"crabking", "malbatross"}
NIGHT = {"eyeofterror", "twins", "chess", "stalker_forest"}
CAVES = set("""daywalker minotaur stalker fuelweaver toadstool toadstool_dark
worm_boss worm_boss_shadow rocky_boss_shadow bat_boss_shadow rocky_boss bat_boss
towers charlie_boss abomination""".split())
SEASON = dict(antlion="summer", deerclops="winter", mutateddeerclops="winter",
              klaus="winter", sharkboi="winter", moose="spring")
SCENES = {
    "baseline": {},
    "winter": dict(season="winter", temperature=10),
    "spring": dict(season="spring", rain=True),
    "summer": dict(season="summer", temperature=58),
    "autumn": dict(season="autumn"),
    "dusk": dict(phase="dusk", cycle=True),
    "night": dict(phase="night"),
    "rocks": dict(rocks=True),
    "adds": dict(adds=True),
    "mixed": dict(phase="dusk", cycle=True, season="spring", rain=True, rocks=True, adds=True),
}
# These are controlled proxies in a Master world. Always label them as such.
def config(key, scene):
    settings = dict(season=SEASON.get(key, "autumn"), phase="night" if key in NIGHT else "day")
    settings.update(SCENES[scene])
    arena = ("ocean" if key in SEA else "cave_proxy" if key in CAVES else
             "ice_proxy" if key == "sharkboi" else "surface")
    return dict(boss=key, scene=scene, members=CASES[key], arena=arena, **settings)


def verify(script_dir):
    data = (Path(script_dir) / "screens/redux/scrapbookdata.lua").read_text()
    vanilla = set(re.findall(r'^\s*(\w+)\s*=\s*\{[^\n]*?type="giant"', data, re.M))
    covered = {p for key, members in CASES.items() if key not in EXTRA for p in members}
    if not vanilla or covered != vanilla:
        raise ValueError(f"missing={vanilla-covered}, stale={covered-vanilla}")
    return len(vanilla)
