#!/bin/sh
set -eu

REPO="VisiGrid/VisiGrid"
INSTALL_DIR="${VGRID_INSTALL_DIR:-$HOME/.local/bin}"

main() {
    os=$(uname -s)
    arch=$(uname -m)

    case "$os" in
        Linux)
            case "$arch" in
                x86_64|amd64)  asset="VisiGrid-linux-x86_64.tar.gz" ; strip="VisiGrid-linux-x86_64/vgrid" ;;
                aarch64|arm64) asset="VisiGrid-linux-aarch64.tar.gz" ; strip="VisiGrid-linux-aarch64/vgrid" ;;
                *) printf "Unsupported architecture: %s\n" "$arch" >&2; exit 1 ;;
            esac
            ;;
        Darwin)
            asset="VisiGrid-macOS-universal.zip"
            strip="VisiGrid.app/Contents/MacOS/vgrid"
            ;;
        *) printf "Unsupported OS: %s\n" "$os" >&2; exit 1 ;;
    esac

    url="https://github.com/${REPO}/releases/latest/download/${asset}"
    printf "Installing vgrid (%s %s)...\n" "$os" "$arch"

    tmpdir=$(mktemp -d)
    trap 'rm -rf "$tmpdir"' EXIT

    if command -v curl >/dev/null 2>&1; then
        curl -fsSL -o "$tmpdir/$asset" "$url"
    elif command -v wget >/dev/null 2>&1; then
        wget -qO "$tmpdir/$asset" "$url"
    else
        printf "Error: curl or wget required\n" >&2
        exit 1
    fi

    mkdir -p "$INSTALL_DIR"

    case "$asset" in
        *.tar.gz)
            tar xzf "$tmpdir/$asset" --strip-components=1 -C "$INSTALL_DIR" "$strip"
            ;;
        *.zip)
            unzip -qo "$tmpdir/$asset" "$strip" -d "$tmpdir"
            cp "$tmpdir/$strip" "$INSTALL_DIR/vgrid"
            ;;
    esac

    chmod +x "$INSTALL_DIR/vgrid"
    printf "Installed vgrid to %s/vgrid\n" "$INSTALL_DIR"

    if ! echo "$PATH" | tr ':' '\n' | grep -qx "$INSTALL_DIR"; then
        printf "\nAdd to your PATH:\n"
        printf "  export PATH=\"%s:\$PATH\"\n" "$INSTALL_DIR"
    fi

    "$INSTALL_DIR/vgrid" --version 2>/dev/null || true
}

main
