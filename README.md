# omarchy-workspace-launcher

A lightweight, native **Omarchy 4.5 / 4.6+** bar widget plugin that launches a configurable list of applications **idempotently** into **silent Hyprland workspaces** on click — without autostarting them at login.

![Workspace Launcher preview](preview.png)

## Features

- **No hardcoded apps:** configure everything in `~/.config/omarchy/workspace-launcher.json`.
- **Idempotent & detached:** skips apps that are already open (checked via `hyprctl clients -j` and optional `process` name) and starts missing ones via `uwsm-app --` with `start_new_session=True` so they survive shell exit.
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
         "process": "qbittorrent",
         "workspace": 2
       },
       {
         "name": "Steam",
         "command": ["/usr/bin/steam"],
         "class": "steam",
         "process": "steam",
         "workspace": 3
       }
     ]
   }
   ```

   - `command`: array of strings (`[executable, arg1, ...]`).
   - `class`: exact Hyprland window class (check with `hyprctl clients -j`).
   - `process` *(optional)*: exact process name checked with `pgrep -x` (useful for tray/slow-starting apps like qBittorrent or Steam). Omit it for Chrome if you use Chrome web apps/PWAs.
   - `workspace`: target workspace number or string (`silent` is appended automatically in generated rules).

3. Generate matching Hyprland silent workspace rules:

   ```bash
   ~/.config/omarchy/plugins/ltm.workspace-launcher/bin/generate-hypr-rules --write
   ```

   Then add this line to the end of `~/.config/hypr/hyprland.lua`:

   ```lua
   require("hypr.workspace-launcher")
   ```

   Validate with `hyprctl configerrors`.

### Optional `shell.json` overrides

You can override the icon, tooltip, or config file path directly on the widget entry:

```bash
omarchy bar set ltm.workspace-launcher icon "󱓞"
omarchy bar set ltm.workspace-launcher tooltip "Work Setup"
omarchy bar set ltm.workspace-launcher configPath "~/.config/omarchy/work-setup.json"
```

## Validation & Tests

```bash
omarchy plugin validate .
qmllint -I "$OMARCHY_PATH/shell" BarWidget.qml
./tests/test-scripts.sh
```

## License

MIT
