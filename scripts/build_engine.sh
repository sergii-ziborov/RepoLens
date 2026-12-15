#!/usr/bin/env bash
# Cross-compiles the on-device Weavatrix engine for the current Xcode SDK.
# Analysis is linked into the app. Nothing is sent to a relay.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
CRATE="$PROJECT_ROOT/rust/weavatrix-device"
VENDOR="$PROJECT_ROOT/rust/vendor/weavatrix-rust"

if [[ -f "$HOME/.cargo/env" ]]; then
  # shellcheck disable=SC1090
  source "$HOME/.cargo/env"
fi
export PATH="$HOME/.cargo/bin:/opt/homebrew/bin:/usr/local/bin:$PATH"

if ! command -v cargo >/dev/null 2>&1; then
  echo "cargo is required to build the on-device Weavatrix engine." >&2
  exit 1
fi

resolve_engine() {
  if [[ -n "${WEAVATRIX_RUST_DIR:-}" && -f "${WEAVATRIX_RUST_DIR}/Cargo.toml" ]]; then
    printf '%s\n' "$WEAVATRIX_RUST_DIR"
    return
  fi
  local sibling="$PROJECT_ROOT/../weavatrix-rust"
  if [[ -f "$sibling/Cargo.toml" ]]; then
    (cd "$sibling" && pwd)
    return
  fi
  if [[ ! -f "$VENDOR/Cargo.toml" ]]; then
    mkdir -p "$(dirname "$VENDOR")"
    git clone --depth 1 https://github.com/sergii-ziborov/weavatrix-rust.git "$VENDOR"
  fi
  printf '%s\n' "$VENDOR"
}

ENGINE_SRC="$(resolve_engine)"
mkdir -p "$(dirname "$VENDOR")"
if [[ ! -e "$VENDOR" ]]; then
  ln -s "$ENGINE_SRC" "$VENDOR"
elif [[ -L "$VENDOR" ]]; then
  current="$(readlink "$VENDOR" || true)"
  if [[ "$current" != "$ENGINE_SRC" ]]; then
    ln -sfn "$ENGINE_SRC" "$VENDOR"
  fi
fi

PLATFORM_NAME="${PLATFORM_NAME:-iphonesimulator}"
case "$PLATFORM_NAME" in
  iphoneos)
    TARGET="aarch64-apple-ios"
    SDK="iphoneos"
    ;;
  iphonesimulator)
    TARGET="aarch64-apple-ios-sim"
    SDK="iphonesimulator"
    ;;
  *)
    echo "unsupported platform: $PLATFORM_NAME" >&2
    exit 1
    ;;
esac

if ! rustup target list --installed | grep -qx "$TARGET"; then
  rustup target add "$TARGET"
fi

export SDKROOT="${SDKROOT:-$(xcrun --sdk "$SDK" --show-sdk-path)}"
export IPHONEOS_DEPLOYMENT_TARGET="${IPHONEOS_DEPLOYMENT_TARGET:-18.0}"
export LIBGIT2_NO_VENDOR=0

export CARGO_TARGET_DIR="$PROJECT_ROOT/rust/target/$TARGET"

OUT_DIR="$PROJECT_ROOT/rust/out/$PLATFORM_NAME"
mkdir -p "$OUT_DIR"

echo "Building weavatrix-rust for $TARGET from $ENGINE_SRC"
cargo build --release --target "$TARGET" --manifest-path "$CRATE/Cargo.toml" --offline \
  || cargo build --release --target "$TARGET" --manifest-path "$CRATE/Cargo.toml"

cp "$CARGO_TARGET_DIR/$TARGET/release/libweavatrix_device.a" "$OUT_DIR/libweavatrix_device.a"
echo "Engine library: $OUT_DIR/libweavatrix_device.a"
