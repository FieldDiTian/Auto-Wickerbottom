"""Offline real-brain boss trials. See docs/BOSS_COMBAT.md for interpretation."""
import argparse
import hashlib
from contextlib import ExitStack
import json
import math
import os
from pathlib import Path
import re
import sys
import secrets
import socket
import tempfile

from boss_cases import CASES, SCENES, SPECIAL, config, verify
from combat_probe_world import lua_value, send
from core_world import start
from launch import (DEDICATED, PROJECT, command, dedicated_bundle, free_port, installed_game,
                    prepare_saved_world, snapshot_inventory, validate_snapshot, wait_for)


EXCLUDED = {"gunpowder", "mitegland", "firegland", "bomb_lunarplant", "boomerang",
            "voidcloth_boomerang", "staff_lunarplant", "staff_tornado", "firestaff",
            "icestaff", "icestaff2", "icestaff3", "firepen", "firestaff2"}


def forbidden(items, *, queen=False, crystal=False):
    # crystal: the user allows the fire staff against the crystal Deerclops only.
    return any(i in EXCLUDED or i.startswith(("blowdart", "slingshot")) for i in items
               if not (queen and i == "voidcloth_boomerang" or crystal and i == "firestaff"))


def code_id():
    """Hash the live local sources too, including uncommitted changes."""
    mod = PROJECT / "autonomous_wickerbottom"
    paths = [*mod.rglob("*.lua"), PROJECT/"playtest/fixtures/champion.lua",
             PROJECT/"playtest/boss_cases.py", PROJECT/"playtest/fixtures/atrium.lua", Path(__file__).resolve()]
    paths.extend((PROJECT/"playtest/fixtures/active_vault_trial").glob("*.lua"))
    paths.extend((PROJECT/"playtest/fixtures/active_garden").glob("*.lua"))
    paths.extend((PROJECT/"playtest/fixtures/active_lava").glob("*.lua"))
    paths.extend((PROJECT/"playtest/fixtures/active_shoal").glob("*.lua"))
    paths.extend((PROJECT/"playtest/fixtures/active_reef").glob("*.lua"))
    paths.extend((PROJECT/"playtest/fixtures/active_prison").glob("*.lua"))
    paths.extend((PROJECT/"playtest/fixtures/active_bat_cave").glob("*.lua"))
    paths.extend((PROJECT/"playtest/fixtures/active_cap").glob("*.lua"))
    paths.append(PROJECT/"playtest/fixtures/scrap_setup.lua")
    paths.append(PROJECT/"playtest/fixtures/boss_loadouts.json")
    paths.append(PROJECT/"run-isolated.sh")
    digest = hashlib.sha256()
    for path in sorted(paths):
        digest.update(str(path.relative_to(PROJECT)).encode() + b"\0")
        digest.update(hashlib.sha256(path.read_bytes()).digest())
    return digest.hexdigest()


def parse_receipt(line):
    # Subfields (phases=p1=..., insert=.../head_kept=...) belong to their
    # parent. Reasons can contain spaces, e.g. "withdraw: armor gone".
    return dict(re.findall(r"(?:^|\s)(\w+)=(.*?)(?=\s+\w+=|$)", line.strip()))


def copy_atrium_start(source, root):
    """Copy only the paired, unused generation from a local encounter."""
    root = root.resolve()
    prepare_saved_world(source, root)
    for shard in ("restored-save", "restored-caves"):
        save = root / shard
        if not save.is_dir():
            raise RuntimeError("missing linked Caves save")
        session, _, _ = snapshot_inventory(save)
        folder = save / "session" / session
        generation = "0000000002"
        meta = folder / (generation + ".meta")
        if (not meta.exists() or b"clock={}" not in meta.read_bytes()
                or any(p.is_dir() for p in folder.iterdir())):
            raise RuntimeError("no unused generation 2 in paired test world")
        validate_snapshot(save, session, generation)
        # Work only on the private copy. A later generation may already
        # contain a resident, used gate or combat drops.
        for path in folder.iterdir():
            if path.stem != generation:
                path.unlink()


def atrium_server(stack, app, root, env, cache, port, settings):
    """Create a paired offline world, requesting the sole resident in Caves."""
    cave = free_port(range(port, port+3), stack, cache, use_requested=False)
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as sock:
        sock.bind(("127.0.0.1", 0))
        link = sock.getsockname()[1]
    env.update(DST_TEST_MODE="forage", DST_TEST_AUTO_SUMMON="false",
               DST_TEST_CAVE_PORT=str(cave), DST_TEST_LINK_PORT=str(link),
               DST_TEST_LINK_KEY=secrets.token_hex(24), DST_TEST_CAVE_ID="2")
    masterlog, log = root/"master.log", root/"server.log"
    args = ["bash", "run-isolated.sh", str(root)]
    if settings.get("replay"):
        copy_atrium_start(Path(settings["replay"]), root)
        args.append("--prepared-save")
    master = start(stack, args, masterlog, env, PROJECT)
    wait_for(master, masterlog, "^Test root:", 15)
    if settings["arena"] in ("garden", "prison", "cap", "bat_cave", "vault_trial"):
        fixture = "active_" + settings["arena"]
        # Private test bundle and isolated Caves only. The Workshop and
        # player mod directories never see this fixture.
        mods = app/"Contents/mods"
        assert mods.resolve() == (root/"WickerDedicated.app/Contents/mods").resolve()
        (mods/fixture).symlink_to(PROJECT/"playtest/fixtures"/fixture, target_is_directory=True)
        overrides = root/"state/DoNotStarveTogether/WickerTest/Caves/modoverrides.lua"
        config = overrides.read_text()
        assert config.startswith("return { autonomous_wickerbottom")
        overrides.write_text(config.replace("return {", "return { "+fixture+"={enabled=true},", 1))
    binary = app/"Contents/MacOS"/DEDICATED
    server = start(stack, [str(binary), "-offline", "-skip_update_server_mods",
                  "-persistent_storage_root", str(root/"state"), "-conf_dir", "DoNotStarveTogether",
                  "-cluster", "WickerTest", "-shard", "Caves", "-ugc_directory", str(root/"ugc-caves")],
                  log, env, binary.parent)
    wait_for(master, masterlog, r"World .*\(Caves\) is now connected", 210)
    wait_for(server, log, r"World .*\(Master\) is now connected", 210)
    command(master, 'TheWorld:PushEvent("ms_setseason",' + lua_value(settings["season"]) + ')')
    phase = settings.get("cavePhase", "night")
    command(master, 'TheWorld:PushEvent("ms_setclocksegs",{' + phase + '=16})')
    command(master, 'TheWorld:PushEvent("ms_setphase",' + lua_value(phase) + ')')
    if settings["arena"] == "cap":
        wait_for(server, log, r"^\[[\d:]+\]: \[Champion\] CAP_READY", 55)
    send(server, (PROJECT/"playtest/fixtures/atrium.lua").read_text())
    wait_for(server, log, r"^\[[\d:]+\]: \[Champion\] CAVE_READY", 90)
    command(master, 'TheSim:SetTimeScale(' + str(settings["timescale"]) + ')')
    if settings.get("watchJunk"):
        begin_scrap(master, "linked", False)
    return server, master


