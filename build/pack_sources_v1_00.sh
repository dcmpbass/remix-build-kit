#!/usr/bin/env bash
# v1.00 - Pack the source files of a kit release with fixed order, dates and owners.
# usage: pack_sources_v1_00.sh SOURCE_FOLDER UBUNTU_FILES OUT_FOLDER
#   SOURCE_FOLDER  the folder remix-build-kit-v1.00-sdk-source made by make_sdk_source_v1_00.sh
#   UBUNTU_FILES   folder with the ten files of ubuntu-source-v1.00.tsv (Ubuntu's own source packages, for example from launchpad.net)
#   OUT_FOLDER     gets one .tar.xz and three .tar files. Files that exist already are not overwritten.
set -euo pipefail
[[ $# = 3 ]] || { sed -n '2,6p' "$0" >&2; exit 2; }
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P); src=$(cd -- "$1" && pwd -P); ubuntu=$(cd -- "$2" && pwd -P); mkdir -p -- "$3"; out=$(cd -- "$3" && pwd -P)
name=remix-build-kit-v1.00; [[ ${src##*/} = "$name-sdk-source" ]] || { echo "Wrong folder name: $src" >&2; exit 1; }
fixed=(--sort=name --mtime=@1797897600 --owner=0 --group=0 --numeric-owner --mode=u+rwX,go+rX,go-w --format=gnu)
(cd -- "$src" && sha256sum --check --quiet --strict SHA256SUMS)
[[ $(find "$src" -type f | wc -l) = $(($(wc -l < "$src/SHA256SUMS") + 1)) ]] || { echo "There are files that SHA256SUMS does not name." >&2; exit 1; }
(cd -- "$ubuntu" && awk -F'\t' '{print $2 "  " $1}' "$here/ubuntu-source-v1.00.tsv" | sha256sum --check --quiet --strict)
set -o noclobber
LC_ALL=C tar -C "${src%/*}" "${fixed[@]}" -cf - "${src##*/}" | xz -T"${XZ_JOBS:-2}" -6 --block-size=64MiB > "$out/$name-sdk-source.tar.xz"
for part in gcc-12 glibc linux; do
    mapfile -t files < <(cut -f1 "$here/ubuntu-source-v1.00.tsv" | grep "^${part}_")
    LC_ALL=C tar -C "$ubuntu" "${fixed[@]}" --transform="s|^|$name-ubuntu-source-$part/|" -cf - "${files[@]}" > "$out/$name-ubuntu-source-$part.tar"
done
