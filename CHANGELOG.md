# Changelog

What changed in each version of @silinx/clang-arm. Its versions are LLVM's and a build number (`22.1.0-5`), tagged
`v22.1.0-5`; a tag's CI run publishes it.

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
