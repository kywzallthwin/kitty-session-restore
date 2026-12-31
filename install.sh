#!/usr/bin/env bash
# Install and enable the kitty session-save service for the current user.
set -euo pipefail

repo_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
bin_dir="$HOME/.local/bin"
unit_dir="$HOME/.config/systemd/user"

missing=0
for cmd in python3 busctl dbus-monitor systemctl; do
    if ! command -v "$cmd" >/dev/null 2>&1; then
        echo "Missing required command: $cmd" >&2
        missing=1
    fi
done
if ! python3 -c 'import dbus, gi' >/dev/null 2>&1; then
    echo "Missing Python modules: install python3-dbus and python3-gobject" >&2
    missing=1
fi
if [ "$missing" -ne 0 ]; then
    exit 1
fi

install -d -m 755 "$bin_dir"
install -m 755 "$repo_dir/kitty-session-save" "$bin_dir/kitty-session-save"

install -d -m 755 "$unit_dir"
install -m 644 "$repo_dir/systemd/kitty-session-save.service" "$unit_dir/kitty-session-save.service"

systemctl --user daemon-reload
systemctl --user enable --now kitty-session-save.service

echo "Installed and started kitty-session-save.service"
systemctl --user --no-pager --lines=0 status kitty-session-save.service || true
