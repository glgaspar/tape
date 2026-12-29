#!/bin/sh
# Builds tape and installs it in ~/.local/bin. Set PREFIX to install elsewhere.
set -eu

fail() {
    echo "error: $1" >&2
    exit 1
}

cd "$(dirname "$0")"
prefix="${PREFIX:-$HOME/.local}"

[ "$(uname)" = Linux ] || fail "tape only runs on Linux"

command -v zig >/dev/null || fail "Zig 0.17.1 is missing: https://ziglang.org/download/"
version="$(zig version)"
[ "$version" = 0.17.1 ] || fail "tape needs Zig 0.17.1, but you have $version"

pkg-config --exists x11 libpng 2>/dev/null || fail "libraries are missing. On Debian, Ubuntu or Mint:
  sudo apt install pkg-config libx11-dev libpng-dev"

echo "building (the first time can take a few minutes)..."
zig build -Doptimize=ReleaseSafe --prefix "$prefix"
echo "installed $prefix/bin/tape"

case ":$PATH:" in
    *":$prefix/bin:"*) ;;
    *) echo "add $prefix/bin to your PATH to run it as \"tape\"" ;;
esac
