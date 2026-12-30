#!/bin/sh -ex
# clang-arm: LLVM's clang and lld built for WebAssembly (WASI) with the ARM back end only, for Silinx (pmnmalo/Silinx#5904:
# a Zynq's PS program, Cortex-A9 bare metal, compiled in the browser edition). YoWASP's recipe (YoWASP/clang's build.sh,
# its WASI patch of LLVM: patches/), the targets ARM instead of WebAssembly, and an ARM sysroot instead of WASI's:
#   1. a native LLVM (its tblgens, clang and lld, ARM only): the WASI build's tablegen, and the sysroot's compiler;
#   2. the sysroot (arm-prefix/usr): clang's resource headers, compiler-rt's builtins and picolibc for the Cortex-A9 in
#      the ARM state with no floating-point unit (-mfloat-abi=soft, the startup Silinx writes not turning the VFP on),
#      and for the Cortex-M3 and M4 in Thumb (Silinx's STM32 boards, pmnmalo/Silinx#6647: soft float, and the M4F's
#      hard float), and for the Raspberry Pi Pico's RP2040 (a Cortex-M0+, ARMv6-M) and the Pico 2's RP2350 (a Cortex-M33,
#      ARMv8-M Mainline) in Thumb, soft float (pmnmalo/Silinx#9231), each in its folder of lib/ (MULTILIBS);
#   3. clang and lld for WASI: one llvm-driver (clang, ld.lld, the binutils), its default target armv7a-none-eabi.
# The versions pinned below; every source fetched at its commit.
#   ./build.sh [native sysroot wasi]   (the stages to run, all by default; CI runs them as two jobs)

# pinned: {"kind":"tag","name":"LLVM (@silinx/clang-arm)","repo":"llvm/llvm-project","match":"LLVM_VERSION=(?<tag>[\\d.]+)","prefix":"llvmorg-"}
LLVM_REPO=https://github.com/llvm/llvm-project
LLVM_REF=8bd1f7f0e77138b8a5a310dd1d74e74510aa32a3
LLVM_VERSION=23.1.8
# pinned: {"kind":"tag","name":"picolibc","repo":"picolibc/picolibc","match":"PICOLIBC_TAG=(?<tag>[\\d.]+)"}
PICOLIBC_REPO=https://github.com/picolibc/picolibc
PICOLIBC_TAG=1.8.12
PICOLIBC_REF=2ae376c6cdf4fef90ca2388ecf7a07457fa63cff
# (the one YoWASP's recipe has; its Linux x86-64 archive's SHA-256)
WASI_VER=29
WASI_SHA256=87d1d1a2879d139cdc624b968efad3d4a97b8078cdff95e63ac88ecafd1a0171

STAGES=${*:-native sysroot wasi}
has() { case " $STAGES " in *" $1 "*) return 0 ;; esac; return 1; }
TARGET=armv7a-none-eabi
# (compiler-rt's builtins know the architecture as armv7, not armv7a: the same ARMv7-A with -mcpu=cortex-a9)
RT_TARGET=armv7-none-eabi
ARM_FLAGS="-mcpu=cortex-a9 -marm -mfloat-abi=soft"
HERE=$(pwd)

