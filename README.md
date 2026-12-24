# omarchy-workspace-launcher

A lightweight, native **Omarchy 4.5 / 4.6+** bar widget plugin that launches a configurable list of applications **idempotently** into **silent Hyprland workspaces** on click — without autostarting them at login.

![Workspace Launcher preview](preview.png)

[![Validate](https://github.com/lucasthalesmaxi-hub/omarchy-workspace-launcher/actions/workflows/validate.yml/badge.svg?branch=main)](https://github.com/lucasthalesmaxi-hub/omarchy-workspace-launcher/actions/workflows/validate.yml)
[![Release](https://img.shields.io/github/v/release/lucasthalesmaxi-hub/omarchy-workspace-launcher?label=release)](https://github.com/lucasthalesmaxi-hub/omarchy-workspace-launcher/releases)

## Features

- **No hardcoded apps:** configure everything in `~/.config/omarchy/workspace-launcher.json`.
- **Idempotent & detached:** skips apps whose window is already open, skips apps launched by the plugin during a short startup grace period, and starts missing ones via `uwsm-app --` with a detached session so they survive shell exit.
- **Tray-aware:** when an app has a window selector (for example `class`, `classAliases`, `initialClass`, `matchTitle`, or `titleAliases`), that selector is authoritative; a running process without a visible window (e.g. Steam minimized to tray) is asked to reopen its window instead of being skipped.
- **No shell injection:** `command` entries are argv arrays executed directly without a shell; tooltip markup is neutralized and all popup text uses `Text.PlainText`.
- **Multiple setup profiles:** configure optional `profiles` in the same JSON and switch the active profile from the popup, with middle-click or scroll on the bar icon. The chosen profile is persisted and the generated Lua rules cover every profile at once.
- **Live session tools:** snapshot open windows into a profile, close only matching setup windows, sequence dependent app launches with delays, and inspect/repair generated Hyprland integration with `--doctor`.
- **Layout restore, portable profiles and battery policy:** snapshots preserve connector, floating, size, position and fullscreen/maximize state; `--export-profile` / `--import-profile` share profiles without machine-specific executable paths; `requireAC` can block setup launch on battery, with `--force-battery` as an explicit override (blocked launches exit `2`).
- **Keyboard action menu:** `bin/workspace-launcher-menu` opens Omarchy's native `omarchy-menu-select` picker with launch, profile switch, teardown, doctor and portable export actions; use `--list` for JSON and `--action` for scripts/tests.
- **App icons and progress:** app icons resolve from XDG desktop entries or an explicit `icon`, the bar counts open and starting apps live, and selecting an open app focuses its workspace.
- **Delayed window matching:** per-app `matchTitle` (exact Hyprland window title), `classAliases`, `initialClass` and `titleAliases` make the same JSON work across X11/Wayland, Flatpak/Snap, Electron and different app versions; optional post-launch `enforceWorkspace` fallback moves windows that appear late or change class/title after mapping.
- **Hyprland rule generator:** `bin/generate-hypr-rules` generates matching anchored `o.window()` Lua rules from the same JSON config, combining class/title aliases into safe alternation regexes and deduplicating rules shared by profiles.
- **App autodiscovery (`.desktop`):** `bin/generate-hypr-rules --discover [QUERY]` scans XDG/Flatpak `.desktop` entries and prints their `name`, `command`, `class`, `classSource` and `desktopId` as JSON; `--init [PATH]` writes a ready-to-use config from installed apps. Add `--running` to cross-reference open Hyprland windows (`hyprctl clients -j`) and report each app's `running` state, `observedClasses`, `observedTitles` and matching `windows`.
- **Templates, preview and sharing:** `--init [PATH] --template work|gaming|minimal` starts from a bundled preset in `examples/templates/`; `--preview` / `--dry-run` prints generated Lua rules without writing files or backups; `--export [PROFILE]` and `--import PATH` share or restore validated configurations with automatic backup.
- **Installation diagnostics (`--doctor` / `--validate`):** `bin/generate-hypr-rules --doctor` checks the config file, schema, app executables, duplicate/invalid workspaces and selectors (`class`, `classAliases`, `initialClass`, `matchTitle`, `titleAliases`), `bin/*` permissions, external tools (`hyprctl`, `uwsm-app`, `notify-send`, `luac`), and whether `workspace-launcher.lua` exists and is loaded by `~/.config/hypr/hyprland.lua`. Supports `--json`, never writes or reloads Hyprland, and exits `1` when errors are found.
- **Visual setup wizard in the popup:** when no apps are configured, the popup's **Visual setup wizard** button scans installed apps, lets you search and select them, then reorder the selection and choose each app's workspace before saving `workspace-launcher.json` through `--init --from-json --force` (with the same automatic backup and validation as the CLI). Success and errors are shown directly in the popup.
- **Integrated keyboard shortcut:** set an optional root `"keybind"` (or pass `--bind KEYBIND`) and the generated Lua rules include an `o.bind(...)` entry that runs `bin/launch-setup`, even through the launch auto-sync.
- **Declarative widget settings:** `manifest.json` exposes `barWidget.defaults` and `barWidget.schema` for `configPath`, `icon`, `tooltip`, `notify`, `launchGraceSeconds`, `keybind`, `defaultProfile` and advanced JSON `apps`, readable and writable with `omarchy bar set ltm.workspace-launcher ...` and available to Omarchy's settings UI. Explicit widget settings override `workspace-launcher.json`; unset fields keep using the config file.
- **Live status service (`Service.qml`):** a single `kind: service` instance with `keepLoaded: true` is shared by every monitor/bar widget. It listens to Hyprland's `.socket2.sock` open/close/move/monitor events and refreshes status with a short debounce, keeping sanitized app states, warnings and counts in memory. A widget falls back to its on-demand status process if the shell cannot provide the service.
- **Live bar badge and alerts:** the bar icon reflects live state with a `Count` badge (`open/total`), an accent `Dot`, an accent `Highlight`, or `None`, and turns urgent when the config/status is broken, a configured executable is missing or `hyprland` rules have not been generated. The tooltip includes the live `open/total` summary and the alert reason; both are configurable via the `badge` and `alertHighlight` widget settings.
- **Searchable, keyboard-driven popup:** the popup has a filter field focused on open; `↑`/`↓` move the selection, `Enter` launches the selected app, `1`–`9` quick-launch the first filtered apps, `/` focuses the filter and `Esc` closes the popup (or cancels an edit/removal or closes the wizard).
- **Settings panel + shell/menu summon:** `Settings.qml` is a `kind: panel` surface summoned with `omarchy-shell shell summon ltm.workspace-launcher` (or `omarchy-shell ltm.workspace-launcher settings|show|toggle|hide|wizard|refresh`). It edits apps and profiles through `--update-app`/`--remove-app`, edits root fields (icon, notify, launch grace, keybind, default profile) through `--update-config`, and can open the existing guided setup wizard.
- **Sanitized support report:** `bin/generate-hypr-rules --support-report [PATH]` bundles plugin version, environment (no hostname), tools, rules/`hyprland.lua` state, `--doctor --json`, sanitized config (home paths replaced with `~`, secret flags/URL credentials/keys redacted), sanitized `hyprctl clients -j`, `hyprctl version` and `hyprctl configerrors` into one shareable `.txt` or `.json` file (`--format txt|json`, `--json`).
- **Named scenes and safe restore:** optional top-level `scenes` groups named app sets independent of profiles (`launch-setup --scene Dev`, comma-separated/repeated scenes, compose with `--profile Work`; popup scene chips; rules include scene apps). `--list-backups [--json]` lists timestamped config backups and `--restore-backup PATH|latest` validates and restores one safely, backing up the current config first.
- **Daily setup reminder:** optional `reminder` setting (`Off`, `Once`, `Repeat`) reminds you with `notify-send` when today's setup has not been launched yet, after `reminderAfterHour` and (in Repeat mode) every `reminderRepeatMinutes`; `omarchy-shell ltm.workspace-launcher silence` or `launch-setup --reminder-silence` silences the rest of the day, and launching the setup or having configured apps open cancels the reminder automatically.
- **Accessibility:** every popup and settings-panel control is keyboard reachable (Tab / Shift+Tab, Enter/Space to activate, arrows/search in the popup), has visible focus borders, localized tooltips and Qt Quick `Accessible.role` / `Accessible.name` / `Accessible.description` metadata for screen readers; all display text uses `Text.PlainText`.
- **Bar gestures:** scroll cycles profiles as before; **Shift+scroll** on the icon switches workspaces (`hl.dsp.focus` `m+1`/`m-1`); **drag an app row** in the popup onto the workspace strip (1–10) to move that app to another workspace through `--update-app`; optional **edge gesture** (`edgeGesture`, default off) opens the popup by holding the pointer against the right screen edge for one second (closes when the pointer leaves).
- **Bar-native UX:** left-click launches missing apps; middle-click or scroll cycles profiles; right-click opens a `PopupCard` overview with profile chips, workspace badges and a launch button. Works on horizontal, vertical, and transparent bars.
- **In-popup app management:** edit any app's **name**, **workspace** and **window class**, remove an app (with confirmation), force-relaunch an app that is already open, refresh status on demand, and see warnings when an app's **executable is missing** or its **window class is not configured** — every change is saved through the same validation, backup and atomic-write path as the CLI.
- **Localized (`i18n/`):** ships with English (`en`), Brazilian Portuguese (`pt-BR`) and Spanish (`es`), following Omarchy's language live with English as fallback; `bin/launch-setup --lang en|pt|pt-BR|es` overrides notification language.

## Install

```bash
omarchy plugin add https://github.com/lucasthalesmaxi-hub/omarchy-workspace-launcher.git --enable
```

For Arch/AUR packaging, build from [`packaging/aur/PKGBUILD`](packaging/aur/PKGBUILD). It installs into Omarchy's system plugin tree; after installation, enable the widget for your user with `omarchy plugin enable ltm.workspace-launcher`.

### Remove

For a plugin installed with `omarchy plugin add`, disable and remove it with:

```bash
omarchy plugin disable ltm.workspace-launcher
omarchy plugin remove ltm.workspace-launcher
```

For the AUR package, remove the system package with `sudo pacman -R omarchy-workspace-launcher`, then disable the plugin for each user with `omarchy plugin disable ltm.workspace-launcher` if it is still enabled.

## Requirements

- Omarchy 4.5 / 4.6+ with the Quickshell bar.
- Python 3 (used by the launcher, rule generator and keyboard menu).
- `hyprctl` for open-window detection and workspace enforcement.
- Optional: `uwsm-app` (direct detached launch fallback when missing), `notify-send` (notifications are skipped when missing), and `luac` (used to validate generated Lua rules). `--doctor` reports which tools are available.

## Localization

The popup loads its labels from `i18n/*.json` through Omarchy's `Translations` component and follows the language selected in Omarchy live. Bundled catalogs:

| File | Language |
| --- | --- |
| `i18n/en.json` | English (fallback for missing keys) |
| `i18n/pt-BR.json` | Brazilian Portuguese |
| `i18n/es.json` | Spanish |

Regional codes use their base catalog when available (for example `es-MX` uses `es.json`) and fall back to English for missing entries. `bin/launch-setup` notifications accept `--lang en|pt|pt-BR|es`; without the flag, they read `~/.config/omarchy/language` (or `$XDG_CONFIG_HOME/omarchy/language`), then `LC_ALL`/`LANG`, defaulting to English. CLI diagnostics and prompts from `bin/generate-hypr-rules` remain in English.

To add another language, copy `i18n/en.json` to `i18n/<code>.json`, translate every value while keeping `%1`/`%2` placeholders, and add matching messages to `MESSAGES` in `bin/launch-setup` if notification localization is desired. The test suite validates JSON, key and placeholder parity across every catalog present in `i18n/`.

## Configure

1. Copy the example config:

   ```bash
   cp ~/.config/omarchy/plugins/ltm.workspace-launcher/examples/workspace-launcher.json \
      ~/.config/omarchy/workspace-launcher.json
   ```

   Or generate a config from the apps installed on this machine:

   ```bash
   GEN=~/.config/omarchy/plugins/ltm.workspace-launcher/bin/generate-hypr-rules

   # List installed apps (all fields as JSON), optionally filtered:
   "$GEN" --discover
   "$GEN" --discover "chrome,steam,boosteroid,qbittorrent"

   # Create ~/.config/omarchy/workspace-launcher.json from selected apps:
   "$GEN" --init --apps "steam,google chrome,qbittorrent"

   # Or let --init pick common installed apps (Chrome, Steam, Discord, ...):
   "$GEN" --init
   ```

   `--discover` ignores `Hidden=true`/`NoDisplay=true` entries and non-`Application` types, strips XDG field codes (`%u`, `%f`, `%U`, ...) from `Exec`, and uses `StartupWMClass` (or the `.desktop` file ID when absent) as `class`; user entries override system/Flatpak entries with the same desktop ID. `--init [PATH]` refuses to overwrite an existing file unless `--force` is passed (which first creates `<PATH>.bak.<timestamp_ns>` and writes atomically). Without `--apps`, it prioritizes common apps or the first entries with `StartupWMClass`, assigning sequential workspaces `1, 2, 3...`. `--init [PATH] --from-json [--force]` reads a workspace-launcher JSON config from stdin, validates it with the same rules and writes it using the same backup/atomic-write path. Inside the empty bar popup, the **Detect installed apps (`--init`)** button also runs this scan, while **Visual setup wizard** opens the guided search/select/order/workspace flow and saves through `--from-json`.

   To see which apps are currently open and discover their real window classes/titles, cross-reference the `.desktop` scan with `hyprctl clients -j`:

   ```bash
   "$GEN" --discover --running
   "$GEN" --discover "chrome,steam,code" --running
   ```

   Each entry then includes `running`, `observedClasses` (window `class` and `initialClass` values), `observedTitles` (window `title` and `initialTitle` values) and the matching `windows` objects. Use those observed values to fill `class`, `classAliases`, `initialClass`, `matchTitle` or `titleAliases`. `--running` requires `--discover` and exits with code `1` if `hyprctl` is unavailable or its output is invalid.

   #### Templates, preview and export/import

   Start from a bundled template instead of an empty file:

   ```bash
   "$GEN" --init --template work
   "$GEN" --init ~/.config/omarchy/minimal.json --template minimal
   "$GEN" --init ~/.config/omarchy/gaming.json --template gaming --force
   ```

   | Template | Icon | Apps (sequential workspaces) | Notes |
   | --- | --- | --- | --- |
   | `work` | `󰈙` | Google Chrome (1), Slack (2), Visual Studio Code (3) | Notifications enabled, 20s launch grace period |
   | `gaming` | `󰊗` | Steam (1), Discord (2), OBS Studio (3), qBittorrent (4) | Notifications enabled, 20s launch grace period |
   | `minimal` | `󰊗` | Firefox (1), Alacritty (2) | Notifications disabled, 20s launch grace period |

   The preset files live in `examples/templates/<name>.json` and use ordinary commands/classes as starting points; edit them for the apps actually installed, or use `--init --apps ...`, `--discover`, or the visual setup wizard to build a config from what is installed. Templates are validated with the same schema before writing, refuse to overwrite an existing file unless `--force` is passed, and create the usual timestamped backup when overwriting. `--template` requires `--init` and cannot be combined with `--apps` or `--from-json`.

   Preview generated rules without writing or touching any file:

   ```bash
   "$GEN" --preview
   "$GEN" --config ~/.config/omarchy/work.json --preview --profile Work
   "$GEN" --write --dry-run > /tmp/workspace-launcher.lua
   ```

   `--preview` and `--dry-run` are aliases. They print the validated Lua rules to stdout, never write `workspace-launcher.lua`, and never create backups — even when `--write` is also passed. Without either flag, omitting `--write` already prints rules to stdout; `--preview` makes the read-only intent explicit.

   Export and import validated configurations:

   ```bash
   # Export the entire active config (stdout, JSON)
   "$GEN" --export > ~/workspace-launcher-full.json

   # Export one profile as a standalone config (profile icon overrides root icon)
   "$GEN" --export Work > ~/work-profile.json

   # Validate and import into the default config path, backing up the current file
   "$GEN" --import ~/work-profile.json

   # Import into a custom destination path
   "$GEN" --config ~/.config/omarchy/imported.json --import ~/work-profile.json

   # Or read the imported JSON from stdin
   "$GEN" --import - < ~/work-profile.json
   ```

   `--export [PROFILE]` prints pretty JSON to stdout; with `PROFILE`, the exported file contains that profile's apps and icon plus the shared root settings (`notify`, `launchGraceSeconds`, `keybind`, ...) and omits `profiles`/`defaultProfile`, so it is itself a ready-to-use config. `--import PATH` validates JSON and schema (including duplicate/invalid workspaces and selectors) before touching the destination. Valid input is written atomically to `--config` (default `~/.config/omarchy/workspace-launcher.json`); an existing file is backed up as `<PATH>.bak.<timestamp_ns>` first. Invalid JSON, schema errors, or a missing import file exit with code `1` and leave the existing config and backups unchanged. `--import` and `--export` cannot be combined with other action flags.

2. Edit `~/.config/omarchy/workspace-launcher.json` (all fields below are optional except `apps` entries):

   ```json
   {
     "icon": "󰊗",
     "notify": true,
     "launchGraceSeconds": 20,
     "keybind": "SUPER + SHIFT + W",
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
   - `classAliases` *(optional, up to 32 strings)*: alternative window classes accepted as the same app (for example Flatpak/Snap/Electron variants). Any listed class is matched during open-window detection and combined into the generated Lua rule as a safe anchored regex such as `"^(foo|bar)$"`.
   - `initialClass` *(optional string)*: matches the `initialClass` field reported by `hyprctl clients -j` as well as the current class. It can be used alone as the window selector or together with `class`/`classAliases`, and is included in the generated Lua class regex.
   - `process` *(optional)*: exact process name (matches the kernel `comm` name or `/proc/<pid>/cmdline` argv[0] basename, restricted to your UID; works even for names longer than 15 characters). Used as the detection check when no window selector is configured; an app with a window selector but only a background process (no window) is treated as closed so relaunching can bring its window back.
   - `workspace`: positive workspace number (`>= 1`) or string (`silent` is appended automatically in generated rules). Non-positive numbers and empty values are ignored.
   - `matchTitle` *(optional, up to 120 chars)*: exact Hyprland window title to match. When combined with a class selector, both must match; when used without a class selector, the title alone identifies the app window. The generated Lua rule uses both `class` and `title` patterns.
   - `titleAliases` *(optional, up to 32 strings, each up to 120 chars)*: alternative exact window titles accepted together with `matchTitle` during detection and combined into the generated Lua title regex. Works standalone when no class selector is configured.
   - `enforceWorkspace` *(optional, default `false`)*: after launching this app, start a detached background watcher for up to `enforceTimeoutSeconds` (default `12`, clamped to `1`–`30`) and move a newly appearing matching window that opens on another workspace to the configured workspace with `hyprctl dispatch movetoworkspacesilent`.
   - `launchGraceSeconds` *(optional, default `20`)*: after the plugin launches an app, repeated clicks within this many seconds skip it (`already_launching`) so slow-starting apps are not launched twice. Set `0` to disable.
   - `keybind` *(optional, root-level, up to 64 chars)*: Hyprland key combination such as `"SUPER + SHIFT + W"` (no quotes, newlines or control characters inside the value). When set, generated `workspace-launcher.lua` includes `o.bind(...)` running this plugin's `bin/launch-setup` at its absolute path, with `--config <path>` appended when a custom config path is used. Override the JSON value for one generation with `--bind "SUPER + SHIFT + ALT + W"`.
   - `notify`: set to `false` to silence launch/error notifications. If the config file is missing or unparseable, error notifications still fall back to enabled.
   - Config paths follow `XDG_CONFIG_HOME` when set, otherwise `~/.config`.

   > **Note:** Hyprland evaluates `initialClass` when a window is first created. If an app (Electron, Steam, some Wine/Proton titles, Flatpak/Snap builds) changes its window class or title after mapping, verify the real values with `hyprctl clients -j` or `generate-hypr-rules --discover --running`, then add `initialClass`, `classAliases`, `titleAliases` and/or `matchTitle`, or enable `enforceWorkspace: true`.

   Flexible selector example for an app whose class changes after mapping:

   ```json
   {
     "name": "Code",
     "command": ["/usr/bin/code"],
     "class": "code",
     "classAliases": ["Code", "electron"],
     "initialClass": "code",
     "matchTitle": "Visual Studio Code",
     "titleAliases": ["Code - Insiders"],
     "workspace": 2
   }
   ```

   In open-window detection, class selectors match if any configured class selector (`class`, `classAliases`, or `initialClass`) equals the window's `class` or `initialClass`, and title selectors match if any configured title selector (`matchTitle` or `titleAliases`) equals the window's `title`; when both a class and a title selector are configured, both must match. The generated Lua rule combines all class selectors into one anchored `class` regex and all title selectors into one anchored `title` regex, so a single `o.window(...)` entry still covers the app and remains deduplicated across profiles.

### Multiple profiles (`profiles`)

When `profiles` is absent or empty, the root `apps` and `icon` are used exactly as before. Add two or more profiles to share one bar icon between different setups:

```json
{
  "notify": true,
  "launchGraceSeconds": 20,
  "defaultProfile": "Work",
  "profiles": [
    {
      "name": "Work",
      "icon": "󰈙",
      "apps": [
        {
          "name": "Google Chrome",
          "command": ["/usr/bin/google-chrome-stable"],
          "class": "google-chrome",
          "workspace": 1
        },
        {
          "name": "Slack",
          "command": ["/usr/bin/slack"],
          "class": "Slack",
          "workspace": 2,
          "matchTitle": "Slack"
        }
      ]
    },
    {
      "name": "Personal",
      "apps": [
        {
          "name": "Steam",
          "command": ["/usr/bin/steam"],
          "class": "steam",
          "workspace": 3,
          "enforceWorkspace": true,
          "enforceTimeoutSeconds": 15
        }
      ]
    }
  ]
}
```

- Each profile `name` is a non-empty string up to 40 characters; `icon` is optional and `apps` uses the same format/validation as the root list.
- `defaultProfile` picks the initial profile when no persisted active profile exists; otherwise the first valid profile is used.
- The bar popup shows compact profile chips at the top when there are 2+ profiles. Clicking a chip, middle-clicking the bar icon, or scrolling over it switches profiles, updates the icon/tooltip/apps/status immediately, and persists the choice to `$XDG_STATE_HOME/omarchy-workspace-launcher/active-profile` (fallback `~/.local/state/omarchy-workspace-launcher/active-profile`).
- CLI: `bin/launch-setup --profile Work`, `bin/launch-setup --profile Work --status`, and `bin/launch-setup --profile Work --dry-run` select a profile explicitly; an unknown name exits with code `1`.
- `bin/generate-hypr-rules` generates rules for all profiles and deduplicates identical rules so switching profiles in the bar never requires regenerating Hyprland rules. Use `--profile Work` to generate only one profile's rules.

### Session orchestration and app fields

App entries accept optional `icon` (theme icon name or absolute image path),
`delaySeconds` (`0`–`30`) and `waitForClass` (waits up to 15 seconds for a
matching Hyprland window class before launch). When `icon` is empty, status
output looks up `Icon=` in matching XDG `.desktop` entries. The popup and
settings panel use `Quickshell.iconPath()` and fall back to a Nerd Font glyph.

Profiles accept optional `preCommand` and `postCommand` argv arrays and
`autoSwitchOnMonitor` (monitor connector such as `HDMI-A-1`). Root-level
`preCommand`/`postCommand` work in simple non-profile configs. Hooks run as
argument arrays without a shell.

```bash
GEN=~/.config/omarchy/plugins/ltm.workspace-launcher/bin/generate-hypr-rules
LAUNCH=~/.config/omarchy/plugins/ltm.workspace-launcher/bin/launch-setup

# Capture currently mapped windows and their launch commands into a profile
"$GEN" --snapshot-profile Work
"$GEN" --config ~/my-launcher.json --snapshot-profile Work

# Preview windows that teardown would close, then close matching windows
"$LAUNCH" --profile Work --teardown --dry-run
"$LAUNCH" --profile Work --teardown

# Diagnose the config, generated rules, integration, tools and commands
"$LAUNCH" --doctor --json
"$LAUNCH" --doctor --fix
```

`--snapshot-profile` preserves an existing profile's icon and hooks and writes
the updated JSON atomically after creating a timestamped backup. `--teardown`
uses exact class/title selectors and validates each Hyprland window address
before closing it. `--doctor --fix` repairs stale `workspace-launcher.lua`
and adds the `require("hypr.workspace-launcher")` line atomically; it does not
reload Hyprland.

Selecting an app in the popup runs `launch-setup --app NAME --focus`: an open
window is focused by its validated Hyprland address, switching to the
workspace that contains it; a closed app is launched first, then focused when
its window appears.

The service IPC target also exposes `launch`, `launchProfile PROFILE`,
`teardown`, `teardownProfile PROFILE`, `switchProfile PROFILE`, `refreshStatus`,
`togglePopup` and `doctor`:

```bash
omarchy-shell ltm.workspace-launcher switchProfile Work
omarchy-shell ltm.workspace-launcher teardown
omarchy-shell ltm.workspace-launcher refreshStatus
```

### Settings tools

The Settings panel includes a three-second focused-window capture action that
fills the app name, class, title selector, workspace, command and icon; profile
snapshot controls; merge buttons for the `gaming`, `work` and `minimal`
templates; and app up/down controls that reorder the 1–9 shortcuts. Its
diagnostic section shows each `--doctor --json` check and offers **Fix now**
when generated rules or the Hyprland require line need repair. Template merges,
reordering and app edits retain the generator's timestamped backup and atomic
write behavior.

### Named scenes (`scenes`)

Scenes are named groups of apps that are **independent of the active profile**
(useful for "Dev", "Streaming", "Meeting" groups shared across setups):

```json
{
  "profiles": [
    {
      "name": "Work",
      "apps": [
        { "name": "Slack", "command": ["/usr/bin/slack"], "class": "Slack", "workspace": 1 }
      ]
    }
  ],
  "scenes": [
    {
      "name": "Dev",
      "icon": "󰅩",
      "apps": [
        { "name": "Editor", "command": ["/usr/bin/code"], "class": "code", "workspace": 2 },
        { "name": "Terminal", "command": ["/usr/bin/alacritty"], "class": "Alacritty", "workspace": 3 }
      ]
    },
    {
      "name": "Streaming",
      "apps": [
        { "name": "OBS", "command": ["/usr/bin/obs"], "class": "obs", "workspace": 4 }
      ]
    }
  ]
}
```

- Each scene requires a unique `name` (1–40 chars, no control characters),
  optional `icon`, and `apps` using the same format/validation as profiles/root
  apps; up to 16 scenes are allowed and each list has the usual per-list
  duplicate workspace/class/title checks. A config with only `scenes` (no root
  `apps`/`profiles`) is valid.
- `bin/launch-setup --scene Dev [--dry-run|--status]` launches/checks only the
  scene's apps, without switching the active profile; `--scene Dev,Streaming`
  or repeated `--scene Dev --scene Streaming` launches the union of scenes
  (deduplicated). Combine with an explicit profile with
  `--profile Work --scene Dev` to compose the profile apps plus the scenes.
  `--app`, `--force`, `--dry-run` and `--status` work with scenes as usual; an
  unknown scene exits with code `1` (`{"error":"scene_not_found",...}` in JSON
  modes).
- In the bar popup, configured scenes appear as chips under the profile chips;
  clicking a scene chip launches that scene immediately (without the active
  profile).
- `bin/generate-hypr-rules` always includes scene apps in the generated Lua
  rules (deduplicated across profiles and scenes), and `--doctor`/`--import`/
  `--update-*` validate `scenes` with the same schema checks.

### Managing apps from the popup and CLI

When apps are configured, each row in the popup offers inline actions:

- **Edit** (`✎`) opens a small form to change the app's **name**, **workspace** and **window class**.
- **Remove** (`✕`) asks for confirmation before deleting the app.
- **Force relaunch** (`↻`, shown while an app is open) launches it again even if its window is already open or it is inside the launch grace period.
- **Refresh status** re-queries the per-app status on demand.
- **Settings** opens the dedicated settings panel (same as `omarchy-shell shell summon ltm.workspace-launcher`).
- Rows show a warning when an app's **executable is missing** or its **window class is not configured** (so the app cannot be matched to a window by class).

The popup is also keyboard-driven: right-clicking the bar icon focuses the filter field automatically. Type to filter by name, workspace or window class; use `↑`/`↓` to move the highlighted selection, `Enter` to launch the selected app, `1`–`9` to quick-launch the first nine filtered apps, `/` to jump back to the filter, and `Esc` to close the popup (while editing, `Esc` cancels the edit; in the setup wizard it closes the wizard). The selection follows the current filter and mouse clicks select the clicked row before launching it.

Edits and removals are performed by `bin/generate-hypr-rules --update-app INDEX` / `--remove-app INDEX` against the active profile, reusing the same schema validation, timestamped backup and atomic write as every other write. When `profiles` are configured, the active profile is passed automatically.

The same operations are available on the command line:

```bash
GEN=~/.config/omarchy/plugins/ltm.workspace-launcher/bin/generate-hypr-rules

# Update the 1st app (name, workspace, window class) from a JSON object on stdin
printf '%s\n' '{"name":"Chrome","workspace":2,"class":"google-chrome"}' \
  | "$GEN" --update-app 1

# Update app 2 inside a specific profile
printf '%s\n' '{"workspace":4}' | "$GEN" --profile Work --update-app 2

# Remove app 3 (from the active/default profile, or with --profile)
"$GEN" --remove-app 3
"$GEN" --profile Play --remove-app 1
```

`--update-app` accepts a JSON object with any of `name`, `workspace`, `class`, `classAliases`, `initialClass`, `process`, `matchTitle`, `titleAliases`, `enforceWorkspace` and `enforceTimeoutSeconds`. The whole resulting config is validated before anything is written, and an existing file is backed up first. `--update-app`/`--remove-app` use 1-based indexes into the app list, cannot be combined with other action flags, and refuse to leave a config with no valid apps.

Root-level settings are updated by `bin/generate-hypr-rules --update-config`, which reads a JSON patch from stdin with any of `icon`, `notify`, `launchGraceSeconds` (`0`–`300`), `keybind` and `defaultProfile`. An empty string (or `null`) for `keybind`/`defaultProfile` removes the field. The resulting config is validated with the full schema, the existing file is backed up with a timestamp and the write is atomic; unknown fields or invalid values are rejected without touching the file. `--update-config` cannot be combined with other action flags.

```bash
# Update root settings from stdin (e.g. from the settings panel)
printf '%s\n' '{"keybind":"SUPER + SHIFT + W","notify":true,"launchGraceSeconds":20}' \
  | "$GEN" --update-config

# Remove the keybind
printf '%s\n' '{"keybind":""}' | "$GEN" --update-config
```

To force-relaunch an already-open app (bypassing open-window detection and the launch grace period), pass `--force` to `bin/launch-setup` together with `--app`:

```bash
~/.config/omarchy/plugins/ltm.workspace-launcher/bin/launch-setup --app "Chrome" --force
```

`bin/launch-setup --status` also reports, per app, `executableMissing`, `classKnown` and a `warnings` list (`missing_executable`, `unknown_class`) so the popup can surface the same warnings.

3. Generate matching Hyprland silent workspace rules:

   ```bash
   ~/.config/omarchy/plugins/ltm.workspace-launcher/bin/generate-hypr-rules --write
   ```

   This writes `~/.config/hypr/workspace-launcher.lua` (backing up an existing file). With `"keybind": "SUPER + SHIFT + W"` in the JSON (or `--bind` on the command line), the same file also contains the integrated launcher shortcut. To bind the keyboard action menu, set `"menuKeybind": "SUPER + SHIFT + M"` or pass `--menu-bind "SUPER + SHIFT + M"`; `generate-hypr-rules` emits an `o.bind(...)` to `bin/workspace-launcher-menu`. Both shortcuts are regenerated automatically whenever `launch-setup` syncs the rules:

   ```lua
   -- Keybind: SUPER + SHIFT + W
   o.bind("SUPER + SHIFT + W", "Workspace Launcher", "'/abs/path/to/bin/launch-setup'")
   o.bind("SUPER + SHIFT + M", "Workspace Launcher Menu", "'/abs/path/to/bin/workspace-launcher-menu'")
   ```

   Then add this line to the end of `~/.config/hypr/hyprland.lua`:

   ```lua
   require("hypr.workspace-launcher")
   ```

   Use `--write PATH` to write to a different file if your `hyprland.lua` loads rules from elsewhere (e.g. `~/.config/hypr/windows.lua`). Validate with `hyprctl configerrors` after reloading Hyprland.

   The menu uses `omarchy-menu-select` first and falls back to `fzf` when the Omarchy picker is unavailable. Useful non-interactive modes:

   ```bash
   bin/workspace-launcher-menu --list
   bin/workspace-launcher-menu --action launch
   bin/workspace-launcher-menu --action profile:Work
   bin/workspace-launcher-menu --action doctor
   ```

   For AUR maintainers, update `pkgver` in `packaging/aur/PKGBUILD` to the plugin version and tag, then run `makepkg --printsrcinfo > .SRCINFO` from `packaging/aur/`. See [`packaging/aur/README.md`](packaging/aur/README.md) for packaging and publishing steps.

### Widget settings (`barWidget.defaults` + `barWidget.schema`)

The plugin declares its widget settings in `manifest.json`, so they can be set
with `omarchy bar set` or edited by Omarchy's settings UI. `workspace-launcher.json`
remains the primary configuration (and the popup/setup wizard remains the
primary editor for apps); any widget setting explicitly stored in `shell.json`
overrides the matching value from the JSON config. Fields left unset keep using
`workspace-launcher.json`, so existing configurations keep working unchanged.

| Setting | Type | Default | Behavior |
| --- | --- | --- | --- |
| `configPath` | path | `""` | Config file path; accepts `~` and `~/...`. Empty uses `~/.config/omarchy/workspace-launcher.json`. |
| `icon` | string | `""` | Overrides the bar icon (profile/config icon is used when empty). |
| `tooltip` | string | `""` | Overrides the tooltip text (generated tooltip is used when empty). |
| `notify` | boolean | `true` | Overrides `notify` from the config for launches. |
| `launchGraceSeconds` | integer (`0`–`300`) | `20` | Overrides `launchGraceSeconds` from the config for launches. |
| `keybind` | string | `""` | Overrides the root `keybind` when `launch-setup` auto-syncs the Lua rules for the default config. An explicit empty value disables the generated bind. |
| `defaultProfile` | string | `""` | Overrides `defaultProfile` from the config when no active profile is saved. |
| `apps` | string (JSON) | `""` | Advanced: a non-empty JSON array overriding the root `apps` list (profiles still take precedence). While active, inline edit/remove buttons are hidden because they edit the config file; use the popup/wizard or the JSON config to manage apps. |
| `badge` | enum (`Count`, `Dot`, `Highlight`, `None`) | `Count` | Live indicator on the bar icon. `Count` shows `open/total` next to the icon (hidden on vertical bars), `Dot` draws an accent dot while apps are missing, `Highlight` colors the icon accent while apps are missing, `None` disables the badge. Alerts still use the urgent color when enabled. |
| `alertHighlight` | boolean | `true` | Colors the icon in the urgent color when the config/status is broken, a configured executable is missing or the generated `~/.config/hypr/workspace-launcher.lua` file is absent while apps are configured. |
| `reminder` | enum (`Off`, `Once`, `Repeat`) | `Off` | Daily setup reminder: `Once` notifies once per day after `reminderAfterHour` if the setup has not been launched today; `Repeat` repeats every `reminderRepeatMinutes` until launched or silenced. See [Daily setup reminders](#daily-setup-reminders). |
| `reminderAfterHour` | integer (`0`–`23`) | `9` | Local hour after which the daily reminder may fire. |
| `reminderRepeatMinutes` | integer (`5`–`720`) | `60` | In `Repeat` mode, minutes between reminders while today's setup is still not launched/silenced. |
| `edgeGesture` | boolean | `false` | Opens the popup when the pointer is held against the right screen edge for one second (`Edge.qml`); closes it when the pointer leaves both the edge and popup. Disabled automatically when the bar is on the right edge. |

Scalar values are regular strings unless `--json` is passed; use `--json` for
booleans, integers and the `apps` JSON array:

```bash
omarchy bar set ltm.workspace-launcher icon "󱓞"
omarchy bar set ltm.workspace-launcher tooltip "Work Setup"
omarchy bar set ltm.workspace-launcher configPath "~/.config/omarchy/work-setup.json"
omarchy bar set ltm.workspace-launcher notify false --json
omarchy bar set ltm.workspace-launcher launchGraceSeconds 30 --json
omarchy bar set ltm.workspace-launcher keybind "SUPER + SHIFT + W"
omarchy bar set ltm.workspace-launcher defaultProfile "Work"
omarchy bar set ltm.workspace-launcher apps '[{"name":"Chrome","command":["/usr/bin/google-chrome-stable"],"class":"google-chrome","workspace":1}]' --json
omarchy bar set ltm.workspace-launcher badge Dot
omarchy bar set ltm.workspace-launcher alertHighlight false --json
```

Invalid values (wrong type, out-of-range grace period, malformed keybind or
invalid `apps` JSON) are ignored by the bar, which falls back to the config
file; the CLI flags that receive the resolved overrides validate them and exit
non-zero with a clear error. The widget forwards the active overrides to
`bin/launch-setup` through `--notify` / `--no-notify`, `--launch-grace SECONDS`,
`--bind KEYBIND` (empty string disables the bind) and `--apps-json JSON`, all of
which can also be used manually for one run:

```bash
~/.config/omarchy/plugins/ltm.workspace-launcher/bin/launch-setup --app "Chrome" --no-notify
~/.config/omarchy/plugins/ltm.workspace-launcher/bin/launch-setup --launch-grace 0
~/.config/omarchy/plugins/ltm.workspace-launcher/bin/launch-setup --bind "SUPER + SHIFT + ALT + W"
```

`--bind` only affects the automatic Hyprland rules sync for the default config
path (the same sync `launch-setup` already performs on launch).

### Background status service (`Service.qml`)

The plugin declares both `bar-widget` and `service` kinds in `manifest.json`;
`entryPoints.service` points to `Service.qml` and `keepLoaded: true` keeps the
service instance alive across plugin hot reloads. Omarchy's shell creates one
service per shell (shared by all monitors/bar widgets), and the widgets find it
through `bar.shell.serviceFor("ltm.workspace-launcher")` or the shared
`ServiceLink.js` fallback used by replacement/custom bars.

What the service does:

- Widgets push their resolved status arguments (`configPath` / `--config`,
  active profile and manifest setting overrides) with `configure(args)`. When
  the arguments change, the service clears the old state and refreshes.
- It runs `bin/launch-setup --status` at most once at a time, validates and
  bounds the JSON output (max 256 KiB, up to 64 entries, allowed statuses and
  warning codes only) and keeps in memory: `statuses` (name → status),
  `warnings` (name → warning list), `items` (name, status, workspace, warnings),
  `lastError`, `hasLoaded`, `lastUpdatedAt`, `refreshing` and counters such as
  `totalCount`, `openCount`, `launchingCount`, `missingCount`,
  `warningItemCount`, `missingExecutableCount`, `unknownClassCount`,
  `rulesAlert`, `hasProblems`.
- It watches the generated rules file (`~/.config/hypr/workspace-launcher.lua`,
  honoring `XDG_CONFIG_HOME`) and exposes `rulesPresent` / `rulesAlert`; the
  file is also re-checked after every successful status refresh.
- It polls every 10 seconds (`refreshIntervalMs`) while configured, and the
  widget requests an immediate refresh after launches/relaunches, after inline
  edits/removals or wizard saves, on popup open when the snapshot is older than
  2 seconds, and from the **Refresh status** button. `refreshIfStale(maxAgeMs)`
  avoids redundant runs; `refresh()` forces one.
- If a shell or replacement bar does not provide the service (or it fails to
  load), `BarWidget.qml` keeps its original on-demand `statusProcess` as
  fallback, so no existing installation breaks. When the service registers
  later, `ServiceLink.js` notifies the widgets and they switch to the shared
  live state automatically.

Example: with the popup open, statuses update in place as windows open/close
instead of staying frozen until the next click; the CLI output used by the
service is the same tested `--status` JSON:

```bash
~/.config/omarchy/plugins/ltm.workspace-launcher/bin/launch-setup --status
```

### Bar badge and alert highlight

The bar icon is no longer a fixed glyph. With `badge` (default `Count`):

- **`Count`** — shows the live `open/total` count after the icon (for example
  `3/5`), using accent while some apps are not open and normal bar color when
  all are open. Hidden on vertical bars to preserve the bar thickness.
- **`Dot`** — draws a small accent dot over the icon while any app is not open
  (`openCount < totalCount`), plus an urgent dot when an alert is active.
- **`Highlight`** — colors the icon in the theme accent while any app is not
  open.
- **`None`** — disables the badge; alert highlighting still applies when
  `alertHighlight` is enabled.

Independent of the badge mode, `alertHighlight` (default `true`) colors the
icon in the **urgent** color when any alert condition is true:

1. the status/config is broken (`invalid_config`, `profile_not_found`,
   `status_failed`, `invalid_status`, etc. — an unconfigured fresh install
   with `no_config`/`empty_config` is not treated as an error);
2. a configured executable is missing (`missingExecutableCount > 0` from the
   `--status` warnings), or
3. the generated rules file `~/.config/hypr/workspace-launcher.lua` is missing
   while apps are configured (detected live by `FileView`/`Service.qml` and
   re-checked after each status refresh).

The hover tooltip appends the live summary and alert reason (localized in
`en`, `pt-BR` and `es`), for example `Launch setup: Chrome, Slack · 1/2 open ·
Missing executable`. When the background service is unavailable, the widget
computes the same counts and alerts from its local fallback status process
(including watching the rules file locally). Clicking, middle-clicking and
scrolling work identically on the icon and on the count badge.

```bash
# Choose the badge style (string enum)
omarchy bar set ltm.workspace-launcher badge Count
omarchy bar set ltm.workspace-launcher badge Dot
omarchy bar set ltm.workspace-launcher badge Highlight
omarchy bar set ltm.workspace-launcher badge None

# Disable urgent alert highlighting
omarchy bar set ltm.workspace-launcher alertHighlight false --json
```

### Settings panel and shell/menu integration

`Settings.qml` is declared as the plugin's `panel` entry point (`kinds` now
include `bar-widget`, `service` and `panel`; `keepLoaded: true` keeps it warm).
It is a full-size overlay with a centered card, summoned on demand:

```bash
# Generic shell summon (payload is optional JSON; pass {"profile":"Work"} to preselect)
omarchy-shell shell summon ltm.workspace-launcher
omarchy-shell shell summon ltm.workspace-launcher '{"profile":"Work"}'

# Service IPC target (also works without a bar widget):
omarchy-shell ltm.workspace-launcher show
omarchy-shell ltm.workspace-launcher settings
omarchy-shell ltm.workspace-launcher toggle
omarchy-shell ltm.workspace-launcher hide
omarchy-shell ltm.workspace-launcher wizard
omarchy-shell ltm.workspace-launcher refresh
```

You can bind it in Hyprland like any other command (for example
`bind = SUPER, W, exec, omarchy-shell shell summon ltm.workspace-launcher`), or
add it to your menu/shortcut runner using the same command. The popup's
**Settings** button also opens the panel.

What the panel edits (always through the validated CLI, with timestamped
backup and atomic write):

- profile chips (when `profiles` are configured): choose which profile's apps
  are listed/edited; the selected profile is passed to `--update-app`/
  `--remove-app` via `--profile`;
- app list with **Edit** (`--update-app INDEX`, fields `name`, `workspace`,
  `class`, `matchTitle`) and **Remove** (`--remove-app INDEX`) with
  confirmation; `Esc` cancels an edit/removal before closing the panel;
- root settings (`--update-config`): bar icon, notifications on/off, launch
  grace (`0`–`300`), Hyprland keybind, default profile;
- **Reload config** re-reads the file; **Open setup wizard** closes the panel
  and asks the shared service to open the existing guided app picker in the
  focused bar popup (fallback: a warning if the service is unavailable).

The panel reads `configPath` from the widget's `shell.json` entry when set
(otherwise `~/.config/omarchy/workspace-launcher.json`) and notes when root
values are also overridden by widget settings in `shell.json`. It never
requires the bar widget to be present; the service IPC target
(`ltm.workspace-launcher`) stays registered while the plugin is enabled.

### Daily setup reminders

The background service can remind you (through `notify-send`) when the setup
of the day has not been launched yet. Enable and tune it with the widget
settings:

```bash
# Remind once a day after 09:00 (default schedule)
omarchy bar set ltm.workspace-launcher reminder Once
omarchy bar set ltm.workspace-launcher reminderAfterHour 9 --json

# Repeat every 60 minutes until launched or silenced
omarchy bar set ltm.workspace-launcher reminder Repeat
omarchy bar set ltm.workspace-launcher reminderRepeatMinutes 60 --json

# Turn reminders off (default)
omarchy bar set ltm.workspace-launcher reminder Off
```

How it works:

- The shared `Service.qml` timer checks once a minute while a reminder mode is
  enabled (and only after `reminderAfterHour`, in local time). It runs
  `bin/launch-setup --reminder-check` with the resolved config/profile/setting
  arguments, so the reminder follows the same config and profile as the widget.
- A reminder is sent only when today's set of configured apps has **not**
  already been launched today (checked against the persisted launch state
  `$XDG_STATE_HOME/omarchy-workspace-launcher/launches.json`) and none of those
  apps is currently open; if notifications are disabled (`notify: false` or the
  `--no-notify` override), no reminder is sent.
- Reminder state is persisted in
  `$XDG_STATE_HOME/omarchy-workspace-launcher/reminder.json`
  (`lastNotifiedDate`, `lastNotifiedAt`, `silencedDate`). `Once` sends at most
  one per day; `Repeat` sends again after `reminderRepeatMinutes` while still
  not launched/silenced.
- Silence the remainder of the day without changing settings:

  ```bash
  omarchy-shell ltm.workspace-launcher silence
  # or directly:
  ~/.config/omarchy/plugins/ltm.workspace-launcher/bin/launch-setup --reminder-silence
  ```

  The settings panel also has a **Silence reminder today** button; the IPC
  target also exposes `remind` to run a check immediately. Manual checks use
  `launch-setup --reminder-check --reminder-mode once|repeat
  --reminder-after-hour H --reminder-repeat-minutes N`.

### Accessibility

Keyboard, focus and screen-reader support are built into both the popup and
the settings panel:

- **Popup:** the filter field gets focus on open; `↑`/`↓` move the highlighted
  app, `Enter` launches it, `1`–`9` quick-launch filtered apps, `/` focuses the
  filter and `Esc` closes/cancels. `Tab`/`Shift+Tab` moves through the filter,
  profile/scene chips, app rows, per-app action buttons (edit, force relaunch,
  remove), Refresh/Settings/Launch and the wizard controls; focused controls
  show an accent focus border and activate with `Enter` or `Space`. These
  global popup shortcuts only intercept keys while the filter or the popup
  itself owns focus, so `Enter` on a focused button activates that button.
- **Settings panel:** all buttons, profile chips, app row actions and text
  fields are in the Tab order, show focus styling and activate with
  `Enter`/`Space`; `Esc` cancels an open edit/removal or closes the panel.
- **Screen readers / accessibility metadata:** interactive items carry
  `Accessible.role: Accessible.Button` (or native roles for text fields),
  localized `Accessible.name` and `Accessible.description`; icon-only buttons
  and chips have localized `tooltipText`/`PanelToolTip` tooltips; the bar icon
  and count badge expose the live tooltip and status description.
- Every displayed text in `BarWidget.qml` and `Settings.qml` uses
  `Text.PlainText` (no rich-text/markup interpretation of config or window
  data), validated by the test suite.

### Bar gestures and interactions

Extra gestures on the bar icon and in the popup:

- **Scroll (no modifier):** cycles the active profile when 2+ profiles are
  configured (existing behavior).
- **Shift+scroll on the bar icon:** switches Hyprland workspaces relative to
  the current monitor using `hl.dsp.focus({ workspace = "m+1" })` /
  `"m-1"` (the same direction as Omarchy's `SUPER + TAB` / `SUPER + SHIFT +
  TAB` bindings). A `WheelHandler` reads the wheel modifiers; a short fallback
  keeps plain scrolling working even if the handler does not see an event.
- **Drag an app row to another workspace:** start dragging an app row in the
  popup; a "Drag to a workspace" strip with workspace chips 1–10 appears along
  with a ghost label, and the chip under the pointer highlights. Dropping on a
  chip updates that app's `workspace` through the same validated
  `bin/generate-hypr-rules --update-app INDEX` path used by the inline editor
  (timestamped backup + atomic write, status refresh and "App updated" notice).
  Releasing without dragging launches the app as a click does; `Esc` cancels a
  drag. Dragging is disabled while the read-only JSON `apps` setting override
  is active.
- **Edge gesture to open the popup:** enable `edgeGesture` and hold the pointer
  against the right screen edge for one second:

  ```bash
  omarchy bar set ltm.workspace-launcher edgeGesture true --json
  ```

  `Edge.qml` (`PanelWindow`, 1 px at the right edge, top layer, never keyboard
  focused) emits `reached` after one second of hover. The popup opens in
  peeking mode and closes again after 350 ms once the pointer leaves both the
  edge and the popup. It is automatically disabled when the bar is on the right
  edge.

### Layout snapshots, portable profiles and AC power

Profiles can capture and restore window placement. `--snapshot-profile NAME` reads mapped Hyprland clients and stores their workspace plus, when available, the monitor connector, floating state, size, position and fullscreen/maximize state. Generated Lua uses Omarchy's `o.window(match, rules)` helper. The optional app fields are `monitor`, `floating`, `size: [width, height]`, `move: [x, y]`, and `fullscreen` (`false`/`0` normal, `1` maximize, `2` fullscreen, `3` both).

Export a portable profile with `bin/generate-hypr-rules --export-profile NAME` (JSON to stdout) or `--export-profile NAME --output FILE`. The envelope uses format `omarchy-workspace-launcher-profile` and schema version `1`; absolute executable paths are reduced to portable executable names and matching `.desktop` IDs are included when found. Import with `--import-profile FILE`, optionally setting `--profile-name NAME`; an existing name is protected unless `--force` is supplied. Imported commands resolve through desktop IDs/classes and then `PATH`, and unresolved programs remain as portable names with a warning. Settings provides export and import controls.

Set profile (or simple root config) `requireAC: true` to pause launches while the notebook is on battery. `launch-setup --status` reports `onAC`, `requireAC`, and `batteryBlocked`. A blocked normal launch exits with code `2` and sends a notification unless notifications are disabled. Use `--force-battery` to launch anyway. Systems without a `Mains` power supply are treated as connected to AC; tests can point `OMARCHY_WL_POWER_SUPPLY_DIR` at a mock supply directory.

### Diagnostics (`--doctor` / `--validate`)

Run a read-only diagnosis of the installation and configuration:

```bash
GEN=~/.config/omarchy/plugins/ltm.workspace-launcher/bin/generate-hypr-rules

"$GEN" --doctor
"$GEN" --validate
"$GEN" --doctor --config ~/.config/omarchy/work-setup.json
"$GEN" --doctor --json
```

`--doctor` and `--validate` are aliases. The report checks:

- config file existence/readability, valid JSON and schema validation (`notify`,
  `icon`, `launchGraceSeconds`, `keybind`, `defaultProfile`, `apps`, `profiles`,
  `scenes`, `configVersion`);
- invalid or duplicate workspaces, duplicate class selectors (`class`,
  `classAliases`, `initialClass`) and duplicate titles (`matchTitle`,
  `titleAliases`) within each app list, plus invalid alias arrays/entries;
- whether each configured app executable exists (`PATH` or absolute path);
- execute permission of `bin/*` scripts;
- external tools used by the flow: `hyprctl`, `uwsm-app`, `notify-send`, `luac`;
- whether `~/.config/hypr/workspace-launcher.lua` exists and
  `~/.config/hypr/hyprland.lua` contains `require("hypr.workspace-launcher")`.

Errors fail with exit code `1`; warnings (such as missing generated rules,
missing `hyprland.lua` require, or optional tools not installed) are shown but
do not fail the diagnosis. `--doctor` never writes files, creates backups or
reloads Hyprland. Use `--json` for machine-readable output in automation.

### Support report (`--support-report`)

Bundle everything needed to diagnose a problem into one shareable, sanitized
artifact:

```bash
GEN=~/.config/omarchy/plugins/ltm.workspace-launcher/bin/generate-hypr-rules

# Write JSON (inferred from .json), atomically
"$GEN" --support-report ~/workspace-launcher-support.json

# Write plain text to a file
"$GEN" --support-report ~/workspace-launcher-support.txt

# Print to stdout (text by default, JSON with --json or --format json)
"$GEN" --support-report
"$GEN" --support-report --format json --config ~/.config/omarchy/work-setup.json
```

The report includes:

- plugin id/version (read from `manifest.json`) and generation timestamp;
- uname/OS/kernel/machine and Python version (hostname/user omitted);
- tools found (`hyprctl`, `uwsm-app`, `notify-send`, `luac`, home paths
  replaced with `~`);
- `workspace-launcher.lua` and `hyprland.lua` state (exists, size, non-empty,
  `requiresWorkspaceLauncher`);
- the full `--doctor --json` report;
- sanitized config JSON (`config.path`, `exists`, `valid`, `error`, `data`);
- sanitized `hyprctl clients -j`, `hyprctl version` and
  `hyprctl configerrors`.

Sanitization replaces the home directory with `~`, masks URL credentials
(`https://<redacted>@host`), redacts `Bearer`/`Basic` tokens, sensitive
assignment values (`password=`, `token=`, `secret=`, `api_key=`, ...), and
sensitive command-line flags (including the following argument for
`--password <value>` style flags). The support report is read-only for the
config, rules and backups; it never writes or reloads anything except the
output PATH you pass. `--support-report` cannot be combined with other action
flags, and `--format` requires `--support-report`.

### Listing and restoring backups safely

Every config write (`--write`, `--init --force`, `--import`, `--update-app`,
`--remove-app`, `--update-config`, `--migrate`, `--restore-backup`) creates a
timestamped backup next to the config (`<name>.bak.<timestamp_ns>`). List and
restore them:

```bash
GEN=~/.config/omarchy/plugins/ltm.workspace-launcher/bin/generate-hypr-rules

# Human-readable list (newest first, valid/invalid, size, path); read-only
"$GEN" --list-backups

# Machine-readable list
"$GEN" --list-backups --json

# Restore the newest valid backup (backs up the current config first)
"$GEN" --restore-backup latest

# Restore a specific backup file
"$GEN" --restore-backup ~/.config/omarchy/workspace-launcher.json.bak.1766...
```

`--list-backups` scans `<config>.bak.*` beside `--config` (default
`~/.config/omarchy/workspace-launcher.json`), reports `path`, `name`, `mtime`,
`bytes`, `valid` (full schema validation) and sorts newest-first. Invalid
backups are shown with `valid: false` and their error. `--restore-backup
PATH|latest` validates the chosen backup with the full config schema and
leaves the current config untouched if the backup is missing, malformed or
invalid; on success it backs up the current destination (timestamped) and
writes atomically. `latest` picks the newest **valid** backup. Both flags are
conflicts with other action flags and `--profile`.

### Configuration schema versioning and migration

The configuration file (`workspace-launcher.json`) has its own optional
`configVersion` integer, independent from `schemaVersion` in `manifest.json`
(which describes the plugin manifest, not the user config). The current config
version is `1`; a config without `configVersion` is treated as legacy version
`1`, so older configurations keep working unchanged.

When a future release needs to change the config schema incompatibly, it will
bump `configVersion` and ship a migration step. `bin/generate-hypr-rules
--migrate` upgrades a config in place — stamping `configVersion`, running any
pending migration steps, validating the result, creating a timestamped backup
and writing atomically:

```bash
GEN=~/.config/omarchy/plugins/ltm.workspace-launcher/bin/generate-hypr-rules

# Stamp/upgrade the default config to the current configVersion (with backup)
"$GEN" --migrate

# Migrate a specific config file
"$GEN" --config ~/.config/omarchy/work-setup.json --migrate
```

`--migrate` is a no-op (no write, no backup) when the config is already at the
current version. A config whose `configVersion` is newer than this plugin
supports is rejected by `--migrate`, `--doctor`, `--import`, `--update-app`,
`--remove-app`, `--preview`/`--write` and `bin/launch-setup`, so a downgraded
plugin never silently misreads a newer config. `--doctor` reports a missing
`configVersion` as a warning (suggesting `--migrate`) and an unsupported one as
an error.

## Validation & Tests

```bash
omarchy plugin validate .
qmllint -I "${OMARCHY_PATH:-/usr/share/omarchy}/shell" BarWidget.qml
qmllint -I "${OMARCHY_PATH:-/usr/share/omarchy}/shell" Service.qml
qmllint -I "${OMARCHY_PATH:-/usr/share/omarchy}/shell" Settings.qml
qmllint -I "${OMARCHY_PATH:-/usr/share/omarchy}/shell" Edge.qml
./tests/test-scripts.sh
```

### Continuous integration (GitHub Actions)

The [`.github/workflows/validate.yml`](.github/workflows/validate.yml) workflow runs on every push to `main`, on every pull request, and on manual dispatch. Two independent jobs run in parallel with read-only repository permissions, and each fails immediately when a command exits non-zero:

- **Shell and Python tests:** runs on `ubuntu-latest`, installs `jq` and `lua5.4` (with a `luac` symlink) and runs `./tests/test-scripts.sh`.
- **Omarchy validators:** fetches Omarchy's `bin/` validator and `shell/` QML modules, then runs `omarchy plugin validate .` and `qmllint -I <omarchy>/shell BarWidget.qml` inside an Arch Linux container with Qt 6.

The status badge at the top of this README reflects the latest run on `main`. You can reproduce the jobs locally with the commands above and with `docker run --rm -v "$PWD:/work:ro" archlinux:base ...` if Docker is available.

## Versioning and releases

This project follows [Semantic Versioning](https://semver.org/) (`MAJOR.MINOR.PATCH`). The current version lives in [`manifest.json`](manifest.json) and the full history in [`CHANGELOG.md`](CHANGELOG.md):

- **MAJOR** — incompatible changes to the configuration schema, CLI flags or plugin contract that require updating existing configs.
- **MINOR** — backwards-compatible features such as new optional config fields, CLI flags, templates, diagnostics or localizations.
- **PATCH** — backwards-compatible fixes, documentation and metadata updates.

Every release:

1. bumps `version` in `manifest.json`;
2. moves the `[Unreleased]` entries in `CHANGELOG.md` into a dated `## [X.Y.Z] - YYYY-MM-DD` section (listing features, fixes and any schema changes);
3. is published as an annotated `vX.Y.Z` git tag and a matching [GitHub Release](https://github.com/lucasthalesmaxi-hub/omarchy-workspace-launcher/releases) pointing at the release commit.

Configuration compatibility is tracked separately: the config's optional
`configVersion` (currently `1`, see [Configuration schema versioning and
migration](#configuration-schema-versioning-and-migration)) governs migration,
while `schemaVersion: 1` remains the current plugin manifest schema. The
optional fields added in 1.1.0 (`classAliases`, `initialClass`, `titleAliases`)
do not require migrating 1.0.0 configurations.

## Troubleshooting

### 1. An app launches but lands on the wrong (or no) workspace

The silent-workspace behavior comes from the generated Lua rules, not from the
launch command itself:

1. Regenerate the rules from your config:
   ```bash
   ~/.config/omarchy/plugins/ltm.workspace-launcher/bin/generate-hypr-rules --write
   ```
2. Make sure `~/.config/hypr/hyprland.lua` still contains
   `require("hypr.workspace-launcher")` at the end.
3. Validate Hyprland without restarting your session:
   ```bash
   hyprctl configerrors
   ```
   A clean run prints nothing (or only "OK"-style output); any reported error
   points at the exact line to fix.

Remember that Hyprland evaluates `initialClass` when a window is first created.
Apps that rename their class/title after mapping may need `classAliases`,
`initialClass`, `titleAliases`, `matchTitle` or `enforceWorkspace` (see below).

### 2. Flatpak and Snap apps

Flatpak/Snap packages often expose a different window class than the native
build. Two things help:

- `bin/generate-hypr-rules --discover` already prefers `StartupWMClass` from the
  `.desktop` file and falls back to the desktop file ID when it is absent.
- Flatpak exports its `.desktop` entries under
  `~/.local/share/flatpak/exports/share/applications` and
  `/var/lib/flatpak/exports/share/applications`, both of which are scanned.

If the discovered class still does not match, cross-reference the running window:

```bash
GEN=~/.config/omarchy/plugins/ltm.workspace-launcher/bin/generate-hypr-rules
"$GEN" --discover "chrome" --running
```

Each entry then reports `observedClasses` (window `class` + `initialClass`) and
`observedTitles` (window `title` + `initialTitle`). Copy those real values into
`class`/`classAliases`/`initialClass` so the same JSON keeps working across the
native, Flatpak and Snap builds.

### 3. Electron apps that change class or title after mapping

Electron apps (VS Code, Slack, Discord, some games and launchers) frequently map
with one class/title and change it a moment later. Use the flexible selectors
together so the window is detected both at mapping time and afterwards:

```json
{
  "name": "Code",
  "command": ["/usr/bin/code"],
  "class": "code",
  "classAliases": ["Code", "electron"],
  "initialClass": "code",
  "matchTitle": "Visual Studio Code",
  "titleAliases": ["Code - Insiders"],
  "workspace": 2
}
```

- `class` / `classAliases` / `initialClass` are combined into one anchored class
  regex, and `matchTitle` / `titleAliases` into one anchored title regex.
- If the app is already running when the rule changes, `enforceWorkspace: true`
  moves a matching window that appears late onto the configured workspace (with
  an optional `enforceTimeoutSeconds`, default `12`, clamped to `1`–`30`).

### 4. Finding the real class/title with `hyprctl`

When a selector is not matching, inspect the live windows directly:

```bash
hyprctl clients -j
```

Look for `class`, `initialClass`, `title` and `initialTitle`. For a filtered,
`.desktop`-aware version, use the plugin's discovery cross-reference:

```bash
~/.config/omarchy/plugins/ltm.workspace-launcher/bin/generate-hypr-rules --discover --running
```

### 5. Step-by-step diagnostics and setup

A recommended order when something is off:

```bash
GEN=~/.config/omarchy/plugins/ltm.workspace-launcher/bin/generate-hypr-rules

# 1. Read-only diagnosis of config, executables, tools and Hyprland integration:
"$GEN" --doctor          # human-readable
"$GEN" --doctor --json   # machine-readable

# 2. Discover what is installed (and, with --running, its real window values):
"$GEN" --discover
"$GEN" --discover "chrome,steam,code" --running

# 3. (Re)create a config from installed apps, or migrate an existing one:
"$GEN" --init
"$GEN" --init --apps "steam,google chrome,qbittorrent"
"$GEN" --migrate

# 4. Generate the rules and check Hyprland:
"$GEN" --write
hyprctl configerrors
```

`--doctor` never writes, backs up or reloads anything; it exits `0` when there
are no errors and `1` otherwise (warnings such as missing rules or missing
`hyprland.lua` require do not fail it).

### 6. Full reference config

```json
{
  "icon": "󰊗",
  "notify": true,
  "launchGraceSeconds": 20,
  "keybind": "SUPER + SHIFT + W",
  "configVersion": 1,
  "defaultProfile": "Work",
  "profiles": [
    {
      "name": "Work",
      "icon": "󰈙",
      "apps": [
        {
          "name": "Google Chrome",
          "command": ["/usr/bin/google-chrome-stable"],
          "class": "google-chrome",
          "classAliases": ["Google-chrome", "google-chrome-stable"],
          "workspace": 1
        },
        {
          "name": "Code",
          "command": ["/usr/bin/code"],
          "class": "code",
          "classAliases": ["Code", "electron"],
          "initialClass": "code",
          "matchTitle": "Visual Studio Code",
          "workspace": 2,
          "enforceWorkspace": true,
          "enforceTimeoutSeconds": 15
        }
      ]
    },
    {
      "name": "Personal",
      "apps": [
        {
          "name": "Steam",
          "command": ["/usr/bin/steam"],
          "class": "steam",
          "workspace": 3
        }
      ]
    }
  ]
}
```

This exercises `keybind`, multiple `profiles` with `defaultProfile`, and the
flexible `classAliases`/`initialClass`/`matchTitle`/`enforceWorkspace` selectors
in one config.

## Changelog

Changes, release notes and improvement progress are recorded in [CHANGELOG.md](CHANGELOG.md).

## License

MIT © 2026 Lucas Thales Maxi — see [LICENSE](LICENSE).
