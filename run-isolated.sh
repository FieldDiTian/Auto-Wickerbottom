#!/bin/bash
set -euo pipefail

project=$(cd -- "$(dirname -- "$0")" && pwd)
if [[ ${1:-} == --from-save ]]; then
    exec /usr/bin/python3 -u "$project/playtest/launch.py" "$@"
fi
sandbox="$HOME/Library/Application Support/DST-Test/DST-Test.app"
source_app=${DST_APP:-"$sandbox"}
test_root=${1:-$(mktemp -d /tmp/dst-wicker-test.XXXXXX)}
test_root=$(cd -- "$test_root" && pwd)
if [[ "$source_app" != "$sandbox" && "$source_app" != "$test_root/WickerDedicated.app" ]] ||
   [[ "$(cd "$source_app/Contents/mods" && pwd -P)" != "$(cd "$source_app/.." && pwd -P)/$(basename "$source_app")/Contents/mods" ]]; then
    echo "Refusing non-isolated DST app: $source_app" >&2
    exit 1
fi
if [[ -e "$test_root/state" ]]; then
    echo "Use a fresh test directory." >&2
    exit 1
fi
prepared=${2:-}
if [[ $# -gt 2 || ( -n "$prepared" && "$prepared" != --prepared-save ) ]]; then
    echo "Usage: run-isolated.sh [fresh-directory] or run-isolated.sh --from-save RUN [--check-reconnect]" >&2
    exit 1
fi
if [[ "$prepared" == --prepared-save && ! -s "$test_root/restored-save/shardindex" ]]; then
    echo "缺少已复制的存档。Missing prepared snapshot." >&2
    exit 1
fi

cluster="$test_root/state/DoNotStarveTogether/WickerTest"
port=${DST_TEST_PORT:-11013}
mode=${DST_TEST_MODE:-smoke}
auto_summon=${DST_TEST_AUTO_SUMMON:-true}
[[ "$auto_summon" == true || "$auto_summon" == false ]] || exit 1
learning=${DST_TEST_LEARNING:-false}
[[ "$learning" == true || "$learning" == false ]] || exit 1
# Adviser bridge (docs/design/AGENT_INTERFACE.md): off, read or advise.
agent=${DST_TEST_AGENT:-off}
[[ "$agent" == off || "$agent" == read || "$agent" == advise ]] || exit 1
cluster_name=${DST_TEST_CLUSTER_NAME:-Autonomous Wickerbottom Local Test}
encode_users=${DST_TEST_ENCODE_USERS:-true}
[[ "$encode_users" == true || "$encode_users" == false ]] || exit 1
if [[ ! "$cluster_name" =~ ^[a-zA-Z0-9\ _-]+$ ]]; then
    echo "Invalid test cluster name." >&2
    exit 1
fi
case "$mode" in
    smoke|home|forage) ;;
    *) echo "Choose smoke, home, or forage for DST_TEST_MODE." >&2; exit 1 ;;
esac
if [[ ! "$port" =~ ^[0-9]{5}$ ]] || (( port < 11000 || port > 11018 )); then
    echo "Choose a DST LAN port between 11000 and 11018." >&2
    exit 1
fi

# DST resolves local mods relative to the installed executable. Register a
# temporary link and enable it only in the fresh cluster below.
mod_link="$source_app/Contents/mods/autonomous_wickerbottom"
if [[ ! -L "$mod_link" || "$(readlink "$mod_link")" != "$project/autonomous_wickerbottom" ]]; then
    if [[ -e "$mod_link" || -L "$mod_link" ]]; then
        echo "Another mod occupies $mod_link." >&2
        exit 1
    fi
    ln -s "$project/autonomous_wickerbottom" "$mod_link"
    trap 'if [[ -L "$mod_link" && "$(readlink "$mod_link")" == "$project/autonomous_wickerbottom" ]]; then unlink "$mod_link"; fi' EXIT
fi

mkdir -p "$cluster/Master" "$test_root/ugc"
if [[ "$prepared" == --prepared-save ]]; then
    mv "$test_root/restored-save" "$cluster/Master/save"
fi
cp "$project/test-worldgen.lua" "$cluster/Master/worldgenoverride.lua"
linked=false
if [[ -n "${DST_TEST_CAVE_PORT:-}" ]]; then
    [[ "$DST_TEST_CAVE_PORT" =~ ^[0-9]{5}$ ]] && (( DST_TEST_CAVE_PORT >= 11000 && DST_TEST_CAVE_PORT <= 11018 && (DST_TEST_CAVE_PORT-port >= 3 || port-DST_TEST_CAVE_PORT >= 3) )) || exit 1
    [[ "$DST_TEST_LINK_PORT" =~ ^[0-9]{1,5}$ && "$DST_TEST_LINK_KEY" =~ ^[a-f0-9]{48}$ && "$DST_TEST_CAVE_ID" =~ ^[0-9]+$ ]] || exit 1
    linked=true
