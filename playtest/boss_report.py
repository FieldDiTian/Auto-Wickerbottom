"""Summarize champion_world.py JSONL receipts without pooling unlike trials."""
from collections import Counter, defaultdict
import hashlib
import json
import re
from pathlib import Path
import argparse
import math


def damage_sources(rows):
    """Sum rounded HP losses, keeping source state distinct from weapon and hit count."""
    hp, affected = Counter(), Counter()
    measured = 0
    for row in rows:
        raw = row["result"].get("lost_by")
        if not isinstance(raw, str):
            continue
        losses = Counter()
        for part in raw.split(",") if raw else ():
            label, _, amount = part.rpartition(":")
            if not label or not amount.isdecimal():
                break
            losses[label.split("/", 1)[0]] += int(amount)
        else:
            measured += 1
            hp.update(losses)
            affected.update(losses.keys())
    return dict(measured=measured, sources={source: dict(hp=total, trials=affected[source])
                                            for source, total in hp.items()})


def observations(rows):
    """Observed ranges with their own denominators, including failed fights."""
    spans = {}
    for field in ("time", "kill_time", "queen_time", "lowest", "hp_lost", "food_used", "temp_min", "temp_max",
                  "ponds", "lavae", "lavae_ended", "lava_ice", "lava_frozen", "enrages", "flute_plays", "fly_sleeps",
                  "pillars_mined", "leeches", "slams", "shattered", "stone", "horrorfuel",
                  "war_trades", "war_placed", "war_legs",
                  "moon_deaths", "moon_count", "moon_items", "moon_pieces",
                  "reef_trades", "reef_rows", "reef_hull", "reef_walls",
                  "sea_rows", "sea_hooks", "sea_hull",
                  "ice_casts", "ice_fish", "ice_count", "ice_start", "ice_end",
                  "tower_blasts", "tower_hits", "tower_charges", "tower_owned", "tower_sockets",
                  "bat_clones", "bat_hits", "bat_attached", "bat_removed", "bat_stuns",
                  "rock_mines", "rock_open", "rock_stuns", "rock_hits", "rock_dashes",
                  "worm_redirects", "cap_visits", "cap_fetched", "cap_tree_stock", "cap_flutes",
                  "cap_trees", "cap_clear", "cap_clouds", "cap_skins", "cap_blasts", "cap_burn",
                  "cap_powder_left", "cap_bombs_left", "cap_kits_left", "cap_pies_left", "cap_bandages_left", "cap_light_left",
                  "hive_hammers", "guards", "guard_kills", "guard_sleeps", "focuses", "screeches", "honey_trails", "hive_jelly",
                  "fossil_repairs", "fossil_drops",
                  "fire_circles", "ice_circles", "krampus", "bundles",
                  "pillar_hits", "guardian_rams", "guardian_stuns", "guardian_leaps", "guardian_misses",
                  "terrarium_spawn", "eye_transform", "mouth_charges", "mini_hits", "eye_depart_hp",
                  "eye_return", "eye_return_hp", "cover_entries", "cover_recoveries", "beam_count", "beam_sanity_min", "beam_no_charge",
                  "beam_low_sanity", "last_beam_charges", "last_beam_drinks", "temp_meals", "dart_shots",
                  "pipe_shots", "pipe_hits", "boomerang_shots", "bomb_shots", "bomb_hits", "own_stomps", "staff_shots", "woven",
                  "consumed", "woven_hits", "boss_healed", "carry_charges", "carry_bombs", "carry_pies",
                  "carry_drinks", "carry_salads", "last_beam_salads", "carry_berries", "carry_kits", "carry_sword", "carry_head", "carry_body"):
        values = []
        for row in rows:
            try:
                value = float(row["result"].get(field))
            except (ValueError, TypeError):
                continue
            if math.isfinite(value):
                values.append(value)
        if values:
            spans[field] = dict(n=len(values), min=min(values), max=max(values))
    return spans


def positive_measurement(result, field):
    try:
        value = float(result[field])
    except (KeyError, ValueError, TypeError):
        return False
    return math.isfinite(value) and value > 0


def guard_timing(settings, result):
    delay = settings.get("wagDelay")
    if delay is None:
        return "war_delay" not in result
    return (bool(settings.get("wagGuard")) and isinstance(delay, int) and delay > 0
            and positive_measurement(result, "war_delay")
            and delay - .02 <= float(result["war_delay"]) <= delay + .1)


def robot_checkpoint(settings, result):
    roster = ["wagboss_robot"]
    if settings.get("wagChain"):
        roster.append("alterguardian_phase4_lunarrift")
    return (settings.get("boss") == result.get("boss") == result.get("commit") == "wagboss_robot"
            and settings.get("arena") == result.get("arena") == "wag_arena"
            and settings.get("members") == roster and result.get("required") == str(len(roster))
            and result.get("defeated") in ("1", "2") and result.get("war_legs") == "3"
            and all(result.get(k) == "true" for k in (
                "war_core", "war_perimeter", "war_lever", "war_full", "war_inside",
                "war_kill", "war_successor", "loot_confirmed")))


