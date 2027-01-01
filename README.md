# kitty session restore on KDE Plasma 6.8

This repository holds my working setup for restoring kitty tabs and scrollback after a reboot, shutdown or logout on Linux with KDE Plasma (Wayland). It was developed and tested on Fedora 45.

## Compatibility

- **Tested:** Fedora 45, KDE Plasma 6.8.4 on Wayland, KWin 6.8.4, systemd 262, Python 3.15, kitty 0.51.1.
- **Expected to work:** other systemd-based distributions running KDE Plasma 6.8.x on Wayland with `xdg-desktop-portal-kde` exposing `org.kde.SessionState` — for example Fedora KDE, Arch/EndeavourOS/CachyOS, openSUSE Tumbleweed, KDE Linux, or Kubuntu/KDE neon once based on Plasma 6.8.x.
- **Desktop environments:** KDE Plasma only. Not GNOME, XFCE, Cinnamon, MATE, LXQt, Sway, or Hyprland. KDE on X11 is untested.
- **Not supported as-is:** non-systemd distributions, non-Linux systems, NixOS/Guix path layouts, or Plasma versions without the KDE portal method.
- **Note:** Plasma 6.9+ fixes the underlying issue, so this helper is expected to be unnecessary there.

Only Fedora 45 KDE Plasma 6.8.4 Wayland has been tested; other distributions and desktops are expected to work only where the requirements above are met.

## The problem

kitty 0.50+ has a `restore_session_after_logout` option that saves every instance's tabs, window layout and scrollback when the session ends, and restores them the next time kitty starts.

On Linux it relies on the desktop portal's Inhibit session monitor (version 3): kitty creates a monitor and waits for the portal to send a `query_end` session-state signal before the session ends.

On **Plasma 6.8.x** that never happens:

- `plasma-shutdown` does not call `org.kde.SessionState.queryCanEndSession` before closing windows (KDE bug [514571](https://bugs.kde.org/show_bug.cgi?id=514571), fixed in Plasma 6.9.0), so the GUI Restart / Shut down / Logout buttons save nothing.
- Running `systemctl reboot`, `systemctl poweroff`, `reboot` or `shutdown` from a terminal bypasses Plasma entirely, so nothing triggers the portal either.

Result: `~/.cache/kitty/saved-at-logout` is never created and Super+Enter opens a fresh terminal with no tabs restored.

## How this fixes it

A small user service, `kitty-session-save`, provides the missing trigger for every shutdown path:

- It holds a logind **shutdown delay inhibitor** (`mode=delay`) and polls `PreparingForShutdown`. That covers `systemctl reboot/poweroff`, `reboot`, `poweroff`, `shutdown`, and `sudo` variants. logind waits up to 5 seconds for delay locks (`InhibitDelayMaxUSec`).
- It watches the session bus for `org.kde.Shutdown` method calls. That covers the KDE GUI logout/restart/shutdown buttons, firing before KWin closes windows.
- On either trigger it calls the KDE portal backend's `queryCanEndSession`. The portal sends `query_end` to kitty, which saves its tabs to `~/.cache/kitty/saved-at-logout/` and restores them on the next launch.
- After a successful query it calls `endSession`, moving the monitor to `ending`. kitty only acts when its session state *changes*, so this reset guarantees that a later trigger in the same login (for example after a cancelled logout) saves a fresh snapshot instead of being ignored as a duplicate `query_end`.

The query adds about 0.1–1.5 seconds to a reboot or shutdown.

## Files

```text
kitty-session-save              -> ~/.local/bin/kitty-session-save
systemd/kitty-session-save.service -> ~/.config/systemd/user/kitty-session-save.service
install.sh                      installs both and enables the service
```

## Requirements

- KDE Plasma on Wayland with `xdg-desktop-portal-kde` exposing `org.kde.SessionState` (tested on Plasma 6.8.4; the helper is only needed until Plasma and kitty handle this natively)
- kitty 0.50 or newer (tested with 0.51.1) with this line in `~/.config/kitty/kitty.conf`:

  ```conf
  restore_session_after_logout yes
  ```

- Python 3 with `dbus-python` and `PyGObject` (`python3-dbus`, `python3-gobject` on Fedora)
- `busctl` (systemd), `dbus-monitor` (dbus-tools), `stdbuf` (coreutils), `systemctl --user`

A distribution kitty 0.48 or older ignores the option (`Ignoring unknown config key: restore_session_after_logout`). This setup was written for the official installer version at `~/.local/kitty.app` (`~/.local/bin/kitty`).

## Install

```bash
git clone https://github.com/kywzallthwin/kitty-session-restore.git
cd kitty-session-restore
./install.sh
```

`install.sh` copies the script to `~/.local/bin/`, the unit to `~/.config/systemd/user/`, then runs `systemctl --user daemon-reload` and `systemctl --user enable --now kitty-session-save.service`.

## Verify

```bash
systemctl --user is-active kitty-session-save.service
systemd-inhibit --list | grep kitty-session
journalctl --user -u kitty-session-save.service -b
```

Expected log lines after login:

```text
kitty-session-save: holding logind shutdown delay inhibitor
kitty-session-save: watching org.kde.Shutdown calls on the session bus
```

Then open a few kitty tabs via Super+Enter, reboot or shut down (GUI button or `systemctl reboot`), log back in and press Super+Enter. The tabs, layout and scrollback come back.

## What is restored

- OS window size/position/state, tabs, splits, working directories and scrollback text
- Shells are started fresh; running programs (editors, servers, etc.) are not relaunched

## Notes

- Logout also saves the session, so kitty tabs come back on the next login after a normal logout.
- If a logout is cancelled after the save, the snapshot stays on disk until that kitty exits; a later launch of kitty may then claim the stale snapshot.
- The service only sends the query; it does not close kitty or change any KDE/kitty configuration files.

## Uninstall

```bash
systemctl --user disable --now kitty-session-save.service
rm -f ~/.config/systemd/user/kitty-session-save.service ~/.local/bin/kitty-session-save
systemctl --user daemon-reload
```

Remove this service once your Plasma version sends the portal signal itself and kitty restores tabs without it.

## License

MIT — see [LICENSE](LICENSE).