fi
cat > "$cluster/cluster.ini" <<CONFIG
[GAMEPLAY]
game_mode = survival
max_players = 2
pause_when_empty = false

[NETWORK]
cluster_name = $cluster_name
lan_only_cluster = true
offline_cluster = true

[SHARD]
shard_enabled = $linked
CONFIG
if [[ "$linked" == true ]]; then
    cat >> "$cluster/cluster.ini" <<CONFIG
bind_ip = 127.0.0.1
master_ip = 127.0.0.1
master_port = $DST_TEST_LINK_PORT
cluster_key = $DST_TEST_LINK_KEY
CONFIG
fi
cat >> "$cluster/cluster.ini" <<CONFIG

[MISC]
console_enabled = true
CONFIG
cat > "$cluster/Master/server.ini" <<CONFIG
[NETWORK]
server_port = $port

[SHARD]
is_master = true

[ACCOUNT]
encode_user_path = $encode_users

[STEAM]
master_server_port = $((port + 1))
authentication_port = $((port + 2))
CONFIG
lava_fixture=""
if [[ "${DST_TEST_LAVA_FIELD:-false}" == true ]]; then
    [[ "$(cd "$source_app" && pwd -P)" == "$(cd "$test_root" && pwd -P)/WickerDedicated.app" ]] || exit 1
    [[ -L "$source_app/Contents/mods/active_lava" && "$linked" == false ]] || exit 1
    lava_fixture="active_lava={enabled=true}, "
fi
if [[ "${DST_TEST_SHOAL:-false}" == true ]]; then
    [[ "$(cd "$source_app" && pwd -P)" == "$(cd "$test_root" && pwd -P)/WickerDedicated.app" ]] || exit 1
    [[ -L "$source_app/Contents/mods/active_shoal" && "$linked" == false && -z "$lava_fixture" ]] || exit 1
    lava_fixture="active_shoal={enabled=true}, "
fi
if [[ "${DST_TEST_REEF:-false}" == true ]]; then
    [[ "$(cd "$source_app" && pwd -P)" == "$(cd "$test_root" && pwd -P)/WickerDedicated.app" ]] || exit 1
    [[ -L "$source_app/Contents/mods/active_reef" && "$linked" == false && -z "$lava_fixture" ]] || exit 1
    lava_fixture="active_reef={enabled=true}, "
fi
cat > "$cluster/Master/modoverrides.lua" <<CONFIG
return { ${lava_fixture}autonomous_wickerbottom = { enabled = true, configuration_options = { mode = "$mode", test_auto_summon = $auto_summon, learning = $learning, agent = "$agent", perf_sampling = true, test_observer = true } } }
CONFIG
if [[ "$linked" == true ]]; then
    mkdir -p "$cluster/Caves" "$test_root/ugc-caves"
    if [[ -d "$test_root/restored-caves" ]]; then
        mv "$test_root/restored-caves" "$cluster/Caves/save"
    fi
    cat > "$cluster/Caves/server.ini" <<CONFIG
[NETWORK]
server_port = $DST_TEST_CAVE_PORT
[SHARD]
is_master = false
name = Caves
id = $DST_TEST_CAVE_ID
[ACCOUNT]
encode_user_path = $encode_users
[STEAM]
master_server_port = $((DST_TEST_CAVE_PORT + 1))
authentication_port = $((DST_TEST_CAVE_PORT + 2))
CONFIG
    echo 'return { override_enabled=true, preset="DST_CAVE", overrides={resettime="none"} }' > "$cluster/Caves/worldgenoverride.lua"
    cp "$cluster/Master/modoverrides.lua" "$cluster/Caves/modoverrides.lua"
fi

printf 'Test root: %s\nGame port: %s (UDP)\n' "$test_root" "$port"
cd "$source_app/Contents/MacOS"
python3 -u "$project/playtest/performance.py" "$test_root/performance.jsonl" \
    ./dontstarve_dedicated_server_nullrenderer -offline -skip_update_server_mods \
    -persistent_storage_root "$test_root/state" -conf_dir DoNotStarveTogether \
    -cluster WickerTest -shard Master -ugc_directory "$test_root/ugc"