def confirmed_atrium(settings, result):
    if (settings.get("boss") != "fuelweaver" or settings.get("members") != ["stalker_atrium"]
            or settings.get("arena") != "atrium" or settings.get("phase") != "night"
            or not settings.get("checkLoot")):
        return False
    if any(result.get(k) != ",".join(settings.get(k, [])) for k in ("worn", "kit", "books")):
        return False
    kit = settings.get("kit", [])
    if any(kit.count(k) != n for k, n in (("atrium_key", 1), ("shadowheart", 1), ("fossil_piece", 8))):
        return False
    other = settings.get("worn", []) + settings.get("books", []) + list(settings.get("food", {}))
    if any(k in other for k in ("atrium_key", "shadowheart", "fossil_piece")):
        return False
    if any(k.endswith("amulet") or k in {"thurible", "armorskeleton", "skeletonhat", "shadowheart_infused"}
           for k in kit + other):
        return False
    expected = dict.fromkeys(("native_atrium", "gate_socket", "fossil_deploy", "fossil_heart", "resurrect",
                             "stalker_last_hit", "gate_solo", "loot_confirmed", "mission_kill"), "true")
    expected.update(fossil_repairs="7", gate_amulet="false", gate_owned="3",
                    commit="ancient_fuelweaver", commit_end="victory")
    return all(result.get(k) == value for k, value in expected.items())


