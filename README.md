# omarchy-workspace-launcher

A lightweight, native **Omarchy 4.5 / 4.6+** bar widget plugin that launches a configurable list of applications **idempotently** into **silent Hyprland workspaces** on click — without autostarting them at login.

![Workspace Launcher preview](preview.png)

## Features

- **No hardcoded apps:** configure everything in `~/.config/omarchy/workspace-launcher.json`.
- **Idempotent & detached:** skips apps whose window is already open, skips apps launched by the plugin during a short startup grace period, and starts missing ones via `uwsm-app --` with a detached session so they survive shell exit.
- **Tray-aware:** when an app has a `class`, that window class is authoritative; a running process without a visible window (e.g. Steam minimized to tray) is asked to reopen its window instead of being skipped.
- **No shell injection:** `command` entries are argv arrays executed directly without a shell; tooltip markup is neutralized and all popup text uses `Text.PlainText`.
- **Hyprland rule generator:** `bin/generate-hypr-rules` generates matching anchored `o.window()` Lua rules from the same JSON config.
- **Bar-native UX:** left-click launches missing apps; right-click opens a `PopupCard` overview with workspace badges and a launch button. Works on horizontal, vertical, and transparent bars.
- **Localized (`i18n/`):** ships with English (`en`) and Brazilian Portuguese (`pt-BR`), following Omarchy's language live.

## Install

```bash
omarchy plugin add https://github.com/lucasthalesmaxi-hub/omarchy-workspace-launcher.git --enable
```

## Configure

1. Copy the example config:

   ```bash
   cp ~/.config/omarchy/plugins/ltm.workspace-launcher/examples/workspace-launcher.json \
      ~/.config/omarchy/workspace-launcher.json
   ```

2. Edit `~/.config/omarchy/workspace-launcher.json`:

   ```json
   {
     "icon": "󰊗",
     "notify": true,
     "launchGraceSeconds": 20,
     "apps": [
       {
         "name": "Google Chrome",
         "command": ["/usr/bin/google-chrome-stable"],
         "class": "google-chrome",
         "workspace": 1
       },
       {
         "name": "qBittorrent",
         "command": ["/usr/bin/qbittorrent"],
         "class": "org.qbittorrent.qBittorrent",
         "workspace": 2
       },
       {
         "name": "Steam",
         "command": ["/usr/bin/steam"],
         "class": "steam",
         "workspace": 3
       }
     ]
   }
   ```

   - `command`: array of strings (`[executable, arg1, ...]`); a bare string is rejected.
   - `class`: exact Hyprland window class (check with `hyprctl clients -j`). When set, it is the authoritative "is it open?" check.
   - `process` *(optional)*: exact process name (matches the kernel `comm` name or `/proc/<pid>/cmdline` argv[0] basename, restricted to your UID; works even for names longer than 15 characters). Used as the detection check when `class` is empty; an app with a class but only a background process (no window) is treated as closed so relaunching can bring its window back.
   - `workspace`: positive workspace number (`>= 1`) or string (`silent` is appended automatically in generated rules). Non-positive numbers and empty values are ignored.
   - `launchGraceSeconds` *(optional, default `20`)*: after the plugin launches an app, repeated clicks within this many seconds skip it (`already_launching`) so slow-starting apps are not launched twice. Set `0` to disable.
   - `notify`: set to `false` to silence launch/error notifications. If the config file is missing or unparseable, error notifications still fall back to enabled.
   - Config paths follow `XDG_CONFIG_HOME` when set, otherwise `~/.config`.

   > **Note:** Hyprland evaluates `initialClass` when a window is first created. If an app (Electron, Steam, some Wine/Proton titles) changes its window class after mapping, the generated rule may not match; verify with `hyprctl clients -j`.

3. Generate matching Hyprland silent workspace rules:

   ```bash
   ~/.config/omarchy/plugins/ltm.workspace-launcher/bin/generate-hypr-rules --write
   ```

   This writes `~/.config/hypr/workspace-launcher.lua` (backing up an existing file). Then add this line to the end of `~/.config/hypr/hyprland.lua`:

   ```lua
   require("hypr.workspace-launcher")
   ```

   Use `--write PATH` to write to a different file if your `hyprland.lua` loads rules from elsewhere (e.g. `~/.config/hypr/windows.lua`). Validate with `hyprctl configerrors` after reloading Hyprland.

### Optional `shell.json` overrides

You can override the icon, tooltip, or config file path directly on the widget entry:

```bash
omarchy bar set ltm.workspace-launcher icon "󱓞"
omarchy bar set ltm.workspace-launcher tooltip "Work Setup"
omarchy bar set ltm.workspace-launcher configPath "~/.config/omarchy/work-setup.json"
```

`configPath` accepts `~` and `~/...` (expanded before reading the file and before calling `bin/launch-setup`).

## Validation & Tests

```bash
omarchy plugin validate .
qmllint -I "$OMARCHY_PATH/shell" BarWidget.qml
./tests/test-scripts.sh
```

## License

MIT
