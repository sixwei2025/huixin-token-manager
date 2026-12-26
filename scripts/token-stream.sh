#!/bin/bash
# Sourced from scripts/build.sh. Link Zstandard statically so installs need no Homebrew.
ZSTD_ROOT="${ZSTD_ROOT:-/opt/homebrew/opt/zstd}"
[[ -f "$ZSTD_ROOT/lib/libzstd.a" ]] || { echo "请安装 zstd 或设置 ZSTD_ROOT"; exit 1; }
xcrun clang -O3 -fblocks -target arm64-apple-macosx14.0 -I"$ZSTD_ROOT/include" -c "$ROOT/Sources/TokenStream.c" -o "$ROOT/build/TokenStream.o"
TOKEN_FLAGS=(-import-objc-header "$ROOT/Sources/TokenStream.h" "$ROOT/build/TokenStream.o" "$ZSTD_ROOT/lib/libzstd.a" -lsqlite3)
