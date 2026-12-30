// The package's test: a Cortex-A9 bare-metal program (its vectors at 0, in the Zynq's OCM, as Silinx links a PS program)
// compiled and linked in WebAssembly, with picolibc (memcpy, strlen) and compiler-rt (a division: __aeabi_uidiv, the
// Cortex-A9 having no divide instruction in the ARM state); the ELF read back by llvm-readobj. Then, for each Thumb
// multilib (a Cortex-M3, a Cortex-M4 soft float and hard float, as Silinx's STM32 boards link them; the Pico's Cortex-M0+
// and the Pico 2's Cortex-M33, pmnmalo/Silinx#9231), a program with floating point, sqrtf, snprintf and a 64-bit division
// linked with its folder's picolibc and compiler-rt, their libraries' build attributes those of a microcontroller of its
// architecture in Thumb. Run in Node:
//   node test/test.mjs [<the package's folder>]
import assert from 'node:assert/strict';
import path from 'node:path';
import { pathToFileURL } from 'node:url';
const dir = path.resolve(process.argv[2] || '.');
const { runClang, commands, version } = await import(pathToFileURL(path.join(dir, 'gen/bundle.js')).href);
const FLAGS = ['--target=armv7a-none-eabi', '-mcpu=cortex-a9', '-marm', '-mfloat-abi=soft', '-O2', '-g', '-Wall', '-ffreestanding'];
const files = {
  'startup.S': '  .syntax unified\n  .arm\n  .section .vectors, "ax"\n  .global _start\n_start:\n  b _reset\n  .rept 7\n  b .\n  .endr\n  .text\n_reset:\n  cpsid if, #0x13\n  ldr sp, =__stack_top\n  bl main\n1: wfe\n  b 1b\n',
  'main.c': '#include <stdint.h>\n#include <string.h>\nstruct s { char t[256]; };\nvolatile uint32_t out;\nstruct s a = { "Silinx" };\nint main(void) {\n  struct s b; memcpy(&b, &a, sizeof b);\n  uint32_t n = (uint32_t)strlen(b.t) + out;\n  out = 1000000u / (n | 1u);\n  return 0;\n}\n',
  'link.ld': 'ENTRY(_start)\nMEMORY { OCM (rwx) : ORIGIN = 0x00000000, LENGTH = 0x30000 }\nSECTIONS {\n  .text : { KEEP(*(.vectors)) *(.text*) *(.rodata*) } > OCM\n  .data : { *(.data*) } > OCM\n  .bss (NOLOAD) : { *(.bss*) *(COMMON) } > OCM\n  __stack_top = ORIGIN(OCM) + LENGTH(OCM);\n}\n',
};
const t0 = Date.now();
let out = '';
const stderr = (b) => { if (b) out += new TextDecoder().decode(b); };
// (a step that fails says the tool's messages)
const step = async (what, run) => {
  try { return await run(); } catch (e) { console.error(`${what}: exit ${e.code}\n${out}`); process.exit(1); }
};
let tree = await step('clang startup.S', () => runClang(['clang', ...FLAGS, '-c', 'startup.S', '-o', 'startup.o'], files, { stderr }));
tree = await step('clang main.c', () => runClang(['clang', ...FLAGS, '-c', 'main.c', '-o', 'main.o'], tree, { stderr }));
tree = await step('ld.lld', () => commands['ld.lld'](['-T', 'link.ld', 'startup.o', 'main.o', '-L/usr/arm-none-eabi/lib', '--start-group', '-lc', '-lclang_rt.builtins', '--end-group', '-o', 'prog.elf'], tree, { stderr }));
assert.equal(out, '', 'no message');
// (a header with __has_include last, <stdint.h>: its output closed with no error, patches/llvm-wasi-close-errno.patch)
for (const [name, text] of [['stdint.c', '#include <stdint.h>\nuint32_t f(uint32_t a) { return a / 3u; }\n'], ['has.c', '#if __has_include(<no_such_header.h>)\n#endif\nint g(int a) { return a + 1; }\n']]) {
  const t = await step(`clang ${name}`, () => runClang(['clang', ...FLAGS, '-c', name, '-o', 'x.o'], { [name]: text }, { stderr }));
  assert.ok(t['x.o'] instanceof Uint8Array && t['x.o'].length > 0, name);
}
assert.equal(out, '', 'no message');
let txt = '';
await commands.readobj(['--file-headers', '--sections', '--symbols', 'prog.elf'], tree, { stdout: (b) => { if (b) txt += new TextDecoder().decode(b); } });
assert.match(txt, /Format: elf32-littlearm/);
assert.match(txt, /Machine: EM_ARM/);
assert.match(txt, /Entry: 0x0\b/);
for (const sym of ['_start', 'main', 'memcpy', 'strlen', '__aeabi_uidiv']) assert.match(txt, new RegExp(`Name: ${sym} `), sym);
console.log(`@silinx/clang-arm ${version}: a Cortex-A9 program compiled and linked in ${Date.now() - t0} ms; its ELF's entry 0, memcpy, strlen and __aeabi_uidiv linked`);

