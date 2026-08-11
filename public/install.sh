#!/bin/sh
set -eu

# Installs VisiGrid: the desktop app and the vgrid CLI.
#
# This used to take only vgrid out of the release, which meant `curl
# get.visigrid.app | sh` — the line printed on the site, in the docs and in
# every directory listing — gave people a CLI and no spreadsheet. The desktop
# binary, its .desktop entry and its icon were all sitting in the same archive,
# unpacked and discarded. Someone following the instructions had no app in
# their menu and no reason to think one existed.
#
# Set VISIGRID_CLI_ONLY=1 for servers and CI, where the GUI is dead weight.

REPO="VisiGrid/VisiGrid"
INSTALL_DIR="${VGRID_INSTALL_DIR:-$HOME/.local/bin}"
DATA_DIR="${XDG_DATA_HOME:-$HOME/.local/share}"
CLI_ONLY="${VISIGRID_CLI_ONLY:-0}"

# Replaces a binary that may be running.
#
# cp writes in place, which fails with ETXTBSY against a live executable — and
# `vgrid mcp` runs continuously for anyone who has wired up the MCP connector,
# so the people most invested in this are exactly the ones whose upgrade would
# break. Writing beside the target and renaming swaps the directory entry
# instead: the new file lands atomically and any running process keeps the
# inode it already opened.
install_binary() {
    src=$1
    dest=$2
    cp "$src" "$dest.new.$$"
    chmod +x "$dest.new.$$"
    mv -f "$dest.new.$$" "$dest"
}

main() {
    os=$(uname -s)
    arch=$(uname -m)

    case "$os" in
        Linux)
            case "$arch" in
                x86_64|amd64)  asset="VisiGrid-linux-x86_64.tar.gz" ; dir="VisiGrid-linux-x86_64" ;;
                aarch64|arm64) asset="VisiGrid-linux-aarch64.tar.gz" ; dir="VisiGrid-linux-aarch64" ;;
                *) printf "Unsupported architecture: %s\n" "$arch" >&2; exit 1 ;;
            esac
            ;;
        Darwin)
            asset="VisiGrid-macOS-universal.zip"
            dir="VisiGrid.app"
            ;;
        *) printf "Unsupported OS: %s\n" "$os" >&2; exit 1 ;;
    esac

    url="https://github.com/${REPO}/releases/latest/download/${asset}"
    if [ "$CLI_ONLY" = "1" ]; then
        printf "Installing vgrid (%s %s)...\n" "$os" "$arch"
    else
        printf "Installing VisiGrid (%s %s)...\n" "$os" "$arch"
    fi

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

    # Unpacked whole rather than cherry-picked, so adding a file to the release
    # cannot silently fail to reach anyone — which is the bug this replaces.
    case "$asset" in
        *.tar.gz) tar xzf "$tmpdir/$asset" -C "$tmpdir" ;;
        *.zip)
            if ! command -v unzip >/dev/null 2>&1; then
                printf "Error: unzip required\n" >&2
                exit 1
            fi
            unzip -qo "$tmpdir/$asset" -d "$tmpdir"
            ;;
    esac

    mkdir -p "$INSTALL_DIR"

    case "$os" in
        Linux)  install_linux ;;
        Darwin) install_macos ;;
    esac

    printf "Installed vgrid to %s/vgrid\n" "$INSTALL_DIR"

    if ! echo "$PATH" | tr ':' '\n' | grep -qx "$INSTALL_DIR"; then
        printf "\nAdd to your PATH:\n"
        printf "  export PATH=\"%s:\$PATH\"\n" "$INSTALL_DIR"
    fi

    "$INSTALL_DIR/vgrid" --version 2>/dev/null || true
}

install_linux() {
    install_binary "$tmpdir/$dir/vgrid" "$INSTALL_DIR/vgrid"

    [ "$CLI_ONLY" = "1" ] && return 0
    [ -f "$tmpdir/$dir/visigrid" ] || return 0

    install_binary "$tmpdir/$dir/visigrid" "$INSTALL_DIR/visigrid"
    printf "Installed VisiGrid to %s/visigrid\n" "$INSTALL_DIR"

    # The entry says Exec=visigrid and Icon=visigrid, so it needs the binary on
    # PATH and the icon in the theme — neither is worth failing the install
    # over if a desktop is not set up the usual way.
    if [ -f "$tmpdir/$dir/visigrid.desktop" ]; then
        mkdir -p "$DATA_DIR/applications"
        cp "$tmpdir/$dir/visigrid.desktop" "$DATA_DIR/applications/visigrid.desktop" || true
    fi
    if [ -f "$tmpdir/$dir/visigrid.png" ]; then
        mkdir -p "$DATA_DIR/icons/hicolor/256x256/apps"
        cp "$tmpdir/$dir/visigrid.png" "$DATA_DIR/icons/hicolor/256x256/apps/visigrid.png" || true
    fi

    # Without this some desktops do not show the entry until the next login,
    # which reads as "it did not install".
    if command -v update-desktop-database >/dev/null 2>&1; then
        update-desktop-database "$DATA_DIR/applications" >/dev/null 2>&1 || true
    fi
    if command -v gtk-update-icon-cache >/dev/null 2>&1; then
        gtk-update-icon-cache -q -t -f "$DATA_DIR/icons/hicolor" >/dev/null 2>&1 || true
    fi
}

install_macos() {
    # The CLI lives inside the bundle, so it is taken from there whether or not
    # the app itself is being installed.
    if [ "$CLI_ONLY" != "1" ]; then
        appdir="/Applications"
        # Falls back rather than reaching for sudo: a script piped from the
        # internet should not be asking for a password.
        [ -w "$appdir" ] || appdir="$HOME/Applications"
        mkdir -p "$appdir"

        # Replaced wholesale, because copying over a bundle leaves files from
        # the previous version behind inside it.
        [ -d "$appdir/VisiGrid.app" ] && rm -rf "$appdir/VisiGrid.app"
        cp -R "$tmpdir/VisiGrid.app" "$appdir/VisiGrid.app"
        printf "Installed VisiGrid to %s/VisiGrid.app\n" "$appdir"
    fi

    install_binary "$tmpdir/VisiGrid.app/Contents/MacOS/vgrid" "$INSTALL_DIR/vgrid"
}

main
