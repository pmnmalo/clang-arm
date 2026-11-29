# clang-arm

LLVM's clang and lld built for WebAssembly (WASI) with the ARM back end only, and an ARM sysroot (clang's headers,
compiler-rt's builtins, picolibc) for the Cortex-A9 in the ARM state with no floating-point unit. Silinx uses it to compile
a Zynq's PS program (bare metal, in the on-chip memory) in the browser edition
([pmnmalo/Silinx#5904](https://github.com/pmnmalo/Silinx/issues/5904)).

It follows [YoWASP/clang](https://github.com/YoWASP/clang)'s recipe and its LLVM (llvmorg-22.1.0 with YoWASP's WASI patch),
and is run by [@yowasp/runtime](https://github.com/YoWASP/runtime-js). The npm package is `@silinx/clang-arm`.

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
`/usr/arm-none-eabi/include`, `libc.a`, `libm.a` and `libclang_rt.builtins.a` in `/usr/arm-none-eabi/lib`. The tools:
`clang`, `ld.lld`, `ar`, `ranlib`, `nm`, `objcopy`, `objdump`, `readobj`, `size`, `strip`.

## Build

`./build.sh [native sysroot wasi]` on Linux (x86-64), then `npm/`: `node prepare.mjs && npm install && npm run all`. The
versions are pinned in `build.sh`. `.github/workflows/build.yml` builds the package, tests it in Node
(`npm/test/test.mjs`), and on a `v*` tag (the LLVM's version and a build number: `v22.1.0-1`) publishes it as a release
and on npm, with provenance (trusted publishing, no token).

## Licence

LLVM: Apache License v2.0 with LLVM Exceptions (LICENSE). This repository's scripts are under the same licence. YoWASP's
packaging: Apache-2.0 (npm/LICENSE-YoWASP.txt); @yowasp/runtime: ISC. picolibc: BSD-style licences. See
THIRD-PARTY-NOTICES.
