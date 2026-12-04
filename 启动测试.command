#!/bin/bash
set -eu
project=$(cd -- "$(dirname -- "$0")" && pwd)
exec /usr/bin/python3 -u "$project/playtest/launch.py" "$@"