def summarize(records):
    groups = defaultdict(list)
    for row in records:
        settings, result = row["settings"], row["result"]
        # Include the actual loadout even when the default was used.
        spec = [row.get("build"), row.get("revision"), settings,
                result.get("kit"), result.get("books"), result.get("worn")]
        fingerprint = hashlib.sha256(json.dumps(spec, sort_keys=True).encode()).hexdigest()
        groups[settings["boss"], settings.get("scene", "baseline"), fingerprint].append(row)
    for (boss, scene, fingerprint), rows in sorted(groups.items()):
        seeds = set()
        counts = Counter()
        orders = Counter()
        chain = Counter()
        war = Counter()
        wins = []
        for row in rows:
            result = row["result"]
            settings = row["settings"]
            seed = row.get("seed")
            outcome = result.get("outcome", "error")
            if settings.get("dawnCharge") and outcome == "win":
                outcome = "drill"
            expected = str(len(settings.get("members") or [boss]))
            # required counts the original roster. Splits are generated in
            # combat, so every extra peer also needs a separate death.
            deaths = expected
            if boss == "bat_boss_shadow" and settings.get("arena") == "bat_cave":
                clones = result.get("bat_clones", "")
                deaths = str(1 + int(clones)) if isinstance(clones, str) and clones.isdecimal() else "invalid"
            if outcome == "win" and (settings.get("startStage", 1) != 1 or
                                      result.get("start_stage", "1") != "1"):
                outcome = "stage_clear"
            if outcome == "win" and (result.get("boss") != boss or result.get("scene") != scene or
                                      result.get("defeated") != deaths or result.get("required") != expected or
                                      boss == "champion" and result.get("phase") != "3"):
                outcome = "incomplete"
            if outcome == "win" and (any(settings.get(k) and settings[k] != result.get(field)
                                         for k, field in (("season", "season"), ("phase", "phase_start"),
                                                          ("arena", "arena"))) or
                                     settings.get("arena") == "atrium" and result.get("native_atrium") != "true" or
                                     settings.get("arena") == "shadow_arena" and result.get("native_room") != "true" or
                                     settings.get("rain") and result.get("precipitation") != "true" or
                                     settings.get("adds") and result.get("adds") != "true"):
                outcome = "invalid_environment"
            if outcome == "win" and (
                    settings.get("worn") and result.get("worn") != ",".join(settings["worn"]) or
                    not settings.get("bombs") and result.get("bombs","0")!="0" or
                    any(settings.get(key) and result.get(key) != str(settings[key]) for key in ("bombs", "darts"))):
                outcome = "invalid_loadout"
            if outcome == "win" and settings.get("shore") and result.get("shore_sample") not in ("12", "14", "16"):
                outcome = "invalid_environment"
            if outcome == "win" and settings.get("watchJunk") and row.get("junk_ready") is not True:
                outcome = "unconfirmed_junk_unlock"
            if outcome == "win" and settings.get("capChest") and (
                    settings.get("arena") != "cap" or result.get("cap_store") != "true"
                    or result.get("cap_balanced") != "true" or not positive_measurement(result,"cap_visits")):
                outcome = "unverified_supply"
            if outcome == "win" and settings.get("cageProof"):
                if (boss != "alterguardian_phase1_lunarrift" or result.get("core_full") != "true"
                        or result.get("core_other") != "false" or result.get("core_victory") != "true"
                        or any(not re.fullmatch(r"[1-9]\d*",str(result.get(k,""))) for k in ("core_empty","core_new","core_hits"))
                        or result["core_new"] == result["core_empty"] or result.get("core_pick") != result["core_new"]):
                    outcome = "missing_cage"
                elif settings.get("revenantSite") and (settings.get("arena") != "revenant_site"
                        or result.get("commit") != "lunar_revenant" or result.get("commit_end") != "victory"
                        or "gestalt_cage_filled3" in settings.get("kit", [])
                        or result.get("war_mission") != "celestial_C098" or result.get("war_perimeter") != "true"
                        or result.get("war_trades") != "7" or result.get("war_placed") != "7"
                        or result.get("core_give") != result["core_new"] or result.get("core_installed") != "true"):
                    outcome = "missing_installation"
            if outcome == "win" and settings.get("surfaceProof") and (
                    result.get("surface_full") != "true" or result.get("surface_fatal") != "true"
                    or result.get("surface_other") != "0"
                    or not re.fullmatch(r"[1-9]\d*", str(result.get("surface_hits", "")))):
                outcome = "unverified_surface"
            if outcome == "win" and settings.get("antTribute") and (
                    result.get("season") != "summer" or result.get("ant_tribute") != "true"):
                outcome = "unverified_tribute"
            if outcome == "win" and settings.get("cropSpawn") and (
                    result.get("crop_spawn") != "true" or result.get("crop_fruit") != "true"):
                outcome = "unverified_crop"
            if outcome == "win" and settings.get("mooseNest") and (
                    result.get("nest_bound") != "true" or result.get("nest_kills") != "5"):
                outcome = "unverified_nest"
            if outcome == "win" and settings.get("mutantProof") and (
                    result.get("mutant_full") != "true" or result.get("mutant_fatal") != "true"
                    or result.get("mutant_other") != "0"
                    or not re.fullmatch(r"[1-9]\d*", str(result.get("mutant_hits", "")))):
                outcome = "unverified_mutant"
            if outcome == "win" and settings.get("arena") == "moon_device":
                kit = settings.get("kit", [])
                if (boss != "champion" or settings.get("members") != ["alterguardian_phase1"]
                        or result.get("commit") != "celestial_champion" or result.get("commit_end") != "victory"
                        or any(kit.count(k) != n for k,n in (("moonrockseed",1),("moonglass_charged",20),("moonstorm_static_item",1)))
                        or result.get("kit") != ",".join(kit)
                        or any(k in kit + settings.get("worn", []) + list(settings.get("food", {}))
                               for k in ("alterguardianhat","alterguardianhatshard","chesspiece_guardianphase3_sketch"))
                        or (settings.get("moonHound") and result.get("moon_hound") != "true")
                        or any(result.get(k) != "true" for k in ("moon_paid","moon_built","moon_solo","moon_event","moon_mined"))
                        or any(result.get(k) != n for k,n in (("moon_deaths","3"),("moon_count","1"),("moon_items","4"),("moon_pieces","6")))):
                    outcome = "incomplete_moon"
            if outcome == "win" and boss == "crabking":
                # A fix_pre update can add HP in the same frame as death.
                # Require both the lethal hit and the native death state.
                death = row.get("death_evidence", {})
                terminal = (result.get("reef_zero")=="true" and result.get("reef_death")=="true"
                            or "reef_zero" not in result and death.get("zero") is True and death.get("state")=="death"
                            and death.get("last_hp")==result.get("boss_hp"))
                if (settings.get("arena")!="reef" or result.get("arena")!="reef" or settings.get("members")!=["crabking"]
                        or result.get("commit")!="crabking" or result.get("commit_end")!="victory"
                        or result.get("reef_trades")!="9" or not terminal
                        or not positive_measurement(result,"reef_rows") or not positive_measurement(result,"reef_hull")
                        or any(result.get(k)!="true" for k in ("reef_native","reef_armed","reef_own","reef_pearl",
                                                               "reef_hoist","reef_stowed","reef_aboard"))
                        or result.get("reef_leaks")!="false"):
                    outcome="unconfirmed_reef"
            if outcome == "win" and boss == "malbatross":
                if (settings.get("arena")!="shoal" or settings.get("members")!=["malbatross"]
                        or result.get("commit")!="malbatross" or result.get("commit_end")!="victory"
                        or not positive_measurement(result,"sea_rows") or not positive_measurement(result,"sea_hull")
                        or any(result.get(k)!="true" for k in ("sea_native","sea_crossed","sea_own","sea_bill","sea_aboard"))
                        or result.get("sea_leaks")!="false" or settings.get("leak") and result.get("sea_patched")!="true"):
                    outcome="unconfirmed_shoal"
            if outcome == "win" and boss == "sharkboi":
                if (settings.get("arena") != "ice_hole" or settings.get("members") != ["sharkboi"]
                        or result.get("commit") != "sharkboi" or result.get("commit_end") != "victory"
                        or result.get("boss_hp") != "1" or result.get("ice_fish") != "3" or result.get("ice_count") != "3"
                        or not str(result.get("ice_casts","")).isdecimal() or int(result["ice_casts"]) < 3
                        or any(result.get(k) != "true" for k in ("ice_spawn","ice_fight","ice_solo","ice_surrender","ice_trader"))):
                    outcome = "unconfirmed_frostjaw"
                elif settings.get("iceTrade") and (result.get("ice_trade") != "true" or result.get("ice_boot") != "true"):
                    outcome = "unconfirmed_exchange"
            if outcome == "win" and boss == "wagboss_robot":
                extra = settings.get("wagExtraStaff")
                staves = 5 if extra else 4
                ammo = (160 if extra else 180) if settings.get("wagWrap") else 140
                if not robot_checkpoint(settings, result):
                    outcome = "unconfirmed_robot"
                elif settings.get("wagGuard") and (not settings.get("adds") or settings.get("wagGuard") not in ("robot", "scion")
                        or result.get("war_guard") != settings["wagGuard"]):
                    outcome = "unconfirmed_guard"
                elif extra and not (settings.get("wagWrap") and (settings.get("wagDarts") or settings.get("wagClimate"))):
                    outcome = "invalid_loadout"
                elif not guard_timing(settings, result):
                    outcome = "unconfirmed_guard"
                elif settings.get("wagDarts") and (
                        not settings.get("wagGuard") or not settings.get("wagWrap") or settings.get("wagClimate")
                        or settings.get("kit", []).count("orangestaff") != staves or settings.get("darts") != 2
                        or result.get("dart_shots") != "2" or result.get("war_darts") != "2"
                        or not str(result.get("war_last_casts", "")).isdecimal()
                        or int(result["war_last_casts"]) > staves * 20 or result.get("war_empty") not in ("true","false")):
                    outcome = "unconfirmed_darts"
                elif settings.get("wagClimate") and (not settings.get("wagWrap")
                        or settings["wagClimate"] != ("frozenbananadaiquiri" if settings.get("season") == "summer" else "mitegland")
                        or settings.get("season") not in ("winter", "summer")
                        or settings.get("kit", []).count("orangestaff") != staves
                        or settings.get("food", {}).get(settings["wagClimate"]) != 20
                        or not str(result.get("war_doses", "")).isdecimal()
                        or not 0 < int(result["war_doses"]) <= settings["food"].get(settings["wagClimate"], 0)
                        or result.get("war_thermal") != result.get("war_doses")
                        or not str(result.get("war_last_casts", "")).isdecimal()
                        or int(result["war_last_casts"]) > staves * 20 or result.get("war_empty") not in ("true","false")):
                    outcome = "unverified_climate"
                elif settings.get("wagBundle") and (
                        result.get("war_packed_casts") != "40" or result.get("war_packed_bombs") != "40"
                        or settings.get("wagWrap") and result.get("war_sealed") != "4"
                        or settings.get("bombs") != ammo
                        or not str(result.get("bomb_shots", "")).isdecimal()
                        or int(result["bomb_shots"]) > (ammo if settings.get("wagWrap") else 180)):
                    outcome = "unverified_reserve"
                elif settings.get("wagBuild") and (result.get("war_trades") != "7" or result.get("war_placed") != "7"
                        or result.get("war_mission") != "celestial_C101"):
                    outcome = "unconfirmed_construction"
                elif settings.get("wagChain") and (result.get("war_unlock") != "true"
                        or result.get("war_scion") != "true" or result.get("war_rewards") != "true"
                        or result.get("war_world") != "true" or result.get("commit_end") != "victory"):
                    outcome = "unconfirmed_unlock"
            if outcome == "win" and boss == "towers":
                if (settings.get("arena") != "vault_trial" or settings.get("members") != ["vault_pillar_guard"] * 4
                        or result.get("commit") != "towers" or result.get("commit_end") != "victory"
                        or result.get("tower_charges") != "4" or result.get("tower_owned") != "5"
                        or not positive_measurement(result, "tower_hits")
                        or result.get("tower_counter") != "true" and result.get("tower_blasts") != "4"
                        or any(result.get(k) != "true" for k in ("tower_fatal", "loot_confirmed"))):
                    outcome = "unconfirmed_towers"
                elif settings.get("vaultKey") and (result.get("tower_sockets") != "4" or result.get("vault_key") != "true"):
                    outcome = "unconfirmed_key"
            if outcome == "win" and boss in ("bat_boss", "bat_boss_shadow"):
                shadow = boss == "bat_boss_shadow"
                if (settings.get("arena") != "bat_cave" or result.get("commit") != boss
                        or settings.get("cavePhase") != result.get("cave_phase")
                        or result.get("commit_end") != "victory"
                        or result.get("bat_converted") != str(shadow).lower()
                        or not positive_measurement(result, "bat_hits")
                        or not str(result.get("bat_attached")).isdecimal()
                        or result.get("bat_attached") != result.get("bat_removed")
                        or not shadow and result.get("bat_clones") != "0"
                        or any(result.get(k) != "true" for k in ("bat_den", "bat_full",
                               "bat_counter", "bat_fatal", "bat_owned", "loot_confirmed"))):
                    outcome = "unconfirmed_bat"
                elif settings.get("raiseStalker") and (not shadow or result.get("fossil_repairs") != "7"
                        or settings.get("kit", []).count("fossil_piece") != 8
                        or settings.get("kit", []).count("shadowheart_infused") != 1
                        or any(result.get(k) != "true" for k in ("bat_raised", "bat_led",
                               "fossil_deploy", "fossil_heart", "resurrect"))):
                    outcome = "unconfirmed_ritual"
            if outcome == "win" and boss in ("rocky_boss", "rocky_boss_shadow"):
                shadow = boss == "rocky_boss_shadow"
                if (settings.get("arena") != "rock_herd" or result.get("commit") != boss
                        or result.get("commit_end") != "victory"
                        or result.get("rock_converted") != str(shadow).lower()
                        or not positive_measurement(result, "rock_hits")
                        or any(result.get(k) != "true" for k in ("rock_herd", "rock_full",
                               "rock_counter", "rock_fatal", "rock_owned", "loot_confirmed"))):
                    outcome = "unconfirmed_rock"
                elif settings.get("raiseStalker") and (not shadow or result.get("fossil_repairs") != "7"
                        or settings.get("kit", []).count("fossil_piece") != 8
                        or settings.get("kit", []).count("shadowheart_infused") != 1
                        or any(result.get(k) != "true" for k in ("rock_assembled", "rock_led",
                               "fossil_deploy", "fossil_heart", "resurrect"))):
                    outcome = "unconfirmed_ritual"
            if outcome == "win" and boss in ("worm_boss", "worm_boss_shadow"):
                shadow = boss == "worm_boss_shadow"
                if (settings.get("arena") != "worm_wave" or result.get("commit") != boss
                        or result.get("commit_end") != "victory"
                        or result.get("worm_converted") != str(shadow).lower()
                        or not positive_measurement(result, "worm_redirects")
                        or any(result.get(k) != "true" for k in ("worm_wave", "worm_full",
                               "worm_fatal", "worm_owned", "loot_confirmed"))):
                    outcome = "unconfirmed_worm"
            if outcome == "win" and settings.get("arena") == "cap":
                dark = boss == "toadstool_dark"
                if (boss not in ("toadstool", "toadstool_dark") or result.get("commit") != boss
                        or result.get("commit_end") != "victory" or result.get("cap_dark") != str(dark).lower()
                        or result.get("cap_skins") != ("2" if dark else "1")
                        or any(result.get(k) != "true" for k in ("cap_chopped", "cap_emerged", "cap_counter",
                               "cap_kill", "cap_timer", "cap_owned", "loot_confirmed"))):
                    outcome = "unconfirmed_toad"
                elif settings.get("directCombat") and (not positive_measurement(result,"cap_hits")
                        or settings.get("capPack") and result.get("cap_pack")!="true"
                        or any(result.get(k)!="0" for k in ("cap_blasts","cap_powder_left","cap_bombs_left"))):
                    outcome = "unconfirmed_toad"
                elif not settings.get("directCombat") and settings.get("capPack") and (
                        result.get("cap_pack") != "true" or result.get("cap_store") != "false"
                        or settings.get("food", {}).get("mitegland") != 10
                        or not re.fullmatch(r"(?:[0-9]|10)", str(result.get("cap_glands","")))
                        or not str(result.get("cap_ring","")).isdecimal()):
                    outcome = "unconfirmed_pack"
            if outcome == "win" and settings.get("arena") == "junkyard":
                prizes = ({"armorwagpunk_blueprint", "wagpunkhat_blueprint", "chestupgrade_stacksize_blueprint",
                           "wagpunkbits_kit_blueprint"} if settings.get("rifts") else {"wagpunkbits_kit"})
                cannon = settings.get("postChampion", False)
                if result.get("heap_cannon", "false") != str(cannon).lower():
                    outcome = "invalid_environment"
                elif (boss != "daywalker2" or settings.get("prior") != "fixture" or result.get("commit") != boss
                        or result.get("commit_end") != "victory" or result.get("heap_picks") != "3"
                        or result.get("scrap_bits") not in ("4", "5") or result.get("scrap_prize") not in prizes
                        or any(result.get(k) != "true" for k in
                               ("uncovered", "scrap_counter", "scrap_owned", "scrap_surrender", "loot_confirmed"))):
                    outcome = "unconfirmed_scrap"
            if outcome == "win" and settings.get("arena") == "prison":
                def valid_int(field, lo, hi):
                    raw = str(result.get(field, ""))
                    return raw.isdecimal() and lo <= int(raw) <= hi
                if result.get("prison_amulet") != "false":
                    outcome = "unverified_no_amulet"
                elif (boss != "daywalker" or result.get("commit") != boss or result.get("commit_end") != "victory"
                        or result.get("pillars_mined") != "3" or result.get("leeches") != "3"
                        or not valid_int("shattered", 2, 3) or not valid_int("horrorfuel", 4, 5)
                        or not valid_int("stone", 3*int(result["shattered"]), 4*int(result["shattered"]))
                        or not positive_measurement(result, "slams")
                        or any(result.get(k) != "true" for k in
                               ("chains_broken", "surrender", "prison_owned", "loot_confirmed"))):
                    outcome = "unconfirmed_prison"
            if outcome == "win" and settings.get("hive"):
                if (boss != "beequeen" or settings.get("arena") != "giant_hive"
                        or result.get("commit") != "beequeen" or result.get("commit_end") != "victory"
                        or result.get("guard_kills") != result.get("guards") or result.get("swarm_clear") != "true"
                        or result.get("resets") != "0" or result.get("boss_healed") != "0"
                        or any(not str(result.get(k, "")).isdecimal() or int(result[k]) < minimum
                               for k, minimum in (("hive_hammers", 1), ("guards", 4), ("hive_jelly", 6)))
                        or any(result.get(k) != "true" for k in
                               ("hive_summon", "hive_last_hit", "hive_owned", "loot_confirmed"))):
                    outcome = "unconfirmed_hive"
            if outcome == "win" and settings.get("lavaField"):
                def positive_count(field, minimum):
                    value = str(result.get(field, ""))
                    return value.isdecimal() and int(value) >= minimum
                if (boss != "dragonfly" or settings.get("arena") != "lava_field"
                        or result.get("commit") != "dragonfly" or result.get("commit_end") != "victory"
                        or result.get("resets") != "0" or result.get("boss_healed") != "0"
                        or not positive_count("ponds", 1) or not positive_count("lavae", 15)
                        or result.get("lavae_ended") != result.get("lavae")
                        or any(result.get(k) != "true" for k in ("lava_engaged", "lava_attack",
                            "fly_last_hit", "fly_recovered", "loot_confirmed"))):
                    outcome = "unconfirmed_dragonfly"
            if outcome == "win" and settings.get("fossils") and (
                    boss not in ("stalker", "stalker_forest") or result.get("phase_start") != "night"
                    or result.get("commit") != boss or result.get("commit_end") != "victory"
                    or result.get("fossil_repairs") != "7" or result.get("fossil_drops") != "8"
                    or boss == "stalker" and (settings.get("arena") != "cave_fossil"
                        or result.get("cave_fossil") != "true" or result.get("stalker_attack") != "true")
                    or boss == "stalker_forest" and (settings.get("arena") != "surface"
                        or result.get("cave_fossil") != "false" or result.get("stalker_attack") != "false")
                    or any(result.get(k) != "true" for k in ("fossil_deploy", "fossil_heart", "resurrect",
                        "stalker_last_hit", "night_kill", "fossil_recovered", "heart_picked", "loot_confirmed"))):
                outcome = "unconfirmed_fossils"
            if outcome == "win" and settings.get("stash") and (
                    boss != "klaus" or result.get("bundles") not in ("4", "6")
                    or result.get("commit") != "klaus" or result.get("commit_end") != "victory"
                    or any(result.get(k) != "true" for k in ("sack_summon", "klaus_first", "klaus_second",
                                                            "deer_safe", "sack_key", "sack_open", "loot_confirmed"))):
                outcome = "unconfirmed_stash"
            if outcome == "win" and settings.get("arena") == "garden" and (
                    boss != "minotaur" or result.get("garden_pillars") != "4"
                    or result.get("phase_start") != "night" or result.get("commit") != "minotaur"
                    or result.get("commit_end") != "victory" or any(result.get(k) != "true" for k in
                        ("guardian_awake", "guardian_fought", "guardian_hit", "guardian_horn", "guardian_chest", "guardian_key", "loot_confirmed"))):
                outcome = "unconfirmed_guardian"
            if outcome == "win" and settings.get("pillar") and (
                    settings.get("arena") != "garden" or not positive_measurement(result, "pillar_hits")
                    or not positive_measurement(result, "guardian_stuns") or result.get("pillar_stun") != "true"
                    or result.get("mission_kill") != "true"):
                outcome = "unconfirmed_pillar"
            if outcome == "win" and settings.get("newMoon") and (
                    boss != "chess" or expected != "3" or result.get("phase_start") != "night"
                    or result.get("chess_order") != "shadow_knight:1,shadow_bishop:2,shadow_rook:3"
                    or result.get("commit") != "chess" or result.get("commit_end") != "victory"
                    or any(result.get(k) != "true" for k in ("new_moon", "hammered", "heart_picked", "loot_confirmed"))):
                outcome = "unconfirmed_chess"
            if outcome == "win" and settings.get("guideBox") and (
                    not settings.get("terrarium") or settings.get("huntBox") and result.get("box_hunt")!="true"
                    or any(result.get(k)!="true" for k in ("guide_box","box_done","box_solo"))):
                outcome = "unconfirmed_box"
            if outcome == "win" and settings.get("terrarium") and (
                    boss not in ("eyeofterror", "twins") or not positive_measurement(result, "terrarium_spawn")
                    or result.get("box_cooldown") != "true" or result.get("loot_confirmed") != "true"):
                outcome = "unconfirmed_terrarium"
            if outcome == "win" and boss == "twins" and settings.get("terrarium") and (
                    not positive_measurement(result, "twin_manager") or result.get("crimson") != "true"
                    or any(result.get(f"twin{n}_hit") != "true" or result.get(f"twin{n}_hp") != "0"
                           for n in (1, 2))):
                outcome = "unconfirmed_twins"
            if outcome == "win" and (settings.get("returnNight") or settings.get("resumeBox") and positive_measurement(result,"eye_depart_hp")) and (
                    not settings.get("terrarium")
                    or not all(positive_measurement(result, key) for key in
                               ("eye_depart_hp", "eye_return", "eye_return_hp", "kill_time"))
                    or not float(result["terrarium_spawn"]) < float(result["eye_return"]) < float(result["kill_time"])
                    or result.get("eye_return_hit") != "true"):
                outcome = "no_return_clear"
            if outcome == "win" and settings.get("hunt") and (
                    result.get("hunt_marked") != "true" or not str(result.get("hunt_kills", "")).isdecimal()
                    or int(result["hunt_kills"]) < 1):
                outcome = "unconfirmed_hunt"
            if outcome == "win" and settings.get("checkLoot") and (
                    result.get("loot_confirmed") != "true" or result.get("mission_kill") != "true"):
                outcome = "incomplete"
            if outcome == "win" and settings.get("adds") and (settings.get("capGuard") or settings.get("guideBox") or settings.get("surfaceProof") or settings.get("revenantSite") or boss in {"mutatedwarg", "wagboss_robot", "moose", "spiderqueen", "bearger", "deerclops"}) and (
                    result.get("adds") != "true" or result.get("guard_own") != "true"):
                outcome = "unconfirmed_guard"
            if outcome == "win" and settings.get("bearCakes") and (
                    boss != "bearger" or result.get("bear_sleep") != "false" or result.get("bear_missed") != "false"
                    or settings.get("season") in {"winter", "spring"} and (
                        not positive_measurement(result, "bear_cakes") or not settings.get("food", {}).get("shroomcake"))):
                outcome = "unguarded_yawn"
            if outcome == "win" and settings.get("atriumRitual") and not confirmed_atrium(settings, result):
                outcome = "incomplete_atrium"
            if outcome == "win" and (settings.get("checkQueen") or settings.get("shadowChain")) and (
                    boss != "charlie_boss" or settings.get("arena") != "shadow_arena"
                    or result.get("queen_down") != "true" or result.get("successor") != "true"
                    or settings.get("shadowChain") and (result.get("phase") != "2" or
                        settings.get("members") != ["charlie_boss", "shrouden"] or not settings.get("checkFinale"))):
                outcome = "incomplete"
            if outcome == "win" and (boss == "abomination" or settings.get("shadowChain")) and (
                    result.get("eye_final") != "true" or result.get("own_stomps") != "12" or
                    result.get("stomps") != "12" or result.get("commit_end") != "victory" or
                    settings.get("checkFinale") and (result.get("shadow_event") != "true"
                                                     or result.get("mission_event") != "true")):
                outcome = "incomplete"
            counts[outcome] += 1
            # A native successor is progress even if she subsequently
            # dies. Never credit it as a completed two-boss trial.
            if settings.get("wagChain"):
                if outcome == "win" and boss == "wagboss_robot":
                    war["full_clear"] += 1
                elif outcome != "error" and robot_checkpoint(settings, result):
                    war["successor_without_clear"] += 1
                else:
                    war["no_verified_transition"] += 1
            if settings.get("shadowChain"):
                reached = (boss == "charlie_boss" and result.get("boss") == boss and
                           settings.get("arena") == result.get("arena") == "shadow_arena" and
                           settings.get("members") == ["charlie_boss", "shrouden"] and
                           result.get("native_room") == result.get("queen_down") == result.get("successor") == "true" and
                           result.get("phase") == result.get("required") == "2" and
                           result.get("defeated") in ("1", "2") and outcome != "error")
                if outcome == "win":
                    chain["full_clear"] += 1
                elif reached:
                    chain["successor_without_clear"] += 1
                else:
                    chain["no_verified_transition"] += 1
            # The handoff has a separate denominator. A kill alone cannot
            # prove that the same order survived the low-health interval.
            if settings.get("insert", -1) >= 0:
                if result.get("order_early") == "true":
                    orders["early"] += 1
                elif "order_promoted" not in result:
                    orders["unobserved"] += 1
                elif result.get("insert") != "true/committed/head_kept=true/candidates=1":
                    orders["not_queued"] += 1
                elif (outcome == "win" and result.get("order_promoted") == "true"
                      and result.get("order_early") == "false" and result.get("commit_end") == "victory"):
                    orders["promoted_after_win"] += 1
                else:
                    orders["unconfirmed"] += 1
            if outcome == "win":
                wins.append(result)
            if seed is not None and str(seed).strip():
                seeds.add(str(seed))
        tracked = all(r.get("revision") and r.get("build") and not r.get("changed_during_trial")
                      for r in rows)
        # Descriptive only. A clean development batch is not a holdout.
        lower = None
        replay = bool(rows[0]["settings"].get("replay"))
        if tracked and not replay and len(seeds) == len(rows) == len(wins):
            lower = round(.05 ** (1 / len(rows)), 4)
        yield dict(boss=boss, scene=scene, settings_id=fingerprint[:12], attempts=len(rows),
                   distinct_seeds=len(seeds), outcomes=dict(counts), tracked=tracked, replay=replay,
                   perfect_run_lower95=lower, observed=observations(rows), order_handoff=dict(orders),
                   shadow_chain=dict(chain), wag_chain=dict(war), damage=damage_sources(rows))


