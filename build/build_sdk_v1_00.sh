#!/usr/bin/env bash
# v1.00 - Build the C++ runtime and the SDK of the kit from the source archive. The build itself needs no network.
# usage: build_sdk_v1_00.sh SOURCE_FOLDER NEW_WORK_FOLDER [--debs FOLDER] [--jobs N]
#   SOURCE_FOLDER  the unpacked archive remix-build-kit-v1.00-sdk-source (with rexglue-sdk/ and llvm-project-21.1.8.src/)
#   --debs         folder for the Ubuntu 22.04 packages (default: NEW_WORK_FOLDER/debs). Missing ones are downloaded and checked.
#   --jobs         compile jobs at the same time (default 2, about 2 GB of memory each)
# Set CC, CXX and REXGLUE_LLD to Clang 21 and LLD 20.1.8. The tools of a finished kit work:
#   export PATH="KIT/tools/bin:$PATH" CC=clang-21 CXX=clang++-21 REXGLUE_LLD="KIT/tools/bin/ld.lld-20"
# Also needed: python3, patch, pkg-config, ar (binutils), dpkg-deb, curl.
# Result: NEW_WORK_FOLDER/sdk and NEW_WORK_FOLDER/cxx-runtime. Disk: about 3 GB. Paths may not hold spaces.
set -euo pipefail
(($# >= 2)) || { sed -n '2,11p' "$0" >&2; exit 2; }
source=$(cd -- "$1" && pwd -P); work=$2; shift 2; debs='' jobs=2
while (($#)); do case $1 in
    --debs) debs=$2; shift 2 ;;
    --jobs) jobs=$2; shift 2 ;;
    *) echo "unknown option: $1" >&2; exit 2 ;;
esac; done
sdk=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../sdk" && pwd -P)
for tool in python3 patch pkg-config ar dpkg-deb cmake ninja "${CC:-clang-21}" "${CXX:-clang++-21}" "${REXGLUE_LLD:?Set REXGLUE_LLD}"; do
    command -v -- "$tool" > /dev/null || { echo "Missing tool: $tool" >&2; exit 1; }
done
mkdir -- "$work"; work=$(cd -- "$work" && pwd -P); debs=${debs:-$work/debs}
bash "$sdk/sysroot-jammy/fetch_debs_v1_02.sh" "$debs"
# The SDK writes the time of its build into librexbase.so. This is the time of the build in the kit, so that the result can be compared.
export TZ=UTC SOURCE_DATE_EPOCH=${SOURCE_DATE_EPOCH:-1796492460}
bash "$sdk/sysroot-jammy/assemble_sysroot_v1_00.sh" "$debs" "$work/sysroot"
export JAMMY_SYSROOT=$work/sysroot SDK_JOBS=$jobs SDK_TOOLCHAIN_FILE=$sdk/cmake/toolchain-jammy-x86-64-v2_v1_04.cmake
bash "$sdk/common/build_llvm_runtimes_v1_03.sh" "$source/llvm-project-21.1.8.src" "$work/llvm-build" "$work/cxx-runtime"
export JAMMY_LIBCXX_PREFIX=$work/cxx-runtime JAMMY_LIBCXX_LICENSE=$work/cxx-runtime/LLVM-RUNTIMES-LICENSE-v1.00.txt
SDK_SOURCE_DIR=$source/rexglue-sdk SDK_WORK_DIR=$work/sdk-build bash "$sdk/common/bootstrap_sdk_v1_10.sh" "$work/sdk"
echo "SDK-BUILD-OK $work/sdk"