fetch() { # <dir> <repo> <commit>
  if ! [ -d "$1/.git" ]; then git init -q "$1" && git -C "$1" remote add origin "$2"; fi
  git -C "$1" fetch -q --depth 1 origin "$3" && git -C "$1" checkout -q --detach FETCH_HEAD
  test "$(git -C "$1" rev-parse HEAD)" = "$3"
}
fetch llvm-src $LLVM_REPO $LLVM_REF
# (LLVM's own source and patches/*.patch, each said in its header)
for p in $HERE/patches/*.patch; do git -C llvm-src apply --reverse --check "$p" 2>/dev/null || git -C llvm-src apply "$p"; done   # (applied once; one that no longer applies fails the build)
fetch picolibc-src $PICOLIBC_REPO $PICOLIBC_REF
export SOURCE_DATE_EPOCH=$(git -C llvm-src log -1 --format=%ct)

WASI_SDK=wasi-sdk-${WASI_VER}.0-x86_64-linux
if has wasi && ! [ -d ${WASI_SDK} ]; then
  curl -fsSL -o wasi-sdk.tar.gz https://github.com/WebAssembly/wasi-sdk/releases/download/wasi-sdk-${WASI_VER}/${WASI_SDK}.tar.gz
  echo "${WASI_SHA256}  wasi-sdk.tar.gz" | sha256sum -c -
  tar xzf wasi-sdk.tar.gz && rm wasi-sdk.tar.gz
fi
WASI_SDK_PATH=$HERE/${WASI_SDK}

# ---- 1. the native LLVM: tblgens, clang, lld (ARM only)
if has native && ! [ -x native-build/bin/clang -a -x native-build/bin/ld.lld -a -x native-build/bin/llvm-ar ]; then
  cmake -G Ninja -B native-build -S llvm-src/llvm \
    -DLLVM_CCACHE_BUILD=ON \
    -DCMAKE_BUILD_TYPE=Release \
    -DLLVM_TARGETS_TO_BUILD=ARM \
    -DLLVM_DEFAULT_TARGET_TRIPLE=${TARGET} \
    -DLLVM_ENABLE_PROJECTS="clang;lld" \
    -DLLVM_INCLUDE_TESTS=OFF -DLLVM_INCLUDE_EXAMPLES=OFF -DLLVM_INCLUDE_BENCHMARKS=OFF -DLLVM_INCLUDE_DOCS=OFF \
    -DCLANG_INCLUDE_TESTS=OFF -DCLANG_ENABLE_ARCMT=OFF -DCLANG_ENABLE_STATIC_ANALYZER=OFF
  cmake --build native-build --target llvm-tblgen clang-tblgen clang lld llvm-ar llvm-ranlib llvm-nm llvm-objcopy llvm-strip llvm-readobj clang-resource-headers
fi
NATIVE=$HERE/native-build/bin

# ---- 2. the sysroot: clang's headers (its resource directory, /usr), and compiler-rt's builtins and picolibc
# (/usr/arm-none-eabi) for each multilib of MULTILIBS: its folder under lib/ (the Cortex-A9's at lib/ itself, where
# Silinx's Zynq PS links them), clang's target, compiler-rt's (its architecture's name: armv7, armv7m, armv7em, armv6m, armv8m.main), its
# flags and its CPU for meson; picolibc's headers are the same for each (checked), installed once.
#   .                      the Zynq's Cortex-A9, ARM state, soft float (as before: unchanged)
#   thumb/v7-m/nofp        a Cortex-M3 (the Blue Pill's STM32F103), Thumb, soft float
#   thumb/v7e-m/nofp       a Cortex-M4 (the Nucleo-F401RE's STM32F401), Thumb, soft float
#   thumb/v7e-m+fp/hard    a Cortex-M4F with its FPU, Thumb, the hard-float ABI
#   thumb/v6-m/nofp        a Cortex-M0+ (the Raspberry Pi Pico's RP2040), Thumb-1, soft float (it has no FPU)
#   thumb/v8-m.main/nofp   a Cortex-M33 (the Raspberry Pi Pico 2's RP2350), Thumb, soft float
MULTILIBS="
.|${TARGET}|${RT_TARGET}|${ARM_FLAGS}|cortex-a9
thumb/v7-m/nofp|thumbv7m-none-eabi|armv7m-none-eabi|-mcpu=cortex-m3 -mthumb -mfloat-abi=soft|cortex-m3
thumb/v7e-m/nofp|thumbv7em-none-eabi|armv7em-none-eabi|-mcpu=cortex-m4 -mthumb -mfloat-abi=soft|cortex-m4
thumb/v7e-m+fp/hard|thumbv7em-none-eabihf|armv7em-none-eabihf|-mcpu=cortex-m4 -mthumb -mfloat-abi=hard -mfpu=fpv4-sp-d16|cortex-m4
thumb/v6-m/nofp|thumbv6m-none-eabi|armv6m-none-eabi|-mcpu=cortex-m0plus -mthumb -mfloat-abi=soft|cortex-m0plus
thumb/v8-m.main/nofp|thumbv8m.main-none-eabi|armv8m.main-none-eabi|-mcpu=cortex-m33 -mthumb -mfloat-abi=soft|cortex-m33
"
SYSROOT=$HERE/arm-prefix/usr
if has sysroot; then
rm -rf arm-prefix && mkdir -p $SYSROOT/arm-none-eabi/lib
cp -r native-build/lib/clang/*/include $SYSROOT/include

