"""Compare both V14 paces with extra SV observations in temporary runtime copies."""
import argparse
import json
from pathlib import Path
import subprocess
import shutil
import sys
import tempfile

HERE = Path(__file__).resolve().parent
GYM = HERE.parents[1]/"DST Gym"
sys.path.insert(0, str(GYM/"v14"))
import run as v14
import verify

prepare = v14.prepare


def observe(root, *, solo, approve_torch, resident):
    prepare(root)
    path = root/"playtest/observe.lua"
    source = path.read_text()
    header = "WICKER_SV_TEMPLATE=false\n"+(HERE/"training/sv_home.lua").read_text()
    if resident:
        runner = root/"worker.py"
        code = v14.replace_once(runner.read_text(), "test_auto_summon=true", "test_auto_summon=false")
        runner.write_text(v14.replace_once(code, "learning=false", "learning=true"))
        header = header.replace("WICKER_SV_TEMPLATE=false", "WICKER_SV_TEMPLATE=true")
        header += "\ndo\nlocal WICKER_TRAINING_SOLO=true\n"+(HERE/"training/resident.lua").read_text()+"\nend\n"
    elif solo:
        # Same explicitly independent, offline role as training/resident.lua.
        header += "\nassert(not survivor.playerOrder and not survivor._craftQuestion)\nsurvivor.soloPlayer=true\n"
    if approve_torch:
        # Only the pending torch, once per isolated replay. No durable setting.
        header += """
local holder={userid="KU_training_holder",IsValid=function() return true end,HasTag=function() return false end}
local answered=false
TheWorld:DoPeriodicTask(1,function()
    local q=survivor._craftQuestion
    if not answered and q and q.item=="torch" then
        answered=require("wicker_craft_permission").Reply(survivor,holder,q.id,2)
        if answered then print("[Training] APPROVE_ONCE torch "..q.id) end
    end
end)
"""
    header += "\n"+(HERE/"training/sv_gym.lua").read_text()
    # Keep the V14 runtime hash inclusive of these additional fields.
    source = v14.replace_once(source, "local function step()", header+"\nlocal function step()")
    path.write_text(v14.replace_once(source, "        s.inventory={}",
        "        observeAccounts(s,a)\n        s.inventory={}"))


def summary(folder):
    """Frame deltas for comparing paces. Native event totals live in train.py."""
    result = dict(frames=0, ate=0, spent=0, insane=0, night_frames=0, dark=0, cold=0,
                  hot=0, wet=0, hp_loss=0, waiting_base=0, homes=0, settled=False,
                  losses=None, uncovered_peak=None, solo=True, dusk_by_day={})
    first = previous = None
    with next(folder.glob("*/world-1/trace.jsonl")).open() as stream:
        for row in map(json.loads, stream):
            if not row.get("actor"):
                continue
            if previous is None:
                first = row
            else:
                if row["tick"] != previous["tick"]+1:
                    raise ValueError("Discontinuous actor observations")
                delta = row["hunger"]-previous["hunger"]
                result["ate"] += max(0,delta)
                result["spent"] += max(0,-delta)
                result["hp_loss"] += max(0,previous["hp"]-row["hp"])
            previous = row
            result["frames"] += 1
            # IsInsane() can return Lua nil when sane, omitted in native JSON.
            result["insane"] += bool(row.get("insane"))
            result["solo"] &= row["solo"]
            result["waiting_base"] += row.get("state")=="waiting_base"
            result["cold"] += row["temperature"]<0
            result["hot"] += row["hot"]
            result["wet"] += row["wetness"]>0
            if row["phase"]=="night":
                result["night_frames"] += 1
                result["dark"] += not row["in_light"]
            if row["phase"]=="dusk" and "stock" in row:
                stock = row["stock"]
                result["dusk_by_day"].setdefault(str(row["day"]), stock["fuel"]/stock["night"])
            if "home" in row:
                result["homes"] += 1
                home = row["home"]
                if home["settled"]:
                    result["settled"] = True
                    result["losses"] = max(result["losses"] or 0,home["losses"])
                    result["uncovered_peak"] = max(result["uncovered_peak"] or 0,home["uncovered"])
    if first is None:
        raise ValueError("Missing resident observations")
    result["sanity_net"] = previous["sanity"]-first["sanity"]
    result["final_hp"] = previous["hp"]
    return result


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--seed", type=int, required=True)
    p.add_argument("--ticks", type=int, default=10800)
    p.add_argument("--resume-fast", type=Path, help="Finish an interrupted matching pair")
    starts = p.add_mutually_exclusive_group()
    starts.add_argument("--companion", action="store_true", help="Reproduce default forage without the solo role")
    starts.add_argument("--resident", action="store_true", help="Use the day-zero training portal summon and settlement fixtures")
    starts.add_argument("--home", action="store_true", help="Observe the existing test home without adding fixtures")
    p.add_argument("--approve-torch",action="store_true", help="Approve the first torch once in an isolated companion replay")
    p.add_argument("--fast-only",action="store_true", help="Run one diagnostic without claiming paired verification")
    args = p.parse_args()
    if args.approve_torch and not args.companion:
        p.error("Torch replies are separate from solo runs")
    if args.fast_only and args.resume_fast:
        p.error("No extra run requested")
    if not 1 <= args.seed <= 2147483647 or sys.platform != "darwin":
        p.error("V14 requires macOS and a positive Lua seed")
    base = GYM/"build/v14-check"
    base.mkdir(parents=True, exist_ok=True)
    pair = Path(tempfile.mkdtemp(dir=base, prefix="sv-pair-")) if not args.resume_fast else args.resume_fast.resolve()
    if args.resume_fast:
        if pair.parent != base or (pair/"realtime").exists():
            p.error("Expected a V14 pair with only the fast batch")
        _,identity,_ = verify.read_batch(pair/"fast","fast")
        if identity["ticks"] != args.ticks or identity["lua_seed"] != args.seed:
            p.error("Different tick or seed settings")
    print(pair, flush=True)
    v14.prepare = lambda root: observe(root, solo=not (args.companion or args.home),
                                       approve_torch=args.approve_torch, resident=args.resident)
    with tempfile.TemporaryDirectory() as tmp:
        mod = Path(tmp)/"autonomous_wickerbottom"
        shutil.copytree(HERE.parent/mod.name,mod,ignore=shutil.ignore_patterns(".DS_Store"))
        for pace in (("fast",) if args.fast_only else ("fast", "realtime")):
            if args.resume_fast and pace=="fast":
                continue
            with tempfile.TemporaryDirectory() as runtime:
                version = v14.build_runtime(Path(runtime))
                runner = Path(runtime)/"worker.py"
                command = [sys.executable, str(runner), "--runtime",version,"--seed",str(args.seed),"--same-seed","--workers","1","--ticks",str(args.ticks),"--sample","1",
                            "--mode","home" if args.home else "forage","--mod",str(mod),"--output",str(pair/pace)]
                if pace=="fast":
                    command.append("--fast")
                subprocess.run(command, check=True)
    if args.fast_only:
        stats = summary(pair/"fast")
        (pair/"diagnostic.json").write_text(json.dumps(stats, indent=2))
        print(stats)
        return
    compare(pair)


def compare(pair):
    result = verify.verify(pair/"realtime",pair/"fast")
    stats = summary(pair/"fast")
    if stats != summary(pair/"realtime"):
        raise ValueError("Account mismatch")
    result["accounts"] = stats
    (pair/"verified.json").write_text(json.dumps(result, indent=2))
    print(result["observations"],stats)


if __name__ == "__main__":
    main()
