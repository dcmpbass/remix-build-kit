# Source of the SDK in remix build kit v1.00

This archive is the source for the folders `sdk/` and `cxx-runtime/` of the kit.
You do not need it to play or to install a game.

| Folder | What it is |
|---|---|
| `rexglue-sdk/` | [ReXGlue SDK](https://github.com/rexglue/rexglue-sdk), commit `f160828dc5e17be9bcb54c059794009bcaeb0514`, with all submodules, also FFmpeg and libmspack |
| `llvm-project-21.1.8.src/` | the parts of LLVM 21.1.8 for libc++, libc++abi and libunwind |
| `remix-build-kit/` | our patches, build scripts, licences and the instructions |

`rexglue-sdk/` and `llvm-project-21.1.8.src/` hold the **original** files. The
build script copies them and applies our patches to the copy. The patches are in
`remix-build-kit/sdk/common`.

- `rexglue-sdk/REMIX-SUBMODULES.tsv` lists each submodule with its commit and
  address.
- **Three folders are left out** because they hold finished programs that the
  build does not use: `tools/binutils` (GNU programs for the PowerPC tests),
  `thirdparty/VulkanMemoryAllocator/bin` (a sample program) and
  `thirdparty/imgui/examples/libs` (Windows libraries for examples).
- `SHA256SUMS` covers every file. Check it with `sha256sum -c --quiet SHA256SUMS`.

To build it, follow "Build it yourself" in
[`remix-build-kit/README.md`](remix-build-kit/README.md). In short:

```bash
bash remix-build-kit/build/build_sdk_v1_00.sh . ../sdk-work --jobs 2
```

This is a modified version. Please do not report problems with it to the ReXGlue,
Xenia, LLVM, FFmpeg or libmspack projects.

The licence of each part is in its own folder. The `rexglue` tool as a whole is
under the GNU General Public License, version 2 or later, because it includes
`rexglue-sdk/thirdparty/disasm/ppc-dis.c`.