def begin_scrap(master, source, rifts):
    command(master, "SCRAP_SETUP=" + lua_value(dict(source=source, rifts=rifts)))
    send(master, (PROJECT/"playtest/fixtures/scrap_setup.lua").read_text())


def trial(opts, settings, root):
    print(root, flush=True)
    app = dedicated_bundle(installed_game(), root)
    log = root / "server.log"
    with ExitStack() as stack:
        cache = Path.home() / "Library/Caches/WickerbottomPlaytest"
        cache.mkdir(parents=True, exist_ok=True)
        port = opts.port or free_port(locks=stack, cache=cache)
        env = dict(os.environ, DST_APP=str(app), DST_TEST_MODE="smoke", DST_TEST_PORT=str(port))
        if settings["arena"] in ("atrium", "shadow_arena", "garden", "prison", "cap", "cave_fossil", "worm_wave", "rock_herd", "bat_cave", "vault_trial"):
            server, master = atrium_server(stack, app, root, env, cache, port, settings)
        else:
            if settings.get("arena")=="shoal":
                mods = app/"Contents/mods"
                assert mods.resolve() == (root/"WickerDedicated.app/Contents/mods").resolve()
                (mods/"active_shoal").symlink_to(PROJECT/"playtest/fixtures/active_shoal", target_is_directory=True)
                env["DST_TEST_SHOAL"] = "true"
            if settings.get("arena")=="reef":
                mods = app/"Contents/mods"
                assert mods.resolve() == (root/"WickerDedicated.app/Contents/mods").resolve()
                (mods/"active_reef").symlink_to(PROJECT/"playtest/fixtures/active_reef", target_is_directory=True)
                env["DST_TEST_REEF"] = "true"
            if settings.get("lavaField"):
                mods = app/"Contents/mods"
                assert mods.resolve() == (root/"WickerDedicated.app/Contents/mods").resolve()
                (mods/"active_lava").symlink_to(PROJECT/"playtest/fixtures/active_lava", target_is_directory=True)
                env["DST_TEST_LAVA_FIELD"] = "true"
            server = start(stack, ["bash", "run-isolated.sh", str(root)], log, env, PROJECT)
            wait_for(server, log, r"\[Wickerbot\] SMOKE PASS", 180)
        if settings["arena"] == "junkyard":
            begin_scrap(server, "fixture", settings["rifts"])
            wait_for(server, log, r"^\[[\d:]+\]: \[ScrapSetup\]\s+READY", 35)
        command(server, "CHAMPION_CONFIG=" + lua_value(settings))
        send(server, (PROJECT / "playtest/fixtures/champion.lua").read_text())
        wait_for(server, log, r"^\[[\d:]+\]: \[Champion\] DONE\b", 210 + opts.limit / opts.timescale,
                 reject=r'^\[[\d:]+\]: (?:\[string "-- Isolated encounter.*\]:[0-9]+:|\[Shard\] We have been disconnected from the master)')
        if settings.get("watchJunk") and re.search(r"\[Champion\] TRIAL .* outcome=win ", log.read_text(errors="replace")):
            wait_for(master, root/"master.log", r"^\[[\d:]+\]: \[ScrapSetup\]\s+READY", 110 + 300 / opts.timescale)
    keep = ("[Champion]", "COMMIT", "DUEL", "MISSION", "TASK", "DECIDE") if opts.trace else ("[Champion]", "COMMIT", "DUEL leave", "DUEL decline", "MISSION")
    lines = [l.split("]: ", 1)[-1] for l in log.read_text(errors="replace").splitlines()
             if "RemoteCommandInput" not in l and any(k in l for k in keep)]
    out = root / "summary.txt"
    out.write_text("\n".join(lines) + "\n")
    for line in lines:
        print(line)
    print(out)
    receipts = [l for l in lines if l.startswith("[Champion] TRIAL ")]
    if len(receipts) != 1:
        raise RuntimeError(f"expected one result in {out}")
    world = re.search(r"World generated on build (\d+).*?using seed: (-?\d+)", log.read_text(errors="replace"))
    extra = {}
    if settings.get("watchJunk"):
        witness = (root/"master.log").read_text(errors="replace")
        if re.search(r"^\[[\d:]+\]: \[ScrapSetup\]\s+READY", witness, re.M):
            extra["junk_ready"] = True
    return dict(log=str(log), settings=settings, seed=world[2] if world else None,
                build=world[1] if world else None,
                result=parse_receipt(receipts[0]), **extra)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--boss", default="champion", choices=[*CASES, "all"])
    parser.add_argument("--start-stage", type=int, default=1, choices=(1, 2, 3), help="Champion diagnostics only")
    parser.add_argument("--scene", nargs="+", choices=SCENES, default=["baseline"])
    parser.add_argument("--field-season", choices=["spring", "summer", "autumn", "winter"],
                        help="combine a surface night, dusk, rocks or adds trial with seasonal conditions")
    parser.add_argument("--verify", action="store_true", help="check local giant index and exit")
    parser.add_argument("--dry-run", action="store_true", help="print configs only")
    parser.add_argument("--results", type=Path, help="append one JSON line per independent run")
    parser.add_argument("--food", nargs="*", default=[], help="prefab=count pairs")
    parser.add_argument("--trials", type=int, default=1)
    parser.add_argument("--limit", type=float, default=3800, help="game seconds per trial")
    parser.add_argument("--timescale", type=float, default=4)
    parser.add_argument("--worn", nargs="+", help="pre-fight equipment in distinct vanilla slots")
    parser.add_argument("--kit", nargs="+", help="default per boss")
    parser.add_argument("--bombs", type=int, help=argparse.SUPPRESS)
    parser.add_argument("--darts", type=int, help=argparse.SUPPRESS)
    parser.add_argument("--recorded-kit", action="store_true",
                        help="use equipment, books and food from a recorded win for this boss")
    parser.add_argument("--new-moon", action="store_true",
                        help="prepare a trio of marble sculptures for Wickerbottom to hammer on a new moon")
    parser.add_argument("--hunt-box",action="store_true",help="issue a single Guide hunt for the entire Terrarium encounter")
    parser.add_argument("--dawn-charge", choices=("normal","burst"),
                        help="Twins retreat drill only: advance dawn on a native windup")
    parser.add_argument("--guide-box",action="store_true",help="order Wickerbottom to activate the Terrarium through the Guide")
    parser.add_argument("--terrarium", action="store_true",
                        help="activate a normal or crimson Terrarium and verify the original encounter, loot and cooldown")
    parser.add_argument("--shore", action="store_true",
                        help="start a Terrarium fight near a measured natural shoreline")
    parser.add_argument("--return-night", action="store_true",
                        help="reactivate the same Terrarium after dawn, with no intervening stocking")
    parser.add_argument("--night-segs", type=int, choices=range(1, 15),
                        help="with --terrarium, --new-moon or surface --fossils, set the first night length in segments, then let the seasons adjust it")
    parser.add_argument("--crop-spawn", action="store_true", help="expire the farm timer, grow 15 carrots and verify the natural spawn and fruit")
    parser.add_argument("--moose-nest", action="store_true", help="hatch a linked egg and require the full brood after Moose/Goose")
    parser.add_argument("--native-vitals", action="store_true", help="keep natural player health, hunger, sanity and temperature")
    parser.add_argument("--hunt", action="store_true", help="mark the Warg's tile through Guide hunt instead of forcing aggro")
    parser.add_argument("--books", nargs="*")
    parser.add_argument("--insert", type=float, help="Guide order in seconds (default 60 on original four, disabled elsewhere), negative disables")
    parser.add_argument("--pillar", action="store_true", help="start beside a natural pillar and check its collision event")
    parser.add_argument("--junkyard", action="store_true", help="supply prior cave defeat, advance spawn clock and rummage the generated heap")
    parser.add_argument("--post-champion", action="store_true", help="supply the moonstorm completion event before waking the generated heap")
    parser.add_argument("--rifts", action="store_true", help="enable lunar rifts before the junkyard trial")
    parser.add_argument("--watch-junk", action="store_true", help="after a prison victory wait for the real RPC then advance surface cycles")
    parser.add_argument("--raise-stalker", action="store_true", help="supply eight fossils and an infused heart instead of an existing ritual NPC")
    parser.add_argument("--ice-hole", action="store_true", help="fish at a native ocean ice hole and fight Frostjaw")
    parser.add_argument("--moon-device", action="store_true", help="build the final device, fight all three phases and mine the remains")
    parser.add_argument("--moon-hound", action="store_true", help="one wild hound targets Wickerbottom 12s into phase three")
    parser.add_argument("--moon-pack", choices=("beefalo", "nettle", "eyebrella"),
                        help="fixed device trial supplies, independent of starting season")
    parser.add_argument("--reef", action="store_true", help="socket a native Crab King, kill it and winch its Celestial Tribute aboard")
    parser.add_argument("--shoal", action="store_true", help="row from outside a generated shoal, kill its Malbatross and recover the bill")
    parser.add_argument("--leak", action="store_true", help="start with a leaking hull and require a patch on the same boat")
    parser.add_argument("--ice-trade", action="store_true", help="also exchange one landed fish and retrieve a Bootleg")
    parser.add_argument("--wag-arena", action="store_true", help="use the island arena and its native lever")
    parser.add_argument("--revenant-site", action="store_true", help="install six drones, capture the Revenant and deliver its core")
    parser.add_argument("--wag-build", action="store_true", help="deliver all seven captured cages to Wagstaff first")
    parser.add_argument("--wag-wrap", action="store_true", help=argparse.SUPPRESS)
    parser.add_argument("--wag-extra-staff", action="store_true", help=argparse.SUPPRESS)
    parser.add_argument("--wag-delay", type=int, help="seconds after the first hit before the arena hound enters (default 12)")
    parser.add_argument("--wag-darts", action="store_true", help=argparse.SUPPRESS)
    parser.add_argument("--wag-guard", choices=["robot", "scion"], help="send the extra hound after the first hit in a specific fight")
    parser.add_argument("--wag-climate", action="store_true", help=argparse.SUPPRESS)
    parser.add_argument("--wag-lunar", action="store_true", help=argparse.SUPPRESS)
    parser.add_argument("--wag-bundle", action="store_true", help=argparse.SUPPRESS)
    parser.add_argument("--wag-glow", action="store_true", help="use three staves and eight Glow Berries in the assembled arena")
    parser.add_argument("--wag-staves", action="store_true", help="replace the cane in the assembled chain kit with a fourth Lazy Explorer")
    parser.add_argument("--wag-chain", action="store_true", help="also defeat the native Scion without restocking")
    parser.add_argument("--vault-trial", action="store_true", help="open the native key1 room on linked Caves")
    parser.add_argument("--vault-key", action="store_true", help="also solve all crawler sockets and collect the key")
    parser.add_argument("--bat-day", action="store_true", help="approach a still-occupied den in cave daylight")
    parser.add_argument("--bat-cave", action="store_true", help="start near a generated Hound Batilisk den on linked Caves")
    parser.add_argument("--rock-herd", action="store_true", help="advance a generated sleeping cave herd to the native Rock Master upgrade")
    parser.add_argument("--worm-wave", action="store_true", help="trigger an upgraded native hounded wave on linked Caves")
    parser.add_argument("--cap-pack", action="store_true", help="carry an equipped Krampus Sack, spare flutes and dried fire nettles")
    parser.add_argument("--cap-chest", action="store_true", help="stage one upgraded Scaled Chest before the cave cap trial")
    parser.add_argument("--cap", action="store_true", help="start at the native active Toadstool cap on the linked cave shard")
    parser.add_argument("--prison", action="store_true", help="free the chained Werepig in generated Caves and verify surrender and loot")
    parser.add_argument("--hive", action="store_true", help="hammer a generated giant hive and recover Bee Queen loot")
    parser.add_argument("--lava-field", action="store_true", help="use the world's Dragonfly spawner and lava ponds")
    parser.add_argument("--fossils", action="store_true", help="build and summon the non-Atrium Stalker with inventory supplies")
    parser.add_argument("--stash", action="store_true", help="assign one locked Loot Stash, require both Klaus lives and native bundles")
    parser.add_argument("--garden", action="store_true", help="fight the naturally generated Ancient Guardian in linked Caves")
    parser.add_argument("--pair", action="store_true", help="wake a second, sparse treeguard beside the first")
    parser.add_argument("--torches", type=int, default=0, help="carry this many torches against the Crystal Deerclops")
    parser.add_argument("--fire-staff", action="store_true", help="carry a fire staff against the Crystal Deerclops")
    parser.add_argument("--deer-warmth", action="store_true", help="add four dried fire nettles to the Deerclops loadout")
    parser.add_argument("--varg-warmth", action="store_true", help="pack four dried fire nettles for cold flame exposure")
    varg_kit = parser.add_mutually_exclusive_group()
    varg_kit.add_argument("--varg-blink", action="store_true", help="carry a staff and returning weapon for hound waves")
    varg_kit.add_argument("--varg-darts", action="store_true", help=argparse.SUPPRESS)
    parser.add_argument("--antlion-tribute", action="store_true", help="mark the generated summer Antlion and give one of two cooled Thermal Stones")
    parser.add_argument("--antlion-darts", action="store_true", help=argparse.SUPPRESS)
    parser.add_argument("--field-light", "--moose-light", dest="field_light", action="store_true", help="pack a miner hat in place of the lantern")
    parser.add_argument("--bear-cakes", action="store_true", help="pack Shroomcakes and dried fire nettles with the Bearger kit")
    parser.add_argument("--atrium-ritual", action="store_true", help="stock a key, eight bones and a heart at an untouched gate")
    parser.add_argument("--atrium", action="store_true", help="Fuelweaver in a fresh linked Caves shard at night")
    parser.add_argument("--shadow-arena", action="store_true", help="use the Caves virtual boss room, queen or Abomination")
    parser.add_argument("--queen-pipe-probe", action="store_true",
                        help="omit the boomerang for a short Queen fallback and tooth reserve check")
    parser.add_argument("--shadow-chain", action="store_true",
                        help="follow the Queen into the Abomination encounter in one native room with one inventory")
    parser.add_argument("--replay-atrium", type=Path, help="copy generation 2 of an isolated linked Caves test for debugging")
    parser.add_argument("--trace", action="store_true")
    parser.add_argument("--port", type=int, choices=range(11000, 11019))
    opts = parser.parse_args()
    if opts.verify:
        directory = os.environ.get("DST_SCRIPTS", Path.home()/".local/share/dst-scripts/scripts")
        print(f"{verify(directory)} vanilla giants, {len(CASES)} cases, {len(SCENES)} scenes")
        return
    if opts.trials < 1 or not all(math.isfinite(x) and x > 0 for x in (opts.limit, opts.timescale)) or (opts.insert is not None and not math.isfinite(opts.insert)):
        parser.error("check --trials, --timescale, --limit and --insert")
    if opts.start_stage > 1 and opts.boss != "champion":
        parser.error("--start-stage only applies to champion")
    if opts.junkyard and opts.boss != "daywalker2" or (opts.rifts or opts.post_champion) and not opts.junkyard:
        parser.error("--junkyard requires --boss daywalker2 and --rifts / --post-champion require --junkyard")
    if opts.ice_trade and not opts.ice_hole:
        parser.error("--ice-trade requires --ice-hole")
    if opts.moon_device and (opts.boss!="champion" or opts.start_stage!=1):
        parser.error("--moon-device requires a complete Champion fight with construction materials")
    if opts.moon_hound and not opts.moon_device:
        parser.error("--moon-hound requires --moon-device")
    if opts.moon_pack:
        if not opts.moon_device:
            parser.error("--moon-pack requires --moon-device")
        if (opts.recorded_kit or opts.worn or opts.kit or opts.food or opts.books is not None
                or opts.darts is not None or opts.bombs is not None):
            parser.error("--moon-pack already specifies all equipment and food")
        cold = opts.moon_pack != "eyebrella"
        warming = "firenettles_dried=20"
        opts.worn = ["armor_voidcloth", "beefalohat" if cold else "eyebrellahat", "hambat"]
        opts.kit = ["orangestaff"] * 2 + ["cane", "minerhat", "minerhat", "goldenpickaxe"] + ["voidcloth_kit"] * 20
        opts.food = (["dragonpie=40", "shroomcake=40", "jellybean=28", warming] if cold else
                     ["dragonpie=40", "frozenbananadaiquiri=40", "jellybean=28", "shroomcake=40"])
        opts.books = []
    if opts.reef and (opts.boss!="crabking" or opts.hunt):
        parser.error("--reef requires --boss crabking without --hunt")
    if opts.shoal and opts.boss!="malbatross" or opts.leak and not opts.shoal:
        parser.error("--shoal requires --boss malbatross and --leak requires --shoal")
    if opts.ice_hole and opts.boss!="sharkboi":
        parser.error("--ice-hole requires --boss sharkboi")
    if opts.revenant_site:
        if opts.boss != "alterguardian_phase1_lunarrift":
            parser.error("--revenant-site needs the Celestial Revenant")
        opts.recorded_kit = True
    if opts.wag_guard and (not (opts.wag_build and opts.wag_chain) or any(s not in ("adds","mixed") for s in opts.scene)):
        parser.error("--wag-guard needs --wag-build --wag-chain and an adds or mixed scene")
    if opts.wag_extra_staff and not (opts.wag_darts or opts.wag_climate):
        parser.error("--wag-extra-staff requires --wag-darts or --wag-climate")
    if opts.wag_delay is not None and (not opts.wag_guard or opts.wag_delay < 1):
        parser.error("--wag-delay requires --wag-guard and positive seconds")
    if opts.wag_darts and not (opts.wag_guard and opts.wag_wrap and opts.wag_lunar):
        parser.error("--wag-darts requires --wag-guard, --wag-wrap and --wag-lunar")
    if opts.wag_climate and (not (opts.wag_wrap and opts.wag_lunar) or any(s not in ("winter","summer") for s in opts.scene)):
        parser.error("--wag-climate requires --wag-wrap --wag-lunar and a winter or summer scene")
    if opts.wag_wrap:
        opts.wag_bundle = True
    if opts.wag_lunar and not opts.wag_bundle:
        parser.error("--wag-lunar requires --wag-bundle")
    if sum([opts.wag_staves, opts.wag_glow, opts.wag_bundle]) > 1:
        parser.error("choose one arena loadout")
    if opts.wag_staves or opts.wag_glow or opts.wag_bundle:
        if not (opts.wag_build and opts.wag_chain):
            parser.error("arena loadouts require --wag-build --wag-chain")
        opts.recorded_kit = True
    if (opts.wag_build or opts.wag_chain) and not opts.wag_arena:
        parser.error("--wag-build and --wag-chain require --wag-arena")
    if opts.wag_arena and (opts.boss != "wagboss_robot" or opts.hunt):
        parser.error("--wag-arena requires --boss wagboss_robot without a hunt marker")
    if opts.vault_key and not opts.vault_trial:
        parser.error("--vault-key needs --vault-trial")
    if opts.vault_trial and (opts.boss != "towers" or opts.hunt or "dusk" in opts.scene):
        parser.error("--vault-trial requires --boss towers and a night-compatible scene")
    if opts.bat_day and (not opts.bat_cave or "night" in opts.scene):
        parser.error("--bat-day requires --bat-cave without a night scene")
    if opts.bat_cave and (opts.boss not in ("bat_boss", "bat_boss_shadow") or "dusk" in opts.scene or opts.hunt):
        parser.error("--bat-cave requires a Hound Batilisk and a night-compatible scene")
    if opts.raise_stalker and not (opts.rock_herd and opts.boss == "rocky_boss_shadow"
                                  or opts.bat_cave and opts.boss == "bat_boss_shadow"):
        parser.error("--raise-stalker requires --rock-herd --boss rocky_boss_shadow or --bat-cave --boss bat_boss_shadow")
    if opts.rock_herd and (opts.boss not in ("rocky_boss", "rocky_boss_shadow") or "dusk" in opts.scene or opts.hunt):
        parser.error("--rock-herd requires --boss rocky_boss or rocky_boss_shadow and a night-compatible scene")
    if opts.worm_wave and (opts.boss not in ("worm_boss", "worm_boss_shadow") or "dusk" in opts.scene or opts.hunt):
        parser.error("--worm-wave requires --boss worm_boss or worm_boss_shadow and a night-compatible scene")
    if opts.cap_pack:
        if not opts.cap or opts.cap_chest:
            parser.error("--cap-pack requires --cap without a chest")
        opts.recorded_kit = True
    if opts.cap_chest and not opts.cap:
        parser.error("--cap-chest requires --cap")
    if opts.cap and (opts.boss not in ("toadstool", "toadstool_dark") or "dusk" in opts.scene or opts.hunt):
        parser.error("--cap requires --boss toadstool or toadstool_dark and a night-compatible scene")
    if opts.watch_junk and not opts.prison:
        parser.error("--watch-junk requires --prison")
    if opts.prison and (opts.boss != "daywalker" or "dusk" in opts.scene):
        parser.error("--prison requires --boss daywalker and a night-compatible scene")
    if opts.hive and opts.boss != "beequeen":
        parser.error("--hive requires --boss beequeen")
    if opts.lava_field and opts.boss != "dragonfly":
        parser.error("--lava-field requires --boss dragonfly")
    if opts.fossils and (opts.boss not in ("stalker", "stalker_forest") or "dusk" in opts.scene):
        parser.error("--fossils requires stalker or stalker_forest and a night start")
    if opts.stash and (opts.boss != "klaus" or opts.hunt):
        parser.error("--stash requires --boss klaus without --hunt")
    if opts.new_moon and opts.boss != "chess":
        parser.error("--new-moon requires --boss chess")
    if opts.hunt_box:
        opts.guide_box=True
    if opts.dawn_charge:
        if opts.boss!="twins" or not opts.hunt_box or not opts.night_segs:
            parser.error("--dawn-charge requires --boss twins --hunt-box --night-segs")
        opts.trace=True
    if opts.guide_box:
        opts.recorded_kit=opts.terrarium=True
    if opts.shore and not opts.terrarium:
        parser.error("--shore requires --terrarium")
    if opts.terrarium and opts.boss not in ("eyeofterror", "twins"):
        parser.error("--terrarium requires --boss eyeofterror or twins")
    if opts.return_night and not (opts.terrarium and opts.night_segs):
        parser.error("--return-night requires --terrarium and --night-segs")
    if opts.night_segs and not (opts.terrarium or opts.new_moon or opts.fossils and opts.boss == "stalker_forest"):
        parser.error("--night-segs requires --terrarium, --new-moon or surface --fossils")
    if opts.crop_spawn and opts.boss!="lordfruitfly":
        parser.error("--crop-spawn requires --boss lordfruitfly")
    if opts.moose_nest and (opts.boss != "moose" or any(scene in {"summer","winter","autumn"} for scene in opts.scene)):
        parser.error("--moose-nest requires Moose/Goose in spring")
    if opts.hunt and opts.boss != "warg":
        parser.error("--hunt currently supports --boss warg")
    if opts.queen_pipe_probe:
        if not opts.shadow_chain or not opts.recorded_kit:
            parser.error("--queen-pipe-probe requires --shadow-chain --recorded-kit")
    if opts.shadow_chain:
        if opts.boss != "charlie_boss":
            parser.error("--shadow-chain begins with --boss charlie_boss")
        opts.shadow_arena = True
    if opts.varg_darts or opts.varg_blink or opts.varg_warmth:
        if opts.boss != "mutatedwarg":
            parser.error("Varg loadouts require mutatedwarg")
        opts.recorded_kit = True
    if opts.antlion_tribute:
        if (opts.boss!="antlion" or opts.field_season not in (None,"summer")
                or any(s not in {"baseline","summer","night","dusk","rocks","adds"} for s in opts.scene)):
            parser.error("--antlion-tribute requires a dry summer Antlion scene")
        opts.field_light=True
    if opts.antlion_darts:
        if opts.boss != "antlion":
            parser.error("--antlion-darts requires antlion")
        opts.recorded_kit = True
    if opts.field_season:
        if not opts.field_light or any(s not in {"dusk", "night", "rocks", "adds"} for s in opts.scene):
            parser.error("--field-season requires --field-light and night, dusk, rocks or adds")
        if opts.boss == "moose" and opts.field_season != "spring":
            parser.error("Moose/Goose leaves outside spring")
    if opts.field_light:
        if opts.boss not in {"moose", "warg", "deerclops", "bearger", "spiderqueen", "lordfruitfly", "antlion", "mutateddeerclops", "mutatedbearger", "leif", "leif_sparse"}:
            parser.error("--field-light requires a supported surface encounter")
        opts.recorded_kit = True
    if opts.fire_staff and opts.boss != "mutateddeerclops":
        parser.error("--fire-staff is allowed against the Crystal Deerclops only")
    if opts.deer_warmth:
        if opts.boss not in {"deerclops", "mutateddeerclops"}:
            parser.error("--deer-warmth requires Deerclops or Crystal Deerclops")
        opts.recorded_kit = True
    if opts.bear_cakes:
        if opts.boss != "bearger":
            parser.error("--bear-cakes requires --boss bearger")
        opts.recorded_kit = True
    if opts.atrium_ritual:
        opts.atrium=True
        if opts.recorded_kit or opts.hunt:
            parser.error("--atrium-ritual uses a separate amulet-free loadout and no hunt")
    if opts.shadow_arena and (opts.atrium or opts.boss not in ("charlie_boss", "abomination")
                                or any(s in ("mixed", "dusk") for s in opts.scene)):
        parser.error("--shadow-arena needs charlie_boss or abomination and a night-compatible scene")
    if opts.pillar and not opts.garden:
        parser.error("--pillar requires --garden")
    if opts.garden and (opts.boss != "minotaur" or opts.atrium or opts.shadow_arena
                        or any(scene in ("dusk", "mixed") for scene in opts.scene)):
        parser.error("--garden requires --boss minotaur and a night-compatible scene")
    if opts.replay_atrium and not opts.shadow_arena and not opts.garden and not opts.prison and not opts.cap and not (opts.fossils and opts.boss == "stalker"):
        opts.atrium = True
    if opts.atrium and (opts.boss != "fuelweaver" or any(scene in ("dusk", "mixed") for scene in opts.scene)):
        parser.error("--atrium requires --boss fuelweaver and a night-compatible scene")
    food = {}
    for pair in opts.food:
        if not re.fullmatch(r"[a-z][a-z0-9_]*=[1-9][0-9]*", pair):
            parser.error("expected prefab=count")
        name, n = pair.split("=")
        food[name] = int(n)
    if opts.antlion_darts or opts.varg_darts or opts.wag_darts or opts.darts:
        parser.error("blow darts are disabled for every boss")
    manual=[*(opts.worn or []),*(opts.kit or []),*(opts.books or []),*food]
    if opts.bombs or forbidden(manual) or "houndstooth_blowpipe" in manual:
        parser.error("excluded combat supplies. Use the recorded Queen or Abomination kit for restricted ranged weapons")
    if opts.wag_bundle:
        parser.error("the retired arena bundle used Brightshade Bombs. Use --wag-build --wag-chain")
    # The generic catalog kit contains no core, bombs or blink staff.
    # An explicit gear override still permits understocked controls.
    if (opts.wag_arena and not opts.worn and not opts.kit and not food
            and opts.books is None and opts.darts is None and opts.bombs is None):
        opts.recorded_kit = True
    loadouts = {}
    if opts.recorded_kit:
        if opts.worn or opts.kit or food or opts.books is not None or opts.darts is not None or opts.bombs is not None:
            parser.error("--recorded-kit already specifies worn equipment, kit, ammunition, food and books")
        loadouts = json.loads((PROJECT/"playtest/fixtures/boss_loadouts.json").read_text())
        if opts.moon_device:
            loadouts["champion"] = loadouts["champion"]["device"]
        if opts.wag_build and opts.wag_chain:
            # This clear used one roller, five flyers and an occupied backpack.
            loadouts[opts.boss] = loadouts[opts.boss]["assembled_chain"]
        if opts.boss not in loadouts and opts.boss != "all":
            parser.error(f"no recorded winning kit for {opts.boss}")
    errors = 0
    if opts.results and not opts.dry_run:
        opts.results.parent.mkdir(parents=True, exist_ok=True)
    for key in (loadouts or CASES) if opts.boss == "all" else [opts.boss]:
        insert = opts.insert if opts.insert is not None else (60 if key in SPECIAL or opts.shadow_chain else -1)
        for scene in opts.scene:
            settings = dict(config(key, scene), trials=1, limit=opts.limit, timescale=opts.timescale,
                            insert=insert, trace=opts.trace, startStage=opts.start_stage)
            if opts.field_season:
                settings.update(SCENES[opts.field_season], fieldSeason=opts.field_season)
            if key in {"leif", "leif_sparse", "lordfruitfly", "antlion", "deerclops", "spiderqueen", "bearger", "moose", "warg"}:
                settings["surfaceProof"] = True
            if key in {"mutatedwarg", "mutatedbearger", "mutateddeerclops"}:
                settings["mutantProof"] = True
            if opts.new_moon:
                settings.update(newMoon=True, phase="night")
            if opts.terrarium:
                settings["terrarium"] = True
                if opts.dawn_charge:
                    settings["dawnCharge"] = opts.dawn_charge
                if opts.shore:
                    settings["shore"] = True
                if opts.return_night:
                    settings["returnNight"] = True
            if opts.night_segs:
                settings.update(cycle=True, nightSegs=opts.night_segs)
            if opts.crop_spawn:
                settings["cropSpawn"] = True
            if opts.moose_nest:
                settings.update(mooseNest=True, nestCalls=5, activeMosslings=True, nestRod=True, spinProof=True)
            if opts.native_vitals:
                settings["nativeVitals"] = True
            if opts.hunt:
                settings["hunt"] = True
            if key == "fuelweaver":
                settings["checkLoot"] = True
            if opts.junkyard:
                settings.update(arena="junkyard", rifts=opts.rifts, prior="fixture")
                if opts.post_champion:
                    settings["postChampion"] = True
            if opts.watch_junk:
                settings["watchJunk"] = True
            if opts.ice_hole:
                settings.update(arena="ice_hole", iceTrade=opts.ice_trade)
                if not opts.recorded_kit and not (opts.worn or opts.kit or food or opts.books is not None or opts.darts is not None or opts.bombs is not None):
                    settings.update(worn=["armorruins","ruinshat","hambat"], kit=["oceanfishingrod","armorruins","ruinshat","orangestaff","orangestaff","minerhat"],
                                    food={"dragonpie":20,"vegstinger":10}, books=[])
            if opts.moon_device:
                settings.update(arena="moon_device", books=[])
                if opts.moon_hound:
                    settings["moonHound"] = True
                if not opts.recorded_kit and not (opts.worn or opts.kit or food or opts.books is not None or opts.darts is not None or opts.bombs is not None):
                    settings.update(worn=["armorruins","ruinshat","hambat"],
                                    kit=["nightsword","armorruins","armorruins","ruinshat","cane","minerhat","minerhat","goldenpickaxe"],
                                    food={"dragonpie":40,"frozenbananadaiquiri":40,"jellybean":28})
            if opts.reef:
                settings.update(arena="reef", books=[])
                if not opts.recorded_kit and not (opts.worn or opts.kit or food or opts.books is not None or opts.darts is not None or opts.bombs is not None):
                    settings.update(worn=["backpack","ruinshat","goldenpickaxe"],
                                    kit=["hermit_pearl"]+["greengem"]*8+["oar_driftwood","minerhat","panflute","ruinshat","ruinshat"]+["boatpatch"]*20,
                                    food={"dragonpie":16,"vegstinger":6,"wormlight":3}, books=[])
                    settings["kit"].append("hambat")
            if opts.shoal:
                settings.update(arena="shoal", leak=opts.leak, bobber="oceanfishingbobber_oval",
                                spinner="oceanfishinglure_spinner_"+("red" if settings["phase"]=="day" else "blue"))
                if settings.get("rain"):
                    settings["spinner"]="oceanfishinglure_hermit_rain"
                if not opts.recorded_kit and not (opts.worn or opts.kit or food or opts.books is not None or opts.darts is not None or opts.bombs is not None):
                    settings.update(worn=["armorruins","ruinshat","hambat"], kit=["oceanfishingrod","oar_driftwood","boatpatch","boatpatch","boatpatch","armorruins","ruinshat","minerhat"],
                                    food={"dragonpie":16,"vegstinger":6}, books=[])
            if opts.wag_arena:
                settings.update(arena="wag_arena", wagBuild=opts.wag_build, wagChain=opts.wag_chain)
                if opts.wag_chain:
                    settings["members"] = ["wagboss_robot", "alterguardian_phase4_lunarrift"]
            if opts.vault_trial:
                settings.update(arena="vault_trial", phase="night", cycle=False, vaultKey=opts.vault_key)
            if opts.bat_cave:
                settings.update(arena="bat_cave", phase="night", cavePhase="day" if opts.bat_day else "night", cycle=False)
            if opts.rock_herd:
                settings.update(arena="rock_herd", phase="night", cycle=False)
            if opts.worm_wave:
                settings.update(arena="worm_wave", phase="night", cycle=False)
            if opts.cap_chest:
                settings["capChest"] = True
            if opts.prison or opts.cap:
                settings.update(arena="cap" if opts.cap else "prison", phase="night", cycle=False)
                if opts.replay_atrium:
                    settings["replay"] = str(opts.replay_atrium.resolve())
            if opts.hive:
                settings.update(hive=True, arena="giant_hive")
            if opts.lava_field:
                settings.update(lavaField=True, arena="lava_field")
            if opts.fossils:
                settings.update(fossils=True, phase="night")
                if key == "stalker":
                    settings.update(arena="cave_fossil", cycle=False)
                    if opts.replay_atrium:
                        settings["replay"] = str(opts.replay_atrium.resolve())
                elif not opts.night_segs:
                    settings.update(cycle=True, nightSegs=4)
            if opts.stash:
                settings["stash"] = True
            if opts.garden:
                settings.update(arena="garden", phase="night")
                if opts.pillar:
                    settings["pillar"] = True
                if opts.replay_atrium:
                    settings["replay"] = str(opts.replay_atrium.resolve())
            if opts.atrium or opts.shadow_arena:
                settings.update(arena="shadow_arena" if opts.shadow_arena else "atrium", phase="night")
                if opts.shadow_arena:
                    # Map:CanPointHaveRain excludes the arena.
                    settings.update(rain=False, checkFinale=key=="abomination" or opts.shadow_chain)
                    if key=="charlie_boss":
                        settings.update(checkQueen=True, shadowChain=opts.shadow_chain)
                        if opts.shadow_chain:
                            settings["members"] = ["charlie_boss", "shrouden"]
                if opts.replay_atrium:
                    settings["replay"] = str(opts.replay_atrium.resolve())
            if opts.recorded_kit:
                for field in ("food", "kit", "books"):
                    settings[field] = loadouts[key][field].copy()
            worn = loadouts[key].get("worn") if opts.recorded_kit else opts.worn
            if worn:
                settings["worn"] = worn
            if opts.recorded_kit and loadouts[key].get("pipeTeeth"):
                settings["pipeTeeth"]=loadouts[key]["pipeTeeth"]
            if opts.queen_pipe_probe:
                settings["kit"].remove("voidcloth_boomerang")
            if food:
                settings["food"] = food
            if opts.books is not None:
                settings["books"] = opts.books
            if opts.kit:
                settings["kit"] = opts.kit
            if opts.varg_blink:
                settings["kit"] = [*settings["kit"], "orangestaff"]
            if opts.field_light:
                settings["kit"] = ["minerhat" if k == "lantern" else k for k in settings["kit"]]
                if key == "warg" and "minerhat" not in settings["kit"] + settings["worn"]:
                    settings["kit"].append("minerhat")
            if opts.wag_glow:
                settings["kit"] = [name for name in settings["kit"] if name != "cane"]
                settings["food"] = {**settings["food"], "wormlight": 8}
            if opts.wag_build and opts.wag_chain and opts.recorded_kit:
                settings["food"][("frozenbananadaiquiri" if settings["season"]=="summer" else "firenettles_dried")] = 10
            if opts.wag_guard:
                settings["wagGuard"] = opts.wag_guard
                if opts.wag_delay is not None:
                    settings["wagDelay"] = opts.wag_delay
            if opts.wag_staves:
                settings["kit"] = ["orangestaff" if name == "cane" else name for name in settings["kit"]]
            if opts.deer_warmth or opts.varg_warmth:
                settings["food"] = {**settings["food"], "firenettles_dried": 4}
            if opts.pair:
                if key != "leif":
                    parser.error("--pair requires --boss leif")
                settings["members"] = ["leif", "leif_sparse"]
            if opts.torches:
                if key != "mutateddeerclops":
                    parser.error("--torches is for the Crystal Deerclops")
                settings["kit"] = [*settings["kit"], *["torch"] * opts.torches]
            if opts.fire_staff:
                settings["kit"] = [*settings["kit"], "firestaff"]
            if opts.bear_cakes:
                settings["bearCakes"] = True
                settings["food"] = {**settings["food"], "shroomcake": 10, "firenettles_dried": 4}
            if opts.atrium_ritual:
                settings["atriumRitual"] = True
                settings.setdefault("worn", ["lunarplanthat", "armorruins", "sword_lunarplant"])
                settings.setdefault("kit", ["sword_lunarplant","armorruins","lunarplanthat","cane"])
                settings.setdefault("books", [])
                if not food:
                    settings["food"] = {"dragonpie":40,"leafymeatsouffle":40,"green_cap":40,"firenettles_dried":10}
                if any(k.endswith("amulet") or k in {"atrium_key","fossil_piece","shadowheart","shadowheart_infused",
                        "skeletonhat","armorskeleton","thurible"} for k in settings["kit"]+settings["worn"]+settings["books"]+list(settings["food"])):
                    parser.error("--atrium-ritual supplies its own materials and forbids amulets and rewards")
                settings["kit"] += ["atrium_key","shadowheart"]+["fossil_piece"]*8
            if opts.moon_device:
                settings["kit"] = settings.get("kit", []) + ["moonstorm_static_item"] + ["moonglass_charged"]*20 + ["moonrockseed"]
            if opts.cap_pack:
                if settings.get("adds"):
                    settings["capGuard"] = True
                settings.update(capPack=True, worn=["krampus_sack","lunarplanthat","sword_lunarplant"])
                settings["food"]["firenettles_dried"] = 10
            if key == "alterguardian_phase1_lunarrift":
                settings["cageProof"] = True
            if opts.revenant_site:
                if settings["phase"] == "night":
                    settings["noSiteLamp"] = True
                settings.update(arena="revenant_site", revenantSite=True, books=[],
                                worn=["armor_lunarplant","lunarplanthat","hambat"],
                                food={"perogies":20,"firenettles_dried":10,"frozenbananadaiquiri":10})
                settings["kit"] = ["cane","nightsword","minerhat","armor_lunarplant","lunarplanthat",
                                   "gestalt_cage","gestalt_cage_filled1"] + ["gestalt_cage_filled2"]*5
            if opts.wag_build and not opts.wag_chain and opts.recorded_kit:
                cages = ["gestalt_cage_filled1", "gestalt_cage_filled2"] * 3 + ["gestalt_cage_filled3"]
                settings["kit"] = cages + ["armor_voidcloth"] + settings["kit"]
                settings["worn"] = ["backpack" if i == "armor_voidcloth" else i for i in settings["worn"]]
            if opts.raise_stalker:
                settings["raiseStalker"] = True
                kit = list(settings.get("kit", []))
                if "shadowheart_infused" in kit or "fossil_piece" in kit:
                    parser.error("--raise-stalker already supplies the infused heart and eight fossils")
                settings["kit"] = kit + ["shadowheart_infused"] + ["fossil_piece"] * 8
            if opts.guide_box:
                settings["guideBox"]=True
                if opts.hunt_box:
                    settings["huntBox"]=True
                if settings.get("cycle"):
                    settings["resumeBox"]=True
                    if key=="twins" or opts.hunt_box:
                        settings["duskRecall"]=True
                if settings["season"]=="winter":
                    settings["food"]={**settings["food"],"firenettles_dried":6 if opts.hunt_box else 4}
                elif opts.hunt_box and settings["season"]=="summer":
                    settings["food"]={**settings["food"],"frozenbananadaiquiri":6}
                if key=="twins":
                    settings["kit"]+=["nightmarefuel","armorruins","armorruins"]+["lunarplant_kit"]*4
                    settings["food"]={**settings["food"],"jellybean":6}
            if key=="antlion" and opts.field_light:
                settings["food"]={**settings["food"], "frozenbananadaiquiri":4}
            if opts.antlion_tribute:
                if settings["phase"] in {"night","dusk"}:
                    settings["food"]["wormlight"]=4
                settings.update(antTribute=True, hunt=True, worn=["deserthat"])
                settings["kit"] += ["heatrock", "heatrock"]
            if opts.cap:
                settings["directCombat"]=True
            supplies = [*settings.get("kit", []), *settings.get("food", {}),
                        *settings.get("worn", []), *settings.get("books", [])]
            if settings.get("bombs") or settings.get("darts") or forbidden(supplies, queen=key=="charlie_boss" and opts.recorded_kit, crystal=key=="mutateddeerclops" and opts.fire_staff):
                parser.error("excluded item in combat loadout")
            if "houndstooth_blowpipe" in supplies or settings.get("pipeTeeth"):
                if (key not in {"abomination","charlie_boss"} or supplies.count("houndstooth_blowpipe")!=1
                        or "houndstooth_blowpipe" not in settings["kit"]
                        or not 1 <= settings.get("pipeTeeth",0) <= 40):
                    parser.error("only the Queen or Abomination kit can carry a loaded blowpipe")
            for _ in range(opts.trials):
                if opts.dry_run:
                    print(json.dumps(settings))
                    continue
                root = Path(tempfile.mkdtemp(prefix="wicker-champion-"))
                revision = code_id()
                try:
                    receipt = trial(opts, settings, root)
                except (RuntimeError, OSError, ValueError) as exc:
                    errors += 1
                    receipt = dict(log=str(root/"server.log"), settings=settings,
                                   result=dict(outcome="error"), error=str(exc))
                    # Preserve the world identity even if a native component
                    # failed between phases before TRIAL could be emitted.
                    log = Path(receipt["log"])
                    if log.is_file():
                        world = re.search(r"World generated on build (\d+).*?using seed: (-?\d+)",
                                          log.read_text(errors="replace"))
                        if world:
                            receipt.update(build=world[1], seed=world[2])
                    print(f"{key}/{scene}: {exc}", file=sys.stderr)
                receipt["revision"] = revision
                receipt["changed_during_trial"] = revision != code_id()
                if opts.results:
                    with opts.results.open("a") as f:
                        f.write(json.dumps(receipt) + "\n")

    if errors:
        raise SystemExit(f"{errors} trial(s) failed to produce a combat result")


if __name__ == "__main__":
    main()
