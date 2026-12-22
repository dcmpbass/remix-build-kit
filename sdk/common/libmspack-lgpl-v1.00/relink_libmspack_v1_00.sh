#!/usr/bin/env bash
# v1.00 — Rebuild librexfilesystem.so after changing its linked libmspack source.
set -euo pipefail
[[ $# = 2 ]] || { echo "Usage: ${0##*/} CONFIGURED_SDK_BUILD NEW_OUTPUT_SO" >&2; exit 2; }
build=$(cd -- "$1" && pwd -P)
out=$2
[[ -f $build/CMakeCache.txt && -f $build/build-Release.ninja ]] ||
    { echo 'A configured Release Ninja Multi-Config SDK build is required.' >&2; exit 1; }
[[ ! -e $out && ! -L $out ]] ||
    { echo 'Output already exists.' >&2; exit 1; }
jobs=${SDK_JOBS:-2}
[[ $jobs = 1 || $jobs = 2 ]] || exit 2
nice -n 19 cmake --build "$build" --config Release --parallel "$jobs" --target rexfilesystem
source=$(sed -n 's/^CMAKE_HOME_DIRECTORY:INTERNAL=//p' "$build/CMakeCache.txt")
[[ -d $source/out ]] || { echo 'Missing SDK output directory.' >&2; exit 1; }
mapfile -d '' matches < <(find "$source/out" -type f -path '*/Release/librexfilesystem.so' -print0)
((${#matches[@]} == 1)) || { echo 'Expected one Release librexfilesystem.so.' >&2; exit 1; }
readelf -dW "${matches[0]}" | awk '/\(SONAME\)/ && /\[librexfilesystem\.so\]/ {ok=1} END {exit !ok}'
set -o noclobber
cat -- "${matches[0]}" > "$out"
printf 'Relinked %s\n' "$out"
