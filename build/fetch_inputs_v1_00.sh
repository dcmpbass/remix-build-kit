#!/usr/bin/env bash
# v1.00 - Download the finished tools that go into the kit, and check them. Run it again to continue after a stop.
# usage: fetch_inputs_v1_00.sh FOLDER [--without-llvm-20]
# The archive LLVM-20.1.8 has 2 GB. --without-llvm-20 leaves it out, for make_kit_v1_00.py --lld.
# apt.llvm.org may delete old packages. The same programs are in tools/libexec and tools/lib of the finished kit.
set -euo pipefail
(($# >= 1)) || { sed -n '2,5p' "$0" >&2; exit 2; }
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P); mkdir -p -- "$1"; out=$(cd -- "$1" && pwd -P)
tail -n +2 "$here/inputs-v1.00.tsv" | while IFS=$'\t' read -r name size sha url; do
    if [[ ${2-} = --without-llvm-20 && $name = LLVM-20* ]]; then continue; fi
    if [[ ! -e $out/$name ]]; then
        curl --fail --location --show-error --silent --retry 5 --continue-at - --output "$out/$name.part" "$url"
        mv -- "$out/$name.part" "$out/$name"
    fi
    if [[ $(stat -Lc %s -- "$out/$name") != "$size" ]] || ! echo "$sha  $out/$name" | sha256sum --check --quiet --strict; then
        echo "This file is damaged. Delete it and start again: $out/$name" >&2; exit 1
    fi
    echo "ok $name"
done
