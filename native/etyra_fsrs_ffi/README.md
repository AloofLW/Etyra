# `etyra_fsrs_ffi`

Thin C-FFI wrapper around the official [`open-spaced-repetition/fsrs-rs`](https://github.com/open-spaced-repetition/fsrs-rs) crate (`fsrs = "=6.6.2"`, BSD-3-Clause) implementing FSRS-6 (21-weight) offline parameter optimization, model evaluation (`log_loss`, `rmse_bins`), and cross-engine reference scheduling without `burn` or `flutter_rust_bridge`.

## Reproducible Build

```bash
# Full build: Rust tests + macOS host dylib + iOS device/sim XCFramework
tools/native/build_fsrs_ffi.sh

# Fast macOS host dylib only (for backend `flutter test` worktrees)
tools/native/build_fsrs_ffi.sh --host-only
```

Generated build outputs (`native/etyra_fsrs_ffi/target/` and `ios/Frameworks/EtyraFsrsFfi.xcframework/`) are ignored by Git and reproduced deterministically from `Cargo.toml` + `Cargo.lock`.