# one multilib: <folder> <clang's target> <compiler-rt's target> <flags> <cpu>
multilib() {
  dir=$1; target=$2; rt_target=$3; flags=$4; cpu=$5
  key=$(echo "$dir" | tr '/.+' '___')
  lib=$SYSROOT/arm-none-eabi/lib/$dir
  mkdir -p "$lib"
  rm -rf "builtins-build-$key"
  cmake -G Ninja -B "builtins-build-$key" -S llvm-src/compiler-rt \
    -DCMAKE_SYSTEM_NAME=Generic -DCMAKE_TRY_COMPILE_TARGET_TYPE=STATIC_LIBRARY \
    -DCMAKE_C_COMPILER=$NATIVE/clang -DCMAKE_ASM_COMPILER=$NATIVE/clang -DCMAKE_AR=$NATIVE/llvm-ar -DCMAKE_NM=$NATIVE/llvm-nm -DCMAKE_RANLIB=$NATIVE/llvm-ranlib \
    -DCMAKE_C_COMPILER_TARGET=${rt_target} -DCMAKE_ASM_COMPILER_TARGET=${rt_target} \
    -DCMAKE_C_FLAGS="${flags} -O2 -ffunction-sections -fdata-sections" -DCMAKE_ASM_FLAGS="${flags}" \
    -DLLVM_CMAKE_DIR=$HERE/native-build/lib/cmake/llvm \
    -DCOMPILER_RT_BAREMETAL_BUILD=ON -DCOMPILER_RT_DEFAULT_TARGET_ONLY=ON -DCOMPILER_RT_BUILD_BUILTINS=ON \
    -DCOMPILER_RT_BUILD_SANITIZERS=OFF -DCOMPILER_RT_BUILD_XRAY=OFF -DCOMPILER_RT_BUILD_LIBFUZZER=OFF -DCOMPILER_RT_BUILD_PROFILE=OFF \
    -DCOMPILER_RT_BUILD_MEMPROF=OFF -DCOMPILER_RT_BUILD_ORC=OFF -DCOMPILER_RT_BUILD_CTX_PROFILE=OFF -DCOMPILER_RT_INCLUDE_TESTS=OFF \
    -DCOMPILER_RT_OS_DIR=baremetal -DLLVM_ENABLE_PER_TARGET_RUNTIME_DIR=OFF
  cmake --build "builtins-build-$key"
  RT=$(find "builtins-build-$key" -name 'libclang_rt.builtins*.a' | head -1)
  test -n "$RT" || { echo "compiler-rt made no builtins library for $dir"; exit 1; }
  cp "$RT" "$lib/libclang_rt.builtins.a"

  cat >"picolibc-cross-$key.txt" <<END
[binaries]
c = ['$NATIVE/clang', '--target=${target}', $(for f in ${flags}; do printf "'%s', " $f; done)'-nostdlib']
c_ld = 'lld'
ar = '$NATIVE/llvm-ar'
nm = '$NATIVE/llvm-nm'
strip = '$NATIVE/llvm-strip'
[host_machine]
system = 'none'
cpu_family = 'arm'
cpu = '${cpu}'
endian = 'little'
[properties]
skip_sanity_check = true
END
  rm -rf "picolibc-build-$key" "picolibc-prefix-$key"
  meson setup "picolibc-build-$key" picolibc-src --cross-file "picolibc-cross-$key.txt" \
    -Dmultilib=false -Dpicocrt=false -Dsemihost=false -Dtests=false -Dspecsdir=none \
    -Dthread-local-storage=false \
    -Dprefix=$HERE/picolibc-prefix-$key -Dincludedir=include -Dlibdir=lib
  ninja -C "picolibc-build-$key" install
  # (no thread-local storage: a bare-metal program, whose startup sets none up)
  cp -R $HERE/picolibc-prefix-$key/lib/. "$lib/"
  if [ -d $SYSROOT/arm-none-eabi/include ]; then
    diff -r $SYSROOT/arm-none-eabi/include $HERE/picolibc-prefix-$key/include || { echo "picolibc's headers for $dir differ from the first multilib's"; exit 1; }
  else
    cp -r $HERE/picolibc-prefix-$key/include $SYSROOT/arm-none-eabi/include
  fi
}