// the Thumb multilibs: their folder, clang's target and flags, the helpers soft float links, their libraries' architecture
// and Thumb ISA as llvm-readobj names their build attributes (Tag_CPU_arch: the Cortex-M0+'s ARMv6S-M, ARMv6-M with SVC;
// Tag_THUMB_ISA_use: an ARMv8-M's "Permitted", its Thumb derived from its architecture)
const THUMB = [
  ['thumb/v7-m/nofp', ['--target=thumbv7m-none-eabi', '-mcpu=cortex-m3', '-mthumb', '-mfloat-abi=soft'], true, /ARM v7\b/, /Thumb-2/],
  ['thumb/v7e-m/nofp', ['--target=thumbv7em-none-eabi', '-mcpu=cortex-m4', '-mthumb', '-mfloat-abi=soft'], true, /ARM v7E-M/, /Thumb-2/],
  ['thumb/v7e-m+fp/hard', ['--target=thumbv7em-none-eabihf', '-mcpu=cortex-m4', '-mthumb', '-mfloat-abi=hard', '-mfpu=fpv4-sp-d16'], false, /ARM v7E-M/, /Thumb-2/],
  ['thumb/v6-m/nofp', ['--target=thumbv6m-none-eabi', '-mcpu=cortex-m0plus', '-mthumb', '-mfloat-abi=soft'], true, /ARM v6S?-M/, /Thumb-1/],
  ['thumb/v8-m.main/nofp', ['--target=thumbv8m.main-none-eabi', '-mcpu=cortex-m33', '-mthumb', '-mfloat-abi=soft'], true, /ARM v8-M Mainline/, /Permitted/],
];
const thumb = {
  'm.c': '#include <stdint.h>\n#include <stdio.h>\n#include <math.h>\nextern uint32_t _estack;\nint main(void);\n'
    + 'void reset(void) { main(); for (;;) { } }\n'
    + '__attribute__((section(".isr_vector"), used)) void (* const vectors[])(void) = { (void (*)(void)) &_estack, reset };\n'
    + 'volatile float x = 2.0f; volatile uint64_t big = 12345678901234ull; char buf[32];\n'
    + 'int main(void) { float r = sqrtf(x) * expf(x) * 1.5f; snprintf(buf, sizeof buf, "%d %lu", (int) (r * 100), (unsigned long) (big / 1000u)); return 0; }\n',
  'm.ld': 'ENTRY(reset)\nMEMORY { FLASH (rx) : ORIGIN = 0x08000000, LENGTH = 512K\n RAM (rwx) : ORIGIN = 0x20000000, LENGTH = 96K }\n'
    + 'SECTIONS {\n  .isr_vector : { KEEP(*(.isr_vector)) } > FLASH\n  .text : { *(.text*) *(.rodata*) } > FLASH\n'
    + '  /DISCARD/ : { *(.ARM.exidx*) }\n  .data : { *(.data*) } > RAM AT > FLASH\n  .bss (NOLOAD) : { *(.bss*) *(COMMON) } > RAM\n'
    + '  _estack = ORIGIN(RAM) + LENGTH(RAM);\n}\n',
};
for (const [dir, flags, soft, arch, isa] of THUMB) {
  const lib = `/usr/arm-none-eabi/lib/${dir}`;
  let t = await step(`clang m.c (${dir})`, () => runClang(['clang', ...flags, '-O2', '-Wall', '-ffreestanding', '-c', 'm.c', '-o', 'm.o'], thumb, { stderr }));
  t = await step(`ld.lld (${dir})`, () => commands['ld.lld'](['-T', 'm.ld', 'm.o', `-L${lib}`, '--start-group', '-lc', '-lm', '-lclang_rt.builtins', '--end-group', '-o', 'm.elf'], t, { stderr }));
  assert.equal(out, '', `${dir}: no message`);
  let syms = '';
  await commands.readobj(['--symbols', 'm.elf'], t, { stdout: (b) => { if (b) syms += new TextDecoder().decode(b); } });
  // (libm's expf on each; its sqrtf on soft float, the FPU's VSQRT.F32 on hard float: no call)
  for (const sym of ['expf', 'snprintf', '__aeabi_uldivmod', ...(soft ? ['sqrtf', '__aeabi_fmul'] : [])]) assert.match(syms, new RegExp(`Name: ${sym} `), `${dir}: ${sym}`);
  if (!soft) for (const sym of ['__aeabi_fmul', 'sqrtf']) assert.doesNotMatch(syms, new RegExp(`Name: ${sym} `), `${dir}: the FPU's, not ${sym}`);
  for (const a of ['libc.a', 'libm.a', 'libclang_rt.builtins.a']) {
    let attrs = '';
    await commands.readobj(['--arch-specific', `${lib}/${a}`], {}, { stdout: (b) => { if (b) attrs += new TextDecoder().decode(b); } });
    assert.match(attrs, /Microcontroller/, `${dir}/${a}: an M profile's`);
    assert.match(attrs, arch, `${dir}/${a}: its architecture, ${arch}`);
    assert.match(attrs, isa, `${dir}/${a}: its Thumb, ${isa}`);
  }
}
console.log(`@silinx/clang-arm ${version}: the Thumb multilibs (${THUMB.map(([d]) => d).join(', ')}) linked a program with floating point, sqrtf, expf, snprintf and a 64-bit division`);

// (an error by its file and line, with no color codes: Silinx reads it)
let failed;
out = '';
try { await runClang(['clang', ...THUMB[0][1], '-c', 'bad.c', '-o', 'x.o'], { 'bad.c': 'int f(void) {\n  return x;\n}\n' }, { stderr }); } catch (e) { failed = e; }
assert.equal(failed?.code, 1, 'an error of the program ends with 1');
assert.match(out, /^bad\.c:2:10: error: use of undeclared identifier 'x'\n/);
