# omarchy-workspace-launcher

A lightweight, native **Omarchy 4.5 / 4.6+** bar widget plugin that launches a configurable list of applications **idempotently** into **silent Hyprland workspaces** on click — without autostarting them at login.

![Workspace Launcher preview](preview.png)

[![Validate](https://github.com/lucasthalesmaxi-hub/omarchy-workspace-launcher/actions/workflows/validate.yml/badge.svg?branch=main)](https://github.com/lucasthalesmaxi-hub/omarchy-workspace-launcher/actions/workflows/validate.yml)
[![Release](https://img.shields.io/github/v/release/lucasthalesmaxi-hub/omarchy-workspace-launcher?label=release)](https://github.com/lucasthalesmaxi-hub/omarchy-workspace-launcher/releases)

## Features

- **No hardcoded apps:** everything lives in `~/.config/omarchy/workspace-launcher.json` (or a widget `configPath` override), with validated JSON, schema versions and automatic timestamped backups.
- **Idempotent, detached launching:** skips open apps and apps still inside the launch grace period, starts missing ones via `uwsm-app --` in a detached session, and is tray-aware (window selectors are authoritative; a background process without a window counts as closed).
- **Flexible matching and workspaces:** `class`, `classAliases`, `initialClass`, `matchTitle`, `titleAliases`, `process`, `enforceWorkspace`, and generated anchored `o.window()` silent-workspace Lua rules with layout fields (`monitor`, `floating`, `size`, `move`, `fullscreen`/`maximize`).
- **Profiles, scenes and session tools:** multiple `profiles`, named `scenes`, `--snapshot-profile`, `--teardown`, `--switch-profile`, `delaySeconds`, `waitForClass`, argv-only `preCommand`/`postCommand`, `autoSwitchOnMonitor`, and `requireAC`/`--force-battery`.
- **No shell injection:** argv arrays everywhere (apps, hooks, workers), sanitized markup in notifications, `Text.PlainText` in every QML text, atomic writes and private state files.
- **Discovery, setup and sharing:** `--discover [--running]`, `--init [--apps|--template|--from-json]`, `--preview`/`--dry-run`, `--export`/`--import`, portable `--export-profile`/`--import-profile`, `--doctor`/`--validate` (`--json`, `--fix`), `--support-report`, `--list-backups`/`--restore-backup`, `--migrate`.
- **Keyboard menu and keybinds:** `bin/workspace-launcher-menu` (`omarchy-menu-select` with `fzf` fallback, `--list`, `--action`) plus `o.bind()` generation for `keybind` and `menuKeybind`.
- **Native bar UI:** badge modes (`Progress`/`Count`/`Dot`/`Highlight`/`None`), urgent alerts, live tooltip, searchable keyboard popup, visual setup wizard, inline edit/remove/force-relaunch, drag-to-workspace, `Shift+scroll` workspace switching and optional right-edge `edgeGesture` (`Edge.qml`).
- **Shared live service:** `Service.qml` (`kind: service`, `keepLoaded: true`) with Hyprland `.socket2.sock` events, debounced `--status` refreshes, sanitized in-memory state, IPC target `ltm.workspace-launcher`, daily reminders and per-monitor profile switching; widgets keep a local fallback when no service is available.
- **Settings panel:** `Settings.qml` (`kind: panel`, summoned with `omarchy-shell shell summon ltm.workspace-launcher`) edits apps, profiles and root fields through the validated CLI, with focused-window capture, profile snapshots, template merge, app reorder, portable profile import/export and doctor repair.
- **Workspace preview and layouts:** `WorkspacePreview.qml` draws a live per-workspace tiling preview from real Hyprland metrics (monitor area, gaps, borders, rounding, `mfact`, `column_width`, active layout, configured apps and live `hyprctl clients -j` windows) with per-workspace layout toggles (`dwindle`/`floating`/`scrolling`) persisted like `Super + L`; adapted from MIT-licensed `yesheytenzin/auto-workspace` (see [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)).
- **Declarative widget settings:** `barWidget.defaults` + `barWidget.schema` for 14 settings (`configPath`, `icon`, `tooltip`, `notify`, `launchGraceSeconds`, `keybind`, `defaultProfile`, `apps`, `badge`, `alertHighlight`, `reminder`, `reminderAfterHour`, `reminderRepeatMinutes`, `edgeGesture`), configurable with `omarchy bar set` or the Omarchy settings UI.
- **Accessibility and i18n:** keyboard navigation, visible focus, `Accessible.role`/`name`/`description`, localized tooltips and `en` / `pt-BR` / `es` catalogs with parity checks.
- **Tested and packaged:** 46 shell/Python test blocks, popup layout/i18n text-fit checks, privacy-safe live visual capture (private 0700 output, cropped popup-only screenshots), GitHub Actions CI (tests + Omarchy validators/`qmllint`), Arch/AUR `PKGBUILD` and `preview.png`.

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

```bash
GEN=~/.config/omarchy/plugins/ltm.workspace-launcher/bin/generate-hypr-rules
LAUNCH=~/.config/omarchy/plugins/ltm.workspace-launcher/bin/launch-setup
```

### Quick start

1. Create `~/.config/omarchy/workspace-launcher.json` (copy the example, generate from installed apps, start from a template, or use the popup's visual setup wizard):

   ```bash
   cp ~/.config/omarchy/plugins/ltm.workspace-launcher/examples/workspace-launcher.json \
      ~/.config/omarchy/workspace-launcher.json

   "$GEN" --discover "chrome,steam,code" --running   # installed apps + live window classes/titles
   "$GEN" --init --apps "steam,google chrome,qbittorrent"
   "$GEN" --init --template work                    # work | gaming | minimal
   "$GEN" --preview                                 # rules to stdout, no writes/backups
   "$GEN" --export > backup.json                    # or --export Work for one profile
   "$GEN" --import backup.json                      # validates, backs up and writes atomically
   "$GEN" --doctor                                  # read-only diagnostics
   ```

   `--discover` scans XDG/Flatpak `.desktop` entries (ignoring `Hidden`/`NoDisplay`, stripping field codes and preferring `StartupWMClass`); `--running` adds `running`, `observedClasses`, `observedTitles` and `windows` from `hyprctl clients -j`. `--init [PATH]` refuses to overwrite without `--force` (timestamped backup first) and validates templates/`--from-json` (stdin config) through the same backup + atomic-write path. `--preview`/`--dry-run` never modify files or backups. `--export` prints pretty JSON; `--import PATH` (or `-`) validates the full schema before touching `--config`.

2. Edit the config. All fields are optional except the app entries:

   ```json
   {
     "icon": "󰕰",
     "notify": true,
     "launchGraceSeconds": 20,
     "keybind": "SUPER + SHIFT + W",
     "configVersion": 1,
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
         "initialClass": "code",
         "matchTitle": "Visual Studio Code",
         "workspace": 2,
         "enforceWorkspace": true
       }
     ]
   }
   ```

   - `command`: argv array of 1–32 non-empty strings (a bare string is rejected).
   - `workspace`: positive integer or non-empty string (`silent` is added in generated rules).
   - Window selectors: `class`, `classAliases` (≤32), `initialClass`, `matchTitle` (≤120 chars), `titleAliases` (≤32). Class selectors match the window's `class`/`initialClass`; title selectors match `title`; when both kinds are set, both must match. Generated Lua combines selectors into one anchored regex such as `"^(foo|bar)$"`.
   - `process`: exact process name (works for names longer than 15 chars via `/proc`); used only when no window selector is configured, so a tray app without a visible window can be relaunched. `enforceWorkspace` (with `enforceTimeoutSeconds`, default 12, clamped 1–30) moves a matching window that appears late to the configured workspace.
   - Layout fields: `monitor` (connector name), `floating` (bool), `size: [w, h]`, `move: [x, y]`, `fullscreen` (`false`/`0` normal, `1` maximize, `2` fullscreen, `3` both). `icon` accepts a theme icon name or absolute image path; when empty, status resolves `Icon=` from `.desktop` entries.
   - Session fields: `delaySeconds` (0–30), `waitForClass` (wait up to 15 s for a window class before launching), `desktopId` (portable profiles).
   - Root fields: `configVersion` (current `1`), `icon`, `notify`, `launchGraceSeconds` (0–300), `keybind`, `menuKeybind`, `requireAC`, `defaultProfile`, `preCommand`/`postCommand` (argv arrays), `apps`, `profiles`, `scenes`.
   - Per-app or root `notify: false` silences notifications; config paths follow `XDG_CONFIG_HOME` (default `~/.config`). Limits: 1 MiB config, 32 apps per list, 80-char names. Missing/invalid config is reported through notifications or JSON in `--dry-run`.

   > **Note:** Hyprland evaluates `initialClass` when a window is created. Electron, Steam, Wine/Proton and Flatpak/Snap apps may change class/title after mapping; check `hyprctl clients -j` or `--discover --running`, then add aliases/title selectors or `enforceWorkspace: true`.

### Multiple profiles (`profiles`)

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
        { "name": "Slack", "command": ["/usr/bin/slack"], "class": "Slack", "workspace": 1 }
      ]
    },
    {
      "name": "Personal",
      "apps": [
        { "name": "Steam", "command": ["/usr/bin/steam"], "class": "steam", "workspace": 3, "enforceWorkspace": true }
      ]
    }
  ]
}
```

Each profile has a unique `name` (≤40 chars), optional `icon`, `requireAC`, `autoSwitchOnMonitor` (connector such as `HDMI-A-1`) and `preCommand`/`postCommand`. The active profile is selected from `defaultProfile`/first profile or the persisted `active-profile` state; switch it with popup chips, middle-click/scroll on the bar icon, `"$LAUNCH" --profile Work`, or `"$LAUNCH" --switch-profile Work`. Rules cover all profiles at once (`--profile Work` limits generation). `--monitor-added NAME` (used by the service) switches to the profile configured for that monitor.

### Scenes (`scenes`)

Scenes are named groups of apps independent of the active profile:

```json
{
  "scenes": [
    { "name": "Dev", "icon": "󰅩", "apps": [
      { "name": "Editor", "command": ["/usr/bin/code"], "class": "code", "workspace": 2 }
    ] }
  ]
}
```

Up to 16 scenes (`name` 1–40 chars, optional `icon`, `apps` with the usual validation). Launch with `"$LAUNCH" --scene Dev` (repeatable or comma-separated; compose with `--profile Work`); popup scene chips launch immediately; rules always include scene apps.

### Session, layout and power

```bash
"$GEN" --snapshot-profile Work          # capture mapped windows + layout into a profile
"$LAUNCH" --profile Work --teardown --dry-run
"$LAUNCH" --profile Work --teardown     # close only matching setup windows
"$LAUNCH" --app "Chrome" --focus        # launch if needed, move to workspace and focus
"$LAUNCH" --doctor --fix                # repair stale rules/require line (no Hyprland reload)
```

- `--snapshot-profile NAME` reads `hyprctl clients -j`, records workspace and layout (monitor connector, floating, size, position, fullscreen/maximize), preserves existing icon/hooks, and writes atomically with a timestamped backup. `--capture-window` prints a validated app entry for the active window.
- `--teardown` validates each window address before closing; `--doctor --fix` regenerates rules and ensures `require("hypr.workspace-launcher")` in `hyprland.lua` without reloading.
- Portable profiles: `"$GEN" --export-profile Work [--output FILE]` writes a versioned envelope (`omarchy-workspace-launcher-profile` v1) with portable executable names and `.desktop` IDs; `"$GEN" --import-profile FILE [--profile-name NAME] [--force]` resolves commands by desktop/classes/PATH (unresolved wrappers stay portable with a warning) and protects existing names.
- Energy: root or profile `requireAC: true` blocks normal launches on battery (exit code `2` with notification); use `"$LAUNCH" --force-battery` to override. `--status` exposes `onAC`, `requireAC` and `batteryBlocked`.

### Managing apps from the popup and CLI

Popup rows support inline **Edit** (`name`, `workspace`, `class`), **Remove** (confirmation), **Force relaunch**, **Refresh status**, warnings for missing executable or unconfigured window class, and buttons for Launch, Settings and the visual setup wizard. All writes go through validated CLI flags with timestamped backup and atomic replacement:

```bash
printf '%s\n' '{"name":"Chrome","workspace":2,"class":"google-chrome"}' | "$GEN" --update-app 1
printf '%s\n' '{"workspace":4}' | "$GEN" --profile Work --update-app 2
"$GEN" --remove-app 3
printf '%s\n' '{"icon":"󰕰","notify":true,"keybind":"SUPER + SHIFT + W","requireAC":false}' | "$GEN" --update-config
"$LAUNCH" --app "Chrome" --force         # bypass open/grace checks
"$LAUNCH" --status                       # JSON per-app state + warnings + AC state
```

`--update-config` accepts `icon`, `notify`, `launchGraceSeconds`, `keybind`, `menuKeybind`, `defaultProfile` and `requireAC` (empty/null removes keybind/default profile). Action flags cannot be combined. `--status` reports `open`/`closed`/`launching`/`missing`/`unknown`, `executableMissing`, `classKnown` and `warnings` (`missing_executable`, `unknown_class`).

### Widget settings (`barWidget.defaults` + `barWidget.schema`)

`manifest.json` exposes 14 declarative settings editable with `omarchy bar set` or Omarchy's settings UI. Explicit widget values override `workspace-launcher.json`; unset fields keep using the config file.

| Setting | Type | Default | Behavior |
| --- | --- | --- | --- |
| `configPath` | path | `""` | Config file path (`~` expanded); empty uses `~/.config/omarchy/workspace-launcher.json`. |
| `icon` | string | `""` | Overrides the bar icon (active profile/config icon otherwise). |
| `tooltip` | string | `""` | Overrides generated tooltip text. |
| `notify` | boolean | `true` | Overrides `notify` from the config. |
| `launchGraceSeconds` | integer 0–300 | `20` | Overrides the launch grace period. |
| `keybind` | string | `""` | Overrides root `keybind` during auto-sync; empty disables it. |
| `defaultProfile` | string | `""` | Overrides `defaultProfile` when no active profile is saved. |
| `apps` | JSON string | `""` | Advanced: non-empty JSON array overriding root `apps` (profiles still win); inline edits hidden while active. |
| `badge` | enum `Progress`/`Count`/`Dot`/`Highlight`/`None` | `Progress` | Live bar indicator: accent capsule that fills proportionally as apps open and disappears once everything is open or starting (hidden on vertical bars, where the icon still takes the accent), single missing-app number, accent dot, accent icon while apps are missing, or off. |
| `alertHighlight` | boolean | `true` | Urgent icon color when status/config is broken, an executable is missing, or rules are missing while apps are configured. |
| `reminder` | enum `Off`/`Once`/`Repeat` | `Off` | Daily setup reminder after `reminderAfterHour` if today's setup was not launched/silenced. |
| `reminderAfterHour` | integer 0–23 | `9` | Local hour after which reminders may fire. |
| `reminderRepeatMinutes` | integer 5–720 | `60` | Repeat interval in `Repeat` mode. |
| `edgeGesture` | boolean | `false` | Hold the pointer on the right screen edge for one second to open the popup (`Edge.qml`); disabled when the bar is on the right edge. |

```bash
omarchy bar set ltm.workspace-launcher icon "󱓞"
omarchy bar set ltm.workspace-launcher tooltip "Work Setup"
omarchy bar set ltm.workspace-launcher configPath "~/.config/omarchy/work-setup.json"
omarchy bar set ltm.workspace-launcher notify false --json
omarchy bar set ltm.workspace-launcher launchGraceSeconds 30 --json
omarchy bar set ltm.workspace-launcher defaultProfile "Work"
omarchy bar set ltm.workspace-launcher badge Dot
omarchy bar set ltm.workspace-launcher alertHighlight false --json
```

Use `--json` for booleans, numbers and JSON values. Invalid values are ignored by the bar and rejected by the CLI; the widget forwards explicit overrides as `--notify`/`--no-notify`, `--launch-grace SECONDS`, `--bind KEYBIND` and `--apps-json JSON`.

### Background status service (`Service.qml`)

`Service.qml` is a single shared `kind: service` instance (`keepLoaded: true`) with live state: `statuses`, `warnings`, `items`, `lastError`, `hasLoaded`, `lastUpdatedAt`, `refreshing`, counters (`totalCount`, `openCount`, `launchingCount`, `missingCount`, `warningItemCount`, `missingExecutableCount`, `unknownClassCount`), `onAC`/`requireAC`/`batteryBlocked` and `rulesPresent`/`rulesAlert`. It runs `"$LAUNCH" --status` one at a time (bounded/validated output), polls every 10 s, listens to Hyprland `.socket2.sock` open/close/move/monitor events with a 250 ms debounce, watches `workspace-launcher.lua`, and exposes `configure(args)`, `refresh()`, `refreshIfStale(ms)`. Widgets resolve it via `bar.shell.serviceFor(moduleName)` or `ServiceLink.js` and keep their own on-demand status process as fallback.

The service `IpcHandler` target `ltm.workspace-launcher` accepts `show`/`open`, `settings`, `wizard`, `hide`/`close`, `toggle`, `refresh`, `silence`, `remind`, `launch`, `launchProfile PROFILE`, `teardown`, `teardownProfile PROFILE`, `switchProfile PROFILE`, `refreshStatus`, `togglePopup` and `doctor`.

### Bar badge and alert highlight

`badge` controls the live indicator: `Progress` (default) draws a thin accent capsule beside the icon filled by the proportion of configured apps actually open (animated as windows map) and hides it, along with the accent on the icon, once every app is open or starting; on vertical bars it falls back to coloring the icon accent while apps are missing. `Count` shows a single accent number with how many configured apps are not open yet and hides itself once every app is open or starting, `Dot` draws an accent dot, `Highlight` colors the icon in the accent color, and `None` disables it. The tooltip keeps the `open/total` summary in every mode. With `alertHighlight` enabled, the icon turns urgent when the status/config is broken (fresh unconfigured `no_config`/`empty_config` is not treated as an error), a configured executable is missing, or generated rules are absent while apps are configured. The tooltip appends the live summary and alert reason in all three languages.

### Settings panel and shell/menu integration

`Settings.qml` is the `kind: panel` overlay:

```bash
omarchy-shell shell summon ltm.workspace-launcher
omarchy-shell shell summon ltm.workspace-launcher '{"profile":"Work"}'
omarchy-shell ltm.workspace-launcher settings
omarchy-shell ltm.workspace-launcher toggle
```

It edits profiles, apps (`--update-app`/`--remove-app`, reorder, 3-second focused-window capture, `matchTitle`), root settings (`--update-config`), snapshots the current windows into a profile (`--snapshot-profile`), merges templates, imports/exports portable profiles, reloads config, opens the popup wizard via the service, silences today's reminder, and shows each `--doctor --json` check with **Fix now** (`--doctor --fix`). `Esc` cancels edits or closes; all controls are keyboard reachable.

The apps section starts with a **workspace preview** (`WorkspacePreview.qml`, adapted from MIT-licensed `yesheytenzin/auto-workspace`): pick workspace chips 1–10 on the right and the preview draws its real Hyprland tiling geometry (dwindle binary splits, master `mfact`, scrolling columns centered on the newest column at `scrolling:column_width`, floating cascades), using the focused monitor's logical area minus reserved bar edges plus real gaps, border size and rounding. Tiles show configured apps for that workspace, or live windows from `hyprctl clients -j` when the workspace has open windows (matched icons, live window chips and floating markers). The layout buttons set `dwindle`, `floating` or `scrolling` for the selected workspace through the same persisted mechanism as `Super + L` (`~/.local/state/omarchy/workspace-layouts/<id>.lua`, removed when set back to the default; applied with `hyprctl eval` before saving, then refreshes the Omarchy workspaces/dock views best-effort). The preview only polls while the settings panel is open (2 s interval, immediate refresh on open and after a layout change) and never reloads/restarts Hyprland.

The underlying CLI helpers are read-only `"$LAUNCH" --workspace-facts` (JSON: monitor, options, workspace modes and sanitized clients) and `"$LAUNCH" --set-workspace-layout WORKSPACE MODE` (validates workspace `1–9999`, mode `dwindle`/`floating`/`scrolling`; no-op when already set; refuses a symlinked state directory; atomically replaces/removes the layout file; JSON result; exit `2` for invalid arguments and `1` when `hyprctl eval` or the state write fails).

### Daily setup reminders

`reminder` (`Off`/`Once`/`Repeat`) runs from the service's one-minute timer after `reminderAfterHour`; it calls `"$LAUNCH" --reminder-check` and notifies via `notify-send` only when today's setup has not been launched and no configured app is open. State lives in `$XDG_STATE_HOME/omarchy-workspace-launcher/reminder.json` (or `~/.local/state/...`). Survive the day silently with:

```bash
omarchy-shell ltm.workspace-launcher silence
"$LAUNCH" --reminder-silence
```

Manual checks: `"$LAUNCH" --reminder-check --reminder-mode once|repeat --reminder-after-hour H --reminder-repeat-minutes N`.

### Accessibility

Every popup and settings-panel control is keyboard reachable (`Tab`/`Shift+Tab`, `Enter`/`Space`), shows an accent focus border, has localized tooltips and accessibility metadata (`Accessible.role`, `Accessible.name`, `Accessible.description`). The popup filter is focused on open; `↑`/`↓` move selection, `Enter` launches, `1`–`9` quick-launch filtered apps, `/` focuses the filter and `Esc` closes/cancels. All QML text uses `Text.PlainText`.

### Bar gestures and interactions

- **Left-click** launches missing apps; **right-click** opens the popup; **middle-click/scroll** cycles profiles.
- **Shift+scroll** on the icon switches workspaces relative to the monitor (`hl.dsp.focus` `m+1`/`m-1`, same direction as `SUPER + TAB`).
- **Drag an app row** in the popup onto the workspace strip (1–10) to move it via `--update-app`; releasing without dragging launches, `Esc` cancels.
- **Edge gesture:** `edgeGesture` enables `Edge.qml` (1 px right-edge `PanelWindow`, top layer, no keyboard focus); holding the pointer there for one second opens the popup, leaving closes it after 350 ms.

### Diagnostics (`--doctor` / `--validate`)

```bash
"$GEN" --doctor
"$GEN" --doctor --json
"$GEN" --doctor --fix
```

Read-only checks: config existence/JSON/schema (`notify`, `icon`, `launchGraceSeconds`, `keybind`, `menuKeybind`, `requireAC`, `defaultProfile`, `apps`, `profiles`, `scenes`, `configVersion`), duplicate/invalid workspaces and selectors, app executables, `bin/*` permissions, tools (`hyprctl`, `uwsm-app`, `notify-send`, `luac`) and rules integration (`workspace-launcher.lua` exists; `hyprland.lua` contains `require("hypr.workspace-launcher")`). Exits `0` with no errors and `1` otherwise; warnings do not fail. `--fix` repairs stale rules and the require line atomically (never reloads Hyprland).

### Support report (`--support-report`)

```bash
"$GEN" --support-report ~/workspace-launcher-support.json
"$GEN" --support-report --format json
```

Bundles plugin id/version, uname/Python environment (no hostname/user), tools, rules/`hyprland.lua` state, full `--doctor --json`, sanitized config and `hyprctl clients -j`/`version`/`configerrors` into a shareable `.txt` or `.json` file (`.json` path infers JSON, or use `--format`/`--json`). Sanitization replaces home with `~`, masks URL credentials, redacts Bearer/Basic tokens, sensitive assignments (`password=`, `token=`, `secret=`, `api_key=`, ...) and sensitive flags with their values. Read-only except for the output path.

### Listing and restoring backups safely

Every config write creates `<name>.bak.<timestamp_ns>`. `"$GEN" --list-backups [--json]` lists backups newest-first with validity/size; `"$GEN" --restore-backup latest` (or a specific path) validates the chosen backup, backs up the current config and writes atomically. Invalid backups are reported and never applied.

### Configuration schema versioning and migration

The config has an optional `configVersion` integer (current `1`; absent = legacy `1`), independent from manifest `schemaVersion: 1`. `"$GEN" --migrate` stamps/upgrades the config in place with validation, timestamped backup and atomic write; it is a no-op when already current. A newer `configVersion` than the plugin supports is rejected by `--migrate`, `--doctor`, `--import`, `--update-app`, `--remove-app`, `--preview`/`--write` and `launch-setup`. `--doctor` warns when the field is missing.

## Validation & Tests

```bash
omarchy plugin validate .
qmllint -I "${OMARCHY_PATH:-/usr/share/omarchy}/shell" BarWidget.qml
qmllint -I "${OMARCHY_PATH:-/usr/share/omarchy}/shell" Service.qml
qmllint -I "${OMARCHY_PATH:-/usr/share/omarchy}/shell" Settings.qml
qmllint -I "${OMARCHY_PATH:-/usr/share/omarchy}/shell" WorkspacePreview.qml
qmllint -I "${OMARCHY_PATH:-/usr/share/omarchy}/shell" Edge.qml
./tests/test-scripts.sh
python3 tests/test_ui.py
python3 tests/test_ui_capture.py
# Optional isolated popup render check in an active Omarchy session (needs quickshell + Pillow;
# temporarily switches ~/.config/omarchy/language and restores it on exit).
# Default: renders only inside an isolated Quickshell fixture (never captures the
# desktop) and writes popup PNGs + summary.json to a new random 0700 directory
# under $XDG_RUNTIME_DIR (or the system temporary directory).
python3 tests/ui-capture.py
# Or pass a new path / an existing directory owned by you with mode 0700:
python3 tests/ui-capture.py --out /path/to/private-dir
```

`tests/test_ui.py` runs inside `tests/test-scripts.sh` (block 44) and is also safe to run on its own. It reads the popup layout constants from `BarWidget.qml` and the three locale files, models `Style.space()`/`Style.font` at font sizes 12–14 px and fails when a critical label (keyboard hint, title, status, buttons or common app names) would wrap or elide. `tests/ui-capture.py` renders the popup card inside an isolated Quickshell `FloatingWindow` fixture with a temporary fixture config (never invoking `grim` or capturing the user's desktop) and grabs the `BorderSurface` directly via QML `grabToImage` in `en`, `pt-BR` and `es`, verifying the logical width and identical card height across locales. Output files are written atomically with mode `0600` inside a private `0700` directory (new random directory by default); `--out` rejects symlinks, non-directories, directories owned by another user and group/world-accessible directories. `tests/test_ui_capture.py` (block 45) covers those guards without requiring a display, `quickshell` or Pillow. Block 46 mocks `hyprctl` and `omarchy-shell` on `PATH` (never touching the real session) to cover `--workspace-facts`, workspace-layout apply/save/no-op/apply-failure/invalid-argument/state-directory guards, `WorkspacePreview.qml` static checks, i18n key/placeholder parity and attribution files.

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
  "icon": "󰕰",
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

`WorkspacePreview.qml` is adapted from [yesheytenzin/auto-workspace](https://github.com/yesheytenzin/auto-workspace), MIT License, Copyright (c) 2026 tenzin. The original license text is included in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) and in the file header.
