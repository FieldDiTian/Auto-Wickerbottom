"""Reproducible inventory of SV policy sites. Run with --list for file:line evidence."""
import argparse
from collections import Counter
from pathlib import Path
import re

SCRIPTS = Path(__file__).resolve().parents[1]/"autonomous_wickerbottom/scripts"
SKILLS = """decision climate fire_fuel flingomatic food_policy food_storage food_transfer foraging
light_budget light_control light_fuel light_gear meals night_fuel rations sanity sanity_need
season_gear settle strategy survival survival_policy wetcold summer provisions rain equipped_light emergency_observation
camp_stock home_food spider_hunt roasting cooking cook_solver cook_job raid raid_food retreat
farm farm_nutrients farm_water"""
KERNEL = """homeostasis investment ledger preparation resource_account resource_delivery
resource_kit resource_outcome resource_plan resource_spend resource_trip"""
FILES = ["wicker_"+x+".lua" for x in SKILLS.split()] + ["robot/"+x+".lua" for x in KERNEL.split()]
# Numeric policy sites, named inclusion maps, and comparisons that enumerate
# accepted products. Quoted numbers and comments do not count as constants.
TOKEN = re.compile(r"""--\[\[.*?\]\]|--[^\n]*|"(?:\\.|[^"\\])*"|'(?:\\.|[^'\\])*'|[a-zA-Z_]\w*|(?:\d+\.\d+|\.\d+|\d+)(?:[Ee][-+]?\d+)?|==|~=|[<>]=?|[^\s]""", re.S)
NUMBER = re.compile(r"^(?:\d|\.\d)")
COMPARE = {"==", "~=", "<", ">", "<=", ">="}


def sites(source):
    tokens = [m for m in TOKEN.finditer(source) if not m[0].startswith("--")]
    words = [""]*4+[m[0] for m in tokens]+[""]*4
    lines = source.splitlines()
    depth = 0
    member_maps = []
    for i, token in enumerate(tokens,4):
        word = token[0]
        depth += (word=="{")-(word=="}")
        if word == "{":
            # Only literal membership maps. Do not charge runtime options,
            # diagnostics or predicted flags such as {coldReady=true}.
            member_maps.append(bool(re.match(
                r"\{(?:\s*\w+\s*=\s*true\s*,)+\s*\w+\s*=\s*true\s*,?\s*\}",
                source[token.start():token.start()+4096])))
        elif word == "}" and member_maps:
            member_maps.pop()
        kind = None
        if NUMBER.match(word):
            if words[i-1] in COMPARE or words[i+1] in COMPARE:
                kind = "threshold"
            elif words[i-1] == "[" and words[i+1] == "]":
                continue
            elif word not in ("0","1") or words[i-1] == "=" and words[i-2].isupper():
                kind = "constant"
        elif member_maps and member_maps[-1] and words[i+1:i+3] == ["=", "true"] and words[i-1] in ("{",","):
            kind = "member"
        elif word.startswith(("'",'"')) and (
                words[i-2] in ("prefab","product") and words[i-1] in ("==","~=")
                or depth and words[i-1] in ("{",",") and words[i+1] in (",","}")):
            kind = "member"
        if kind:
            line = source.count("\n",0,token.start())+1
            yield kind,line,word,lines[line-1].strip()


def inventory(root):
    for name in FILES:
        source = (root/name).read_text()
        if name == "wicker_decision.lua":
            # Only the admission checks. The score and the task priority table
            # also contain many numbers unrelated to survival.
            start = source.index("    local function add(")
            end = source.index("        local option = ", start)
            source = "\n"*source.count("\n",0,start)+source[start:end]
        yield name,list(sites(source))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--list", action="store_true")
    parser.add_argument("--root", type=Path, default=SCRIPTS)
    args = parser.parse_args()
    total = Counter()
    for name,rows in inventory(args.root):
        counts = Counter(row[0] for row in rows)
        total.update(counts)
        if args.list:
            for kind,line,word,fragment in rows:
                print(f"{name}:{line} {kind} {word}  {fragment}")
        else:
            print(f"| {name} | {counts['threshold']} | {counts['member']} | {counts['constant']} | {len(rows)} |")
    print(f"| Total | {total['threshold']} | {total['member']} | {total['constant']} | {sum(total.values())} |")


if __name__ == "__main__":
    main()