def season_matrix(records):
    """Compare the four start scenarios, without treating them as one population."""
    seasons = ("autumn", "winter", "spring", "summer")
    groups = defaultdict(list)
    for row in records:
        spec = dict(row["settings"])
        scene = spec.pop("scene", None)
        if scene not in seasons:
            continue
        # Strip only the intended seasonal differences. Keep nonstandard
        # starts visible as separate groups, even for the same mod revision.
        if spec.get("season") == scene:
            spec.pop("season")
        if spec.get("temperature", 25) == {"winter": 10, "summer": 58}.get(scene, 25):
            spec.pop("temperature", None)
        expected_rain = scene == "spring" and spec.get("arena") != "shadow_arena"
        if spec.get("rain", False) == expected_rain:
            spec.pop("rain", None)
        result = row["result"]
        tag = json.dumps([row.get("build"), row.get("revision"), spec,
                          result.get("kit"), result.get("books"), result.get("worn")], sort_keys=True)
        groups[tag].append(row)
    for tag, rows in sorted(groups.items()):
        sample = rows[0]
        seeds = {str(r["seed"]).strip() for r in rows if r.get("seed") is not None} - {""}
        independent = len(seeds) == len(rows) and all(
            r.get("build") and r.get("revision") and r.get("changed_during_trial") is False
            and not r["settings"].get("replay") for r in rows)
        cells = {}
        for season in seasons:
            batch = [r for r in rows if r["settings"]["scene"] == season]
            outcomes, orders, chain, war = Counter(), Counter(), Counter(), Counter()
            for group in summarize(batch):
                outcomes.update(group["outcomes"])
                orders.update(group["order_handoff"])
                chain.update(group["shadow_chain"])
                war.update(group["wag_chain"])
            cells[season] = dict(attempts=len(batch), outcomes=dict(outcomes),
                                 orders=dict(orders), shadow_chain=dict(chain), wag_chain=dict(war), observed=observations(batch),
                                 damage=damage_sources(batch))
        yield dict(boss=sample["settings"]["boss"], revision=sample.get("revision"),
                   settings_id=hashlib.sha256(tag.encode()).hexdigest()[:12],
                   distinct_tracked_worlds=independent,
                   missing=[s for s in seasons if not cells[s]["attempts"]], seasons=cells)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("receipts", type=Path, nargs="+")
    parser.add_argument("--seasons", action="store_true", help="compare explicit four-season starts by revision and kit")
    args = parser.parse_args()
    records = (json.loads(line) for f in args.receipts for line in f.read_text().splitlines() if line.strip())
    for group in (season_matrix if args.seasons else summarize)(records):
        print(json.dumps(group, sort_keys=True))
