#!/bin/bash
# Glass Dock: the workspace overview's file in Omarchy's Hyprland toggles
# folder (see DockAreas.qml). Only written while the overview is turned on
# (single workspace button); turned off, the file the dock wrote is removed.
#   $1  the .lua file   $2  its contents   $3  the dock's state folder
#   $4  1 = overview on, 0 = off
# The file is replaced atomically (temporary file next to it, then rename)
# and never through a symbolic link: a link in its place is left alone.
target="$1" body="$2" state="$3" on="$4"
marker="-- io.github.hugorolimf.dock:"
[ -L "$target" ] && exit 1
dir=$(dirname -- "$target")

if [ "$on" != 1 ]; then
  [ -f "$target" ] || exit 0
  IFS= read -r first < "$target"
  case "$first" in "$marker"*) rm -f -- "$target" && hyprctl reload >/dev/null ;; esac
  exit 0
fi

# Super + Tab writes here (from Hyprland's Lua); created without following
# a link left in its place.
mkdir -p -- "$state" || exit 1
[ -L "$state/areas-key" ] || ( set -C; : > "$state/areas-key" ) 2>/dev/null

printf '%s\n' "$body" | cmp -s - "$target" && exit 0
mkdir -p -- "$dir" || exit 1
tmp=$(mktemp -- "$dir/.hugorolimf-dock-areas.XXXXXX") || exit 1
if printf '%s\n' "$body" > "$tmp" && chmod 644 -- "$tmp" && mv -fT -- "$tmp" "$target"; then
  hyprctl reload >/dev/null
else
  rm -f -- "$tmp"
  exit 1
fi
