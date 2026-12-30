# clang-arm

LLVM's clang and lld built for WebAssembly (WASI) with the ARM back end only, and an ARM sysroot (clang's headers,
compiler-rt's builtins, picolibc) for the Cortex-A9 in the ARM state with no floating-point unit, and for the Cortex-M0+,
Cortex-M3, Cortex-M4 and Cortex-M33 in Thumb. Silinx uses it to compile a Zynq's PS program (bare metal, in the on-chip memory,
[pmnmalo/Silinx#5904](https://github.com/pmnmalo/Silinx/issues/5904)) and an STM32 board's program
([pmnmalo/Silinx#6647](https://github.com/pmnmalo/Silinx/issues/6647)) and a Raspberry Pi Pico's
([pmnmalo/Silinx#9231](https://github.com/pmnmalo/Silinx/issues/9231)) in the browser edition.

It follows [YoWASP/clang](https://github.com/YoWASP/clang)'s recipe, with LLVM's own source (llvmorg-23.1.8) and
YoWASP's WASI patch ported to it (`patches/llvm-wasi.patch`), and is run by [@yowasp/runtime](https://github.com/YoWASP/runtime-js). The npm package is `@silinx/clang-arm`.

## Use

```js
import { runClang, commands } from '@silinx/clang-arm';
const FLAGS = ['--target=armv7a-none-eabi', '-mcpu=cortex-a9', '-marm', '-mfloat-abi=soft', '-O2', '-ffreestanding'];
let files = { 'main.c': '#include <stdint.h>\nint main(void) { return 0; }\n', 'link.ld': '…', 'startup.S': '…' };
files = await runClang(['clang', ...FLAGS, '-c', 'main.c', '-o', 'main.o'], files);
files = await runClang(['clang', ...FLAGS, '-c', 'startup.S', '-o', 'startup.o'], files);
files = await commands['ld.lld'](['-T', 'link.ld', 'startup.o', 'main.o', '-L/usr/arm-none-eabi/lib',
  '--start-group', '-lc', '-lclang_rt.builtins', '--end-group', '-o', 'prog.elf'], files);
```

The sysroot is at `/usr` in the tools' file system: clang's resource headers in `/usr/include`, picolibc's headers in
`/usr/arm-none-eabi/include`, and `libc.a`, `libm.a` and `libclang_rt.builtins.a` for each multilib in its folder of
`/usr/arm-none-eabi/lib` (since 22.1.0-5):

| Folder | Target | Flags |
|---|---|---|
| `lib` | `armv7a-none-eabi` | `-mcpu=cortex-a9 -marm -mfloat-abi=soft` |
| `lib/thumb/v7-m/nofp` | `thumbv7m-none-eabi` | `-mcpu=cortex-m3 -mthumb -mfloat-abi=soft` |
| `lib/thumb/v7e-m/nofp` | `thumbv7em-none-eabi` | `-mcpu=cortex-m4 -mthumb -mfloat-abi=soft` |
| `lib/thumb/v7e-m+fp/hard` | `thumbv7em-none-eabihf` | `-mcpu=cortex-m4 -mthumb -mfloat-abi=hard -mfpu=fpv4-sp-d16` |
| `lib/thumb/v6-m/nofp` | `thumbv6m-none-eabi` | `-mcpu=cortex-m0plus -mthumb -mfloat-abi=soft` (since 22.1.0-6) |
| `lib/thumb/v8-m.main/nofp` | `thumbv8m.main-none-eabi` | `-mcpu=cortex-m33 -mthumb -mfloat-abi=soft` (since 22.1.0-6) |

A program links its multilib's folder with `-L` (ld.lld run on its own picks none). The tools:
`clang`, `ld.lld`, `ar`, `ranlib`, `nm`, `objcopy`, `objdump`, `readobj`, `size`, `strip`.

## Build

`./build.sh [native sysroot wasi]` on Linux (x86-64), then `npm/`: `node prepare.mjs && npm install && npm run all`. The
versions are pinned in `build.sh`. `.github/workflows/build.yml` builds the package, tests it in Node
(`npm/test/test.mjs`), and on a `v*` tag (the LLVM's version and a build number: `v23.1.8-1`) publishes it as a release
and on npm, with provenance (trusted publishing, no token). What changed in each version is in CHANGELOG.md.

## Licence

LLVM: Apache License v2.0 with LLVM Exceptions (LICENSE). This repository's scripts are under the same licence. YoWASP's
packaging: Apache-2.0 (npm/LICENSE-YoWASP.txt); @yowasp/runtime: ISC. picolibc: BSD-style licences. See
THIRD-PARTY-NOTICES.
