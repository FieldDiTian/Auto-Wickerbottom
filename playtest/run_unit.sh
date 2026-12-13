#!/bin/sh
# Run every offline Lua unit test from the repository root.
#   playtest/run_unit.sh [lua interpreter]
# DST_SCRIPTS must point at an unpacked copy of the game's scripts folder
# (some tests load vanilla files such as class.lua or containers.lua).
cd "$(dirname "$0")/.." || exit 1
LUA=${1:-${LUA:-lua5.1}}
: "${DST_SCRIPTS:?set DST_SCRIPTS to the unpacked DST scripts directory}"
pass=0; fail=0
for t in playtest/unit/*.lua playtest/architecture_checks.lua; do
    if "$LUA" "$t" >/dev/null 2>&1; then pass=$((pass+1)); else fail=$((fail+1)); echo "FAIL $t"; fi
done
echo "pass=$pass fail=$fail"
[ "$fail" -eq 0 ]
