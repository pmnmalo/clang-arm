# Changelog

What changed in each version of @silinx/clang-arm. Its versions are LLVM's and a build number (`23.1.8-1`), tagged
`v23.1.8-1`; a tag's CI run publishes it.

## 23.1.8-1

- **LLVM 23.1.8** ([pmnmalo/Silinx#11271](https://github.com/pmnmalo/Silinx/issues/11271)), 22.1.0 before: from LLVM's own
  source, with YoWASP's WASI patch ported to it (`patches/llvm-wasi.patch`, which says what is Silinx's in it), as YoWASP has
  no LLVM 23. picolibc (1.8.12) and wasi-sdk (29) are the same.
- An error's message has no color codes, as before: LLVM 23 would colour it, taking the WebAssembly host's streams for a
  terminal.
  The package's test checks it.
- Software floating point takes about half the cycles on the Cortex-M3, M4 and A9: compiler-rt's new routines.
- The build checks wasi-sdk's archive by its SHA-256, and the notices name what else is linked into the tools.

## 22.1.0-6

- **Thumb multilibs for the Cortex-M0+ and Cortex-M33** ([pmnmalo/Silinx#9231](https://github.com/pmnmalo/Silinx/issues/9231),
  C programs on its Raspberry Pi Pico boards): `MULTILIBS` gains `thumb/v6-m/nofp` (a Cortex-M0+, the Pico's RP2040:
  ARMv6-M, Thumb-1, no FPU) and `thumb/v8-m.main/nofp` (a Cortex-M33, the Pico 2's RP2350: ARMv8-M Mainline, soft float),
  each with its compiler-rt builtins and picolibc. The package's test links its program with each and checks each
  multilib's libraries' architecture and Thumb by their build attributes. The other multilibs are unchanged.

## 22.1.0-5

- **Thumb multilibs for the Cortex-M3 and Cortex-M4** ([pmnmalo/Silinx#7037](https://github.com/pmnmalo/Silinx/issues/7037),
  for its STM32 boards, [#6647](https://github.com/pmnmalo/Silinx/issues/6647)): `build.sh`'s sysroot stage builds
  compiler-rt's builtins and picolibc for each multilib of `MULTILIBS`, in its folder of `/usr/arm-none-eabi/lib`:
  `thumb/v7-m/nofp` (a Cortex-M3), `thumb/v7e-m/nofp` (a Cortex-M4, soft float) and `thumb/v7e-m+fp/hard` (a Cortex-M4F,
  its FPU and the hard-float ABI). Each multilib's `libc.a`, `libm.a` and `libclang_rt.builtins.a` sit in its folder;
  picolibc's headers are the same for all of them (the build checks it) and installed once. The Cortex-A9's libraries
  stay in `/usr/arm-none-eabi/lib`, unchanged. The package's test links a program with floating point, `sqrtf`,
  `snprintf` and a 64-bit division with each Thumb multilib, and checks its libraries' build attributes (an M profile's,
  Thumb-2).

## 22.1.0-4 and before

The first releases: clang and lld in WebAssembly with the ARM back end only, and the Cortex-A9's sysroot (compiler-rt's
builtins, picolibc), for a Zynq's PS program in Silinx ([pmnmalo/Silinx#5904](https://github.com/pmnmalo/Silinx/issues/5904)).
Their notes are on their GitHub releases.
