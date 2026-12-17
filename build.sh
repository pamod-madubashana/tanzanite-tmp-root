#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
OUT_DIR="out"
mkdir -p "$OUT_DIR"

SYSROOT="${MUSL_SYSROOT:-/root/musl-sysroot}"
if [ -d /usr/include/aarch64-linux-musl ] && [ ! -e "$SYSROOT/usr/include" ]; then
  mkdir -p "$SYSROOT/usr"
  ln -sfn /usr/include/aarch64-linux-musl "$SYSROOT/usr/include"
  ln -sfn /usr/lib/aarch64-linux-musl "$SYSROOT/usr/lib"
fi

GCC_LIB_DIR="${GCC_LIB_DIR:-/usr/lib/gcc-cross/aarch64-linux-gnu/16}"
EXTRA=""
if [ -d "$GCC_LIB_DIR" ]; then
  EXTRA="-B $GCC_LIB_DIR/ -L $GCC_LIB_DIR/"
fi

build_one() {
  local offsets="$1"
  local out="$2"
  clang --target=aarch64-linux-musl --sysroot="$SYSROOT" $EXTRA -fuse-ld=lld \
    -O2 -std=gnu11 -static \
    -fno-stack-protector -fno-pic -ffunction-sections -fdata-sections \
    -I src -DTARGET_OFFSETS_H="\"$offsets\"" \
    src/timer.c -o "$out" \
    -Wl,--gc-sections -Wl,-s -Wl,--build-id=none -Wl,-z,norelro -pthread
  echo "built $out ($(stat -c%s "$out") bytes)"
}

build_one "devices/pudding-global/offsets.h" "$OUT_DIR/libtimer.so"
build_one "devices/pudding/offsets.h" "$OUT_DIR/libtimer-cn.so"
