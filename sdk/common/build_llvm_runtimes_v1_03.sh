#!/usr/bin/env bash
# v1.03 — SDK_JOBS may be any number. Otherwise as v1.02: build the Linux C++ runtimes using LLVM 21.1.8 source, the signal frame fix for libunwind and the Jammy sysroot.
set -euo pipefail
[[ $# = 3 ]] || { echo "Usage: ${0##*/} LLVM_SOURCE NEW_BUILD_DIR NEW_PREFIX" >&2; exit 2; }
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)
src=$(cd -- "$1" && pwd -P)
canonical_new() {
    local output
    output=$(cd -- "$(dirname -- "$1")" && printf '%s/%s\n' "$PWD" "$(basename -- "$1")")
    [[ ! -e $output && ! -L $output ]] || { echo "Path already exists: $output" >&2; return 1; }
    printf '%s\n' "$output"
}
build=$(canonical_new "$2")
prefix=$(canonical_new "$3")
[[ $build != "$prefix" && $build != "$prefix/"* && $prefix != "$build/"* ]] ||
    { echo 'Use distinct sibling build and install paths.' >&2; exit 2; }
[[ -f $src/runtimes/CMakeLists.txt ]] || { echo 'LLVM monorepo sources are required.' >&2; exit 2; }
cmake_version=$src/cmake/Modules/LLVMVersion.cmake
for pair in 'MAJOR 21' 'MINOR 1' 'PATCH 8'; do
    read -r key value <<< "$pair"
    grep -Eq "set\\(LLVM_VERSION_$key +$value\\)" "$cmake_version" ||
        { echo 'LLVM 21.1.8 sources are required.' >&2; exit 1; }
done
fix=$(dirname -- "${BASH_SOURCE[0]}")/llvm-patches-v1.00/libunwind-signal-row-v1.00.patch
fix=$(realpath -e -- "$fix")
jobs=${SDK_JOBS:-2}
[[ $jobs =~ ^[1-9][0-9]?$ ]] || { echo 'SDK_JOBS must be a number from 1 to 99.' >&2; exit 2; }
unset JAMMY_LIBCXX_PREFIX JAMMY_SDK_PREFIX
# The given LLVM source stays as it is: build from a tree of links to it with a patched copy of libunwind.
original=$src
src=$(canonical_new "$build-source")
mkdir -- "$src"
for entry in "$original"/*; do
    [[ ${entry##*/} = libunwind ]] || ln -s -- "$entry" "$src/"
done
cp -r -- "$original/libunwind" "$src/libunwind"
patch --batch --forward --fuzz=0 -d "$src" -p1 < "$fix"
flags=''
for pair in "$original=./llvm-source" "$src=./llvm-source" "$build=./llvm-build" "${JAMMY_SYSROOT:?Set JAMMY_SYSROOT}=./sysroot"; do
    from=${pair%%=*}
    [[ $from =~ ^[[:alnum:]_./+@-]+$ ]] || { echo "Unsupported compiler path: $from" >&2; exit 1; }
    flags+=" -ffile-prefix-map=$pair -fmacro-prefix-map=$pair -fdebug-prefix-map=$pair"
done
CFLAGS="$flags" CXXFLAGS="$flags" nice -n 19 cmake -S "$src/runtimes" -B "$build" -G Ninja \
    "-DCMAKE_TOOLCHAIN_FILE=$here/cmake/toolchain-jammy-x86-64-v2_v1_04.cmake" \
    "-DCMAKE_INSTALL_PREFIX=$prefix" -DCMAKE_INSTALL_LIBDIR=lib -DCMAKE_BUILD_TYPE=Release \
    '-DCMAKE_INSTALL_RPATH=$ORIGIN' -DCMAKE_BUILD_WITH_INSTALL_RPATH=ON \
    '-DLLVM_ENABLE_RUNTIMES=libunwind;libcxxabi;libcxx' -DLLVM_ENABLE_PER_TARGET_RUNTIME_DIR=OFF \
    -DLLVM_INCLUDE_TESTS=OFF -DLIBCXX_INCLUDE_TESTS=OFF -DLIBCXXABI_INCLUDE_TESTS=OFF \
    -DLIBUNWIND_INCLUDE_TESTS=OFF -DLIBCXX_USE_COMPILER_RT=OFF -DLIBCXXABI_USE_COMPILER_RT=OFF \
    -DLIBUNWIND_USE_COMPILER_RT=OFF -DLIBCXXABI_USE_LLVM_UNWINDER=ON \
    -DLIBCXX_ENABLE_STATIC_ABI_LIBRARY=OFF
nice -n 19 cmake --build "$build" --parallel "$jobs"
nice -n 19 cmake --install "$build"
set -o noclobber
for component in libcxx libcxxabi libunwind; do
    printf '\n===== %s =====\n\n' "$component"
    cat -- "$src/$component/LICENSE.TXT"
done > "$prefix/LLVM-RUNTIMES-LICENSE-v1.00.txt"
nice -n 19 python3 -I "$here/tools/check_glibc_ceiling_v1_00.py" \
    "$prefix/lib/libc++.so.1" "$prefix/lib/libc++abi.so.1" "$prefix/lib/libunwind.so.1"