echo "$MULTILIBS" | while IFS='|' read -r dir target rt_target flags cpu; do
  test -n "$dir" || continue
  multilib "$dir" "$target" "$rt_target" "$flags" "$cpu"
done
# (the sysroot's files only: each multilib's libc.a, libm.a and builtins, the headers)
find $SYSROOT/arm-none-eabi/lib -name '*.a' | sort
echo "${LLVM_VERSION}" > arm-prefix/llvm-version
fi

# ---- 3. clang and lld for WASI
has wasi || exit 0
WASI_TARGET="wasm32-wasip1"
WASI_CFLAGS="--sysroot ${WASI_SDK_PATH}/share/wasi-sysroot -mcpu=lime1 -D_WASI_EMULATED_MMAN -flto"
WASI_LDFLAGS="--sysroot ${WASI_SDK_PATH}/share/wasi-sysroot -lwasi-emulated-mman -Wl,--max-memory=4294967296 -Wl,-z,stack-size=8388608,--stack-first -flto -Wl,--strip-all"
cat >Toolchain-WASI.cmake <<END
set(CMAKE_SYSTEM_NAME WASI)
set(CMAKE_SYSTEM_VERSION 1)
set(CMAKE_SYSTEM_PROCESSOR wasm32)
set(CMAKE_FIND_ROOT_PATH_MODE_PROGRAM NEVER)
set(CMAKE_FIND_ROOT_PATH_MODE_LIBRARY ONLY)
set(CMAKE_FIND_ROOT_PATH_MODE_INCLUDE ONLY)
set(CMAKE_FIND_ROOT_PATH_MODE_PACKAGE ONLY)
set(CMAKE_C_COMPILER ${WASI_SDK_PATH}/bin/clang)
set(CMAKE_C_COMPILER_TARGET ${WASI_TARGET})
set(CMAKE_CXX_COMPILER ${WASI_SDK_PATH}/bin/clang++)
set(CMAKE_CXX_COMPILER_TARGET ${WASI_TARGET})
set(CMAKE_LINKER ${WASI_SDK_PATH}/bin/wasm-ld)
set(CMAKE_AR ${WASI_SDK_PATH}/bin/ar)
set(CMAKE_RANLIB ${WASI_SDK_PATH}/bin/ranlib)
set(CMAKE_C_FLAGS "${WASI_CFLAGS}")
set(CMAKE_CXX_FLAGS "${WASI_CFLAGS}")
set(CMAKE_EXE_LINKER_FLAGS "${WASI_LDFLAGS}")
END
# (the tools YoWASP's build leaves out, left out; its binutils kept: ar, nm, objcopy, objdump, readobj, size)
OFF_TOOLS="BUGPOINT BUGPOINT_PASSES DSYMUTIL DXIL_DIS GOLD LLC LLI LLVM_AS LLVM_AS_FUZZER LLVM_BCANALYZER LLVM_CAT LLVM_CFI_VERIFY
  LLVM_CONFIG LLVM_COV LLVM_CVTRES LLVM_CXXDUMP LLVM_CXXMAP LLVM_C_TEST LLVM_DEBUGINFOD LLVM_DEBUGINFOD_FIND LLVM_DEBUGINFO_ANALYZER
  LLVM_DIFF LLVM_DIS LLVM_DIS_FUZZER LLVM_DLANG_DEMANGLE_FUZZER LLVM_DWARFUTIL LLVM_DWP LLVM_EXEGESIS LLVM_EXTRACT LLVM_GSYMUTIL
  LLVM_IFS LLVM_ISEL_FUZZER LLVM_ITANIUM_DEMANGLE_FUZZER LLVM_JITLINK LLVM_JITLISTENER LLVM_LIBTOOL_DARWIN LLVM_LINK LLVM_LIPO
  LLVM_LTO2 LLVM_LTO LLVM_MCA LLVM_MC_ASSEMBLE_FUZZER LLVM_MC LLVM_MC_DISASSEMBLE_FUZZER LLVM_MICROSOFT_DEMANGLE_FUZZER LLVM_ML
  LLVM_MODEXTRACT LLVM_MT LLVM_OPT_FUZZER LLVM_OPT_REPORT LLVM_PDBUTIL LLVM_PROFDATA LLVM_PROFGEN LLVM_RC LLVM_READTAPI LLVM_REDUCE
  LLVM_REMARKUTIL LLVM_RTDYLD LLVM_RUST_DEMANGLE_FUZZER LLVM_SHLIB LLVM_SIM LLVM_SPECIAL_CASE_LIST_FUZZER LLVM_SPLIT LLVM_STRESS
  LLVM_STRINGS LLVM_TLI_CHECKER LLVM_UNDNAME LLVM_XRAY LLVM_YAML_NUMERIC_PARSER_FUZZER LLVM_YAML_PARSER_FUZZER LTO OBJ2YAML OPT
  OPT_VIEWER REDUCE_CHUNK_LIST REMARKS_SHLIB SANCOV SANSTATS SPIRV_TOOLS VERIFY_USELISTORDER VFABI_DEMANGLE_FUZZER XCODE_TOOLCHAIN YAML2OBJ
  LLVM_CXXFILT LLVM_DWARFDUMP LLVM_SYMBOLIZER"
