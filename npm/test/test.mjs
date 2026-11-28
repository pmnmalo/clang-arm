// The package's test: a Cortex-A9 bare-metal program (its vectors at 0, in the Zynq's OCM, as Silinx links a PS program)
// compiled and linked in WebAssembly, with picolibc (memcpy, strlen) and compiler-rt (a division: __aeabi_uidiv, the
// Cortex-A9 having no divide instruction in the ARM state); the ELF read back by llvm-readobj. Run in Node:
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
