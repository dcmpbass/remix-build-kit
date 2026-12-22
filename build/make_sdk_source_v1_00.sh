#!/usr/bin/env bash
# v1.00 - Make the SDK source archive of a kit release from a git checkout with submodules and the LLVM source archive.
# usage: make_sdk_source_v1_00.sh SDK_CHECKOUT llvm-project-21.1.8.src.tar.xz NEW_FOLDER
# SDK_CHECKOUT is the pinned commit of the ReXGlue SDK with all submodules. Only committed files are taken, never local changes.
# NEW_FOLDER/remix-build-kit-v1.00-sdk-source/ gets: rexglue-sdk/, the needed parts of llvm-project-21.1.8.src/ and this repository's files.
# Left out, because they are finished programs that the build does not use: tools/binutils of the SDK (GNU programs for the PowerPC
# tests), the sample program of VulkanMemoryAllocator and the Windows libraries in the examples of Dear ImGui.
set -euo pipefail
[[ $# = 3 ]] || { sed -n '2,7p' "$0" >&2; exit 2; }
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)
checkout=$(cd -- "$1" && pwd -P); llvm=$(realpath -e -- "$2")
pin=f160828dc5e17be9bcb54c059794009bcaeb0514
[[ $(git -C "$checkout" rev-parse HEAD) = "$pin" ]] || { echo "The checkout is not commit $pin." >&2; exit 1; }
echo "4633a23617fa31a3ea51242586ea7fb1da7140e426bd62fc164261fe036aa142  $llvm" | sha256sum --check --quiet --strict
mkdir -- "$3"; out=$(cd -- "$3" && pwd -P)/remix-build-kit-v1.00-sdk-source
mkdir -- "$out" "$out/rexglue-sdk"
index=$(mktemp -d); trap 'rm -r -- "$index"' EXIT
export_tree() { # FOLDER_OF_THE_REPOSITORY TARGET
    mkdir -p -- "$2"
    GIT_INDEX_FILE=$index/i git -C "$1" read-tree HEAD
    GIT_INDEX_FILE=$index/i git -C "$1" checkout-index --all --prefix="$2/"
    rm -- "$index/i"
}
export_tree "$checkout" "$out/rexglue-sdk"
while read -r commit module; do
    [[ $(git -C "$checkout/$module" rev-parse HEAD) = "$commit" ]] || { echo "Wrong submodule commit: $module" >&2; exit 1; }
    export_tree "$checkout/$module" "$out/rexglue-sdk/$module"
    printf '%s\t%s\t%s\n' "$module" "$commit" "$(git -C "$checkout/$module" remote get-url origin)"
done < <(git -C "$checkout" submodule status --recursive | awk '{sub(/^[-+]/, "", $1); print $1, $2}') > "$out/rexglue-sdk/REMIX-SUBMODULES.tsv"
echo "$pin" > "$out/rexglue-sdk/REMIX-SOURCE-COMMIT.txt"
rm -r -- "$out"/rexglue-sdk/{tools/binutils,thirdparty/VulkanMemoryAllocator/bin,thirdparty/imgui/examples/libs}
tar -xJf "$llvm" -C "$out" llvm-project-21.1.8.src/{LICENSE.TXT,cmake,runtimes,libcxx,libcxxabi,libunwind,libc,llvm/cmake,llvm/utils}
mkdir "$out/remix-build-kit"; cp -r -- "$here"/{README.md,LICENSE,NOTICE,CHANGELOG.md,build,sdk} "$out/remix-build-kit/"
cp -- "$here/build/SOURCE-README-v1.00.md" "$out/README.md"
(cd -- "$out" && find . -type f ! -name SHA256SUMS -printf '%P\0' | LC_ALL=C sort -z | xargs -0 sha256sum) > "$index/sums"; mv -- "$index/sums" "$out/SHA256SUMS"
echo "$(wc -l < "$out/SHA256SUMS") files in $out"