cmake -G Ninja -B llvm-build -S llvm-src/llvm \
  -DCMAKE_TOOLCHAIN_FILE=$HERE/Toolchain-WASI.cmake \
  -DLLVM_CCACHE_BUILD=ON -DLLVM_PARALLEL_LINK_JOBS=1 \
  -DLLVM_NATIVE_TOOL_DIR=$NATIVE \
  -DCMAKE_BUILD_TYPE=MinSizeRel \
  -DLLVM_ENABLE_ASSERTIONS=OFF \
  -DLLVM_BUILD_SHARED_LIBS=OFF -DLLVM_ENABLE_PIC=OFF -DLLVM_BUILD_STATIC=ON -DLLVM_ENABLE_THREADS=OFF \
  -DLLVM_BUILD_RUNTIME=OFF -DLLVM_BUILD_TOOLS=OFF -DLLVM_INCLUDE_UTILS=OFF -DLLVM_BUILD_UTILS=OFF -DLLVM_INCLUDE_RUNTIMES=OFF \
  -DLLVM_INCLUDE_EXAMPLES=OFF -DLLVM_INCLUDE_TESTS=OFF -DLLVM_INCLUDE_BENCHMARKS=OFF -DLLVM_INCLUDE_DOCS=OFF \
  -DLLVM_TARGETS_TO_BUILD=ARM \
  -DLLVM_DEFAULT_TARGET_TRIPLE=${TARGET} \
  $(for t in $OFF_TOOLS; do printf -- '-DLLVM_TOOL_%s_BUILD=OFF ' $t; done) \
  -DLLVM_TOOL_LLVM_DRIVER_BUILD=ON -DLLVM_TOOL_LLVM_AR_BUILD=ON -DLLVM_TOOL_LLVM_NM_BUILD=ON -DLLVM_TOOL_LLVM_OBJCOPY_BUILD=ON \
  -DLLVM_TOOL_LLVM_OBJDUMP_BUILD=ON -DLLVM_TOOL_LLVM_READOBJ_BUILD=ON -DLLVM_TOOL_LLVM_SIZE_BUILD=ON \
  -DLLVM_ENABLE_PROJECTS="clang;lld" \
  -DCLANG_ENABLE_ARCMT=OFF -DCLANG_ENABLE_STATIC_ANALYZER=OFF -DCLANG_INCLUDE_TESTS=OFF -DCLANG_BUILD_TOOLS=OFF \
  -DCLANG_TOOL_CLANG_SCAN_DEPS_BUILD=OFF -DCLANG_TOOL_CLANG_INSTALLAPI_BUILD=OFF -DCLANG_BUILD_EXAMPLES=OFF -DCLANG_INCLUDE_DOCS=OFF \
  -DCLANG_LINKS_TO_CREATE="clang" \
  -DLLD_BUILD_TOOLS=OFF \
  -DDEFAULT_SYSROOT=/usr/arm-none-eabi \
  -DCLANG_RESOURCE_DIR=/usr
cmake --build llvm-build --target llvm-driver -- -k 0   # (-k 0: a file that does not compile stops no other, so one run shows them all)
ls -l llvm-build/bin/llvm
