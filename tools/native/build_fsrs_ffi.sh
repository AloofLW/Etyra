#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/../.." && pwd)"
CRATE_DIR="$ROOT_DIR/native/etyra_fsrs_ffi"
XCFRAMEWORK_OUT="$ROOT_DIR/ios/Frameworks/EtyraFsrsFfi.xcframework"
SIM_FAT_DIR="$CRATE_DIR/target/ios-sim-universal/release"
HOST_ONLY=0
if [[ "${1:-}" == "--host-only" ]]; then
  HOST_ONLY=1
fi

export PATH="$HOME/.cargo/bin:$PATH"

echo "=== 1. Running Rust unit tests ==="
cargo test --manifest-path "$CRATE_DIR/Cargo.toml"

echo "=== 2. Building macOS host dylib (for flutter test FFI) ==="
cargo build --manifest-path "$CRATE_DIR/Cargo.toml" --release

if [[ "$HOST_ONLY" -eq 1 ]]; then
  ls -lh "$CRATE_DIR/target/release/libetyra_fsrs_ffi.dylib"
  exit 0
fi

echo "=== 3. Building iOS device staticlib (aarch64-apple-ios) ==="
IPHONEOS_DEPLOYMENT_TARGET=17.0 cargo build \
  --manifest-path "$CRATE_DIR/Cargo.toml" \
  --release \
  --target aarch64-apple-ios

echo "=== 4. Building iOS simulator staticlibs (x86_64-apple-ios + aarch64-apple-ios-sim) ==="
IPHONEOS_DEPLOYMENT_TARGET=17.0 cargo build \
  --manifest-path "$CRATE_DIR/Cargo.toml" \
  --release \
  --target x86_64-apple-ios

IPHONEOS_DEPLOYMENT_TARGET=17.0 cargo build \
  --manifest-path "$CRATE_DIR/Cargo.toml" \
  --release \
  --target aarch64-apple-ios-sim

mkdir -p "$SIM_FAT_DIR"
lipo -create \
  "$CRATE_DIR/target/x86_64-apple-ios/release/libetyra_fsrs_ffi.a" \
  "$CRATE_DIR/target/aarch64-apple-ios-sim/release/libetyra_fsrs_ffi.a" \
  -output "$SIM_FAT_DIR/libetyra_fsrs_ffi.a"

echo "=== 5. Creating EtyraFsrsFfi.xcframework ==="
rm -rf "$XCFRAMEWORK_OUT"
mkdir -p "$(dirname "$XCFRAMEWORK_OUT")"
xcodebuild -create-xcframework \
  -library "$CRATE_DIR/target/aarch64-apple-ios/release/libetyra_fsrs_ffi.a" \
  -headers "$CRATE_DIR/include" \
  -library "$SIM_FAT_DIR/libetyra_fsrs_ffi.a" \
  -headers "$CRATE_DIR/include" \
  -output "$XCFRAMEWORK_OUT"

echo "=== 6. Artifact sizes ==="
ls -lh \
  "$CRATE_DIR/target/release/libetyra_fsrs_ffi.dylib" \
  "$CRATE_DIR/target/aarch64-apple-ios/release/libetyra_fsrs_ffi.a" \
  "$SIM_FAT_DIR/libetyra_fsrs_ffi.a"
du -sh "$XCFRAMEWORK_OUT"
