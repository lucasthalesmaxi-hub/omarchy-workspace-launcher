# Changelog

All notable changes to this project are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/)
and this project uses [semantic versioning](https://semver.org/): MAJOR for
incompatible schema/CLI changes, MINOR for backwards-compatible features and
PATCH for backwards-compatible fixes or documentation. Every release updates
`version` in `manifest.json`, moves the entries below into a dated version
section and is published as a `vX.Y.Z` git tag and GitHub Release.

## [Unreleased]

### Added

### Changed

### Fixed

## [1.7.0] - 2026-12-24

### Added

- **Layout 1:1 and portable profiles:** `--snapshot-profile` and focused-window
  capture now preserve the monitor connector, floating state, size, position,
  and fullscreen/maximize state. Generated `o.window()` rules use Omarchy's
  validated `monitor`, `float`, `size`, `move`, `fullscreen`, and `maximize`
  fields. Added `--export-profile` / `--import-profile` with a versioned JSON
  envelope, portable executable names, `.desktop` resolution, overwrite
  protection, atomic writes, and timestamped backups.
- **Notebook power policy:** root or profile `requireAC` detects Mains supplies;
  blocked launches return status `2`, notify the user, and can be overridden
  with `--force-battery`. The status JSON and popup expose the live AC state.
- **Native keyboard action menu:** added `bin/workspace-launcher-menu` with
  Omarchy's `omarchy-menu-select`, `fzf` fallback, JSON `--list`, and direct
  `--action` modes for launch, profile switch, teardown, doctor and export.
  Added optional `menuKeybind` / `--menu-bind` generation through `o.bind()`.
- Added an Arch/AUR `PKGBUILD`, packaging instructions, expanded tests and an
  updated visual preview.

### Changed

- Bumped the plugin to `1.7.0`; existing config fields remain optional and the
  config schema stays at version `1`.
- Updated README coverage for layout snapshots, portable profiles, AC power,
  menu controls, AUR packaging and release usage.

### Fixed

- Settings now captures and edits the window layout fields alongside class,
  title, workspace and icon data.

## [1.6.2] - 2026-12-24

### Added

### Changed

### Fixed

- Use Omarchy's Lua-based Hyprland dispatcher to focus the matching window;
  `hyprctl dispatch focuswindow ...` is not valid on this system.

## [1.6.1] - 2026-12-24

### Added

### Changed

### Fixed

- Popup app clicks now launch the app when needed, move its matched window to
  the configured workspace, and focus that exact window after it appears.

## [1.6.0] - 2026-12-24

### Added

- **Session orchestration and live Hyprland state:** added `--snapshot-profile`,
  `--teardown`, `delaySeconds`, `waitForClass`, argv-only `preCommand` and
  `postCommand` hooks, `autoSwitchOnMonitor`, `--doctor --json` and safe
  `--doctor --fix` repairs with atomic writes and timestamped backups.
- **Hyprland event listener and IPC:** the shared service subscribes to the
  `.socket2.sock` open/close/move/monitor events and refreshes status with a
  short debounce. Added IPC actions for launch, teardown, profile switching,
  status refresh, popup toggle and diagnostics; periodic status polling was
  removed.
- **Popup and bar polish:** added XDG app icons with a Nerd Font fallback,
  live `open + starting` progress, direct workspace focus for already-open
  apps, and a compact teardown action. `Edge.qml` now shows a small status
  count while the pointer is held at the edge.
- **Settings panel tools:** added a 3-second focused-window capture flow,
  current-window profile snapshots, safe template merging, app reordering and
  a live doctor report with a repair action for generated Hyprland rules.
- Added localized labels and status text in English, Spanish and Brazilian
  Portuguese; tightened tests for icon status, text parity and all four QML
  files. Updated the README for session flags, JSON fields, IPC and the new
  Settings tools.

### Changed

- Bumped the plugin version to `1.6.0`; existing config schema version remains
  `1` and new app/profile fields are optional.

### Fixed

- Selecting an open app now focuses its configured workspace instead of
  launching another instance; launching apps contribute to the live bar
  progress until their windows open.

## [1.5.0] - 2026-12-24

### Added

- **Future 9 — Extra bar gestures and interactions**
  - New `WheelHandler` on the bar widget receives wheel modifiers:
    plain scroll keeps cycling profiles, while **Shift+scroll** switches
    Hyprland workspaces relative to the monitor via
    `Hyprland.dispatch("hl.dsp.focus({ workspace = ... })")` with `m+1`/`m-1`.
    A zero-delay fallback preserves profile scrolling if the pointer handler
    does not see a wheel event.
  - Popup app rows are now draggable: starting a drag shows a localized
    "Drag to a workspace" strip with workspace chips 1–10 and a ghost label;
    the targeted chip highlights and dropping calls
    `moveAppToWorkspace(index, ws)` (JSON `{workspace: ws}` through the existing
    `--update-app`, backup/atomic write, config reload and status refresh).
    Releasing without dragging still launches the app; `Esc` cancels the drag;
    dragging is disabled while a JSON `apps` override is active.
  - New manifest widget setting `edgeGesture` (`boolean`, default `false`):
    new `Edge.qml` (`PanelWindow`, 1 px right screen edge, top layer, no
    keyboard focus) emits `reached` after one second of hover and opens the
    popup in peeking mode; `BarWidget.qml` closes it after 350 ms once the
    pointer leaves the edge and popup, and disables the edge when the bar sits
    on the right edge.
  - New localized key `popup.moveToWorkspace` in `en`, `pt-BR` and `es`; CI
    `qmllint` and README validation now lint `Edge.qml`; README documents the
    gestures, drag-and-drop workspace change and edge-gesture setting.
  - Block 29 updated for the 14 manifest settings and new block 38 validates
    the wheel/shift workspace hooks, drag-and-drop hooks, edge detector,
    i18n key, workflow/docs markers and accessibility parity.
  - Final validation (2026-12-24): 38 test blocks in `tests/test-scripts.sh`,
    `omarchy plugin validate .`, `qmllint` on `BarWidget.qml`, `Service.qml`,
    `Settings.qml` and `Edge.qml`, and `omarchy agent look plugin .` passed
    locally.


### Changed

- New features are optional/backwards-compatible: `edgeGesture` is an additive widget setting (default `false`), drag-to-workspace uses the existing `--update-app` path, and `schemaVersion: 1` / `configVersion: 1` are unchanged, so existing 1.4.0 configurations keep working without migration.

### Fixed

## [1.4.0] - 2026-12-24

### Added

- **Future 8 — Daily setup reminders and scheduling**
  - New manifest widget settings `reminder` (`enum`: `Off`, `Once`, `Repeat`;
    default `Off`), `reminderAfterHour` (`integer` 0–23; default `9`) and
    `reminderRepeatMinutes` (`integer` 5–720; default `60`), with
    defaults/schema entries and README documentation.
  - `barWidget` parses the settings and pushes them to `Service.qml` via
    `configureReminder()`; the service runs a one-minute timer while a reminder
    mode is enabled and after `reminderAfterHour`, invoking
    `bin/launch-setup --reminder-check` with the same config/profile/override
    arguments as status refreshes.
  - `bin/launch-setup` gains `--reminder-check` (with `--reminder-mode`,
    `--reminder-after-hour`, `--reminder-repeat-minutes`) and
    `--reminder-silence`. The check uses persisted launch history
    (`launches.json`), currently open windows/processes and
    `$XDG_STATE_HOME/omarchy-workspace-launcher/reminder.json`
    (`lastNotifiedDate`, `lastNotifiedAt`, `silencedDate`) to notify once or
    repeat via `notify-send` only when today's setup was not launched/open and
    notifications are enabled; reminder body localized in `en`, `pt-BR`, `es`.
  - Service IPC adds `silence` (calls `--reminder-silence`) and `remind` (runs a
    manual check); the settings panel adds a **Silence reminder today** button
    (`service.silenceReminder()`), with new i18n keys in all three catalogs.
  - Block 36 of `tests/test-scripts.sh` covers manifest/widget/service hooks,
    Once/Repeat behavior, repeat interval expiry, silence state, open app and
    today's launch suppression, `notify: false`, localized body, after-hour
    gating and documentation markers.
- **Future 10 — Accessibility (focus, keyboard navigation, screen reader)**
  - `BarWidget.qml` popup: profile and scene chips, app rows, wizard app rows,
    empty-config buttons, Refresh/Settings/Launch, edit/remove/wizard buttons
    and per-app/wizard action buttons are now in the Tab focus chain
    (`activeFocusOnTab`, `focusable: true`) with visible accent focus borders,
    `Enter`/`Space` activation, localized `Accessible.role: Accessible.Button`,
    `Accessible.name` and `Accessible.description`; text fields have localized
    `Accessible.name`; chips and action buttons expose localized
    `PanelToolTip`/`tooltipText` tooltips.
  - Popup's global key handler only intercepts arrows/Enter/1–9/`/` while the
    search field or popup key catcher has focus, so `Enter`/`Space` on a
    tab-focused button activates that button; Tab/Shift+Tab traverse the
    popup controls, while `Esc` remains global.
  - `Settings.qml`: all buttons expose `Accessible.role: Accessible.Button`,
    `Accessible.name` and `tooltipText`; text fields have localized
    `Accessible.name`; profile chips are focusable/activatable with tooltips
    and accessible names; app row edit/remove `PanelActionButton`s are
    focusable with accessible names/descriptions.
  - Bar icon and count badge expose accessible names/descriptions matching
    their live tooltips; wizard reorder/workspace buttons have localized
    tooltips and accessible names (`wizard.moveUp`, `wizard.moveDown`,
    `wizard.workspaceDecrease`, `wizard.workspaceIncrease`,
    `popup.profileTooltip`, `popup.sceneTooltip`, `settings.selectProfile`).
  - README documents keyboard/focus/tooltip/accessibility behavior and block
    37 of `tests/test-scripts.sh` verifies hooks, i18n keys, PlainText parity
    and documentation markers.


### Changed

- New features are optional/backwards-compatible: reminder settings are additive widget settings (default `Off`), `launch-setup` reminder flags are additive, and `schemaVersion: 1` / `configVersion: 1` are unchanged, so existing 1.3.0 configurations keep working without migration.

### Fixed

## [1.3.0] - 2026-12-24

### Added

- **Future 6 — One-command sanitized support report (`--support-report`)**
  - New `bin/generate-hypr-rules --support-report [PATH]` flag (and
    `--format txt|json`, `--json` alias) that writes one shareable sanitized
    report atomically to PATH or prints it to stdout when PATH is omitted.
    `.json` paths infer JSON; text is the default.
  - Report contents: plugin id/version from `manifest.json`, generation
    timestamp, uname/Python environment (no hostname/user), tools found
    (`hyprctl`, `uwsm-app`, `notify-send`, `luac`), rules and `hyprland.lua`
    state (exists/bytes/non-empty/requiresWorkspaceLauncher), full
    `--doctor --json` report, sanitized config data/validation, sanitized
    `hyprctl clients -j`, `hyprctl version` and `hyprctl configerrors`.
  - Sanitization replaces the home directory with `~`, masks URL credentials
    and Bearer/Basic tokens, redacts sensitive assignment values
    (`password=`, `token=`, `secret=`, `api_key=`, ...) and sensitive command
    flags including separate following values (`--password <value>`).
  - Read-only for config/rules/backups; rejects combinations with other action
    flags and rejects `--format` without `--support-report`.
  - Block 34 of `tests/test-scripts.sh` covers JSON/text output, inference,
    sanitization (config commands and window titles), broken config reports,
    no side effects and flag conflicts.
- **Future 7 — Named scenes (`scenes`) and safe backup restore**
  - New optional top-level `scenes` list (max 16) of named independent app
    groups `{name, icon?, apps}` validated with the same app rules and
    per-scene workspace/class/title duplicate checks; scenes-only configs are
    valid. `--doctor`, `--import`, `--update-*`, `--preview`/`--write` and
    `bin/launch-setup` all understand scenes.
  - `bin/launch-setup --scene NAME` (repeatable or comma-separated) launches or
    inspects (`--dry-run`/`--status`, with `--app`/`--force`) only the selected
    scene groups, deduplicated and without changing the active profile; an
    explicit `--profile Work --scene Dev` composes profile apps plus scenes.
  - `bin/generate-hypr-rules` always includes scene apps in generated Lua rules
    (deduplicated across profiles and scenes, even with `--profile`).
  - `BarWidget.qml` parses `scenes` and shows scene chips in the popup that
    launch the scene directly; new localized key `popup.scenes` in `en`,
    `pt-BR` and `es`.
  - New `--list-backups` (human or `--json`, newest-first, schema-validity per
    entry, read-only) and `--restore-backup PATH|latest` (`latest` picks the
    newest valid backup; validates full schema, backs up current config with
    timestamp and writes atomically; refuses missing/malformed/invalid
    backups and same source/destination).
  - Block 35 of `tests/test-scripts.sh` covers scene launch combinations,
    deduplication, rules generation, scenes-only configs, doctor/import
    validation, popup hooks, backup listing/restoration, invalid backup
    rejection and flag conflicts.


### Changed

- New features are optional/backwards-compatible: `scenes` is an optional top-level list, `--support-report`, `--format`, `--list-backups` and `--restore-backup` are additive CLI flags, and `schemaVersion: 1` plus `configVersion: 1` are unchanged, so existing 1.2.0 configs keep working without migration.

### Fixed

## [1.2.0] - 2026-12-24

### Added

- **Improvement 7 — More languages**
  - New Spanish catalog `i18n/es.json` covering every popup, tooltip, status
    and setup-wizard string, alongside English (`en.json`) and Brazilian
    Portuguese (`pt-BR.json`). Omarchy's `Translations` component follows the
    selected language live, uses base-language catalogs for regional codes
    such as `es-MX` and falls back to English for missing keys.
  - `bin/launch-setup` now localizes notifications in Spanish (`--lang es`
    and automatic detection from `~/.config/omarchy/language`,
    `$XDG_CONFIG_HOME/omarchy/language`, `LC_ALL`/`LANG`) via new
    `MESSAGES["es"]` entries and a shared `lang_code()` normalizer.
  - Block 13 of `tests/test-scripts.sh` validates JSON shape, non-empty string
    values, key parity and `%1`/`%2` placeholder parity against `en.json` for
    every catalog present in `i18n/`, and checks every QML-used key in all
    catalogs. New block 25 tests `--lang es`, language-file detection,
    `LC_ALL`/`LANG` fallback, Spanish error notifications and rejection of
    unsupported `--lang` values.
  - `README.md` documents the bundled languages, language resolution order and
    how to add another catalog.
  - Final validation (2026-12-23): 25 test blocks in `tests/test-scripts.sh`,
    `omarchy plugin validate .`, `qmllint` and `--doctor` passed locally.
- **Improvement 8 — More actions in the popup**
  - Per-app inline actions in the popup: edit an app's `name`, `workspace` and
    window `class`, remove an app with a confirmation step, and force-relaunch
    an app that is already open (bypassing open-window detection and the launch
    grace period). All popup text stays on `Text.PlainText`.
  - New **Refresh status** button re-queries `--status` on demand, and rows
    show a warning when an app's executable is missing or its window class is
    not configured.
  - `bin/launch-setup` gains `--force` (launch the selected app(s) even when
    open or within the grace period) and reports `executableMissing`,
    `classKnown` and a `warnings` list (`missing_executable`, `unknown_class`)
    in `--status` output.
  - `bin/generate-hypr-rules` gains `--update-app INDEX` (read a JSON object
    from stdin with any of `name`, `workspace`, `class`, `classAliases`,
    `initialClass`, `process`, `matchTitle`, `titleAliases`, `enforceWorkspace`
    and `enforceTimeoutSeconds`) and `--remove-app INDEX`, both resolving the
    active/`--profile` app list, validating the full resulting config, creating
    a timestamped backup and writing atomically.
  - New i18n keys for actions, the inline editor, removal confirmation,
    refresh and warnings across `en.json`, `pt-BR.json` and `es.json`.
  - Block 26 of `tests/test-scripts.sh` covers `--force` (open and grace
    bypass), status warnings, `--update-app`/`--remove-app` (success, backup,
    preservation of unrelated fields, invalid patch/malformed JSON/out-of-range
    rejection, profile targeting, removing the last app and action-flag
    conflicts) and the new QML hooks. `README.md` documents the popup actions
    and the new CLI flags.
  - Final validation (2026-12-24): 26 test blocks in `tests/test-scripts.sh`,
    `omarchy plugin validate .`, `qmllint` and `--doctor` passed locally.
- **Improvement 9 — Config schema versioning and migration**
  - New optional `configVersion` integer in the configuration JSON, kept
    separate from `schemaVersion` in `manifest.json`. The current config version
    is `1`; a config without `configVersion` is treated as legacy version `1`,
    so existing configurations keep working unchanged.
  - `bin/generate-hypr-rules` gains `--migrate`, which upgrades a config in
    place: stamps `configVersion`, runs any pending migration steps, validates
    the result, creates a timestamped backup and writes atomically. It is a
    no-op (no write, no backup) when the config is already current.
  - A `configVersion` newer than the plugin supports is rejected by `--migrate`,
    `--doctor`, `--import`, `--update-app`, `--remove-app`, `--preview`/`--write`
    and `bin/launch-setup`, so a downgraded plugin never misreads a newer config.
  - `--doctor` now reports a missing `configVersion` as a warning (suggesting
    `--migrate`) and an unsupported value as an error.
  - Block 27 of `tests/test-scripts.sh` covers legacy stamping and backup,
    no-op re-migration, rejection of newer/invalid `configVersion` values
    (`--migrate`, `--doctor`, `--import`, `launch-setup`) and `--migrate`
    action-flag conflicts; block 21 updated for the new `configVersion`
    doctor check. `README.md` documents the schema versioning and `--migrate`.
  - Final validation (2026-12-24): 27 test blocks in `tests/test-scripts.sh`,
    `omarchy plugin validate .`, `qmllint` and `--doctor` passed locally.
- **Improvement 10 — Troubleshooting documentation**
  - New `## Troubleshooting` section in `README.md` covering silent-workspace
    rules and `hyprctl configerrors`, Flatpak/Snap and `StartupWMClass`
    differences, Electron apps that change class/title after mapping, finding
    the real class/title with `hyprctl clients -j` and
    `--discover --running`, a step-by-step `--doctor`/`--discover`/`--init`
    walkthrough and a full reference config exercising `keybind`, multiple
    `profiles` with `defaultProfile`, and the flexible
    `classAliases`/`initialClass`/`matchTitle`/`enforceWorkspace` selectors.
  - Block 28 of `tests/test-scripts.sh` verifies the troubleshooting anchors
    are present in `README.md`.
  - Final validation (2026-12-24): 28 test blocks in `tests/test-scripts.sh`,
    `omarchy plugin validate .` and `qmllint` passed locally.
- **Future 1 — Declarative widget settings in the manifest**
  - `manifest.json` now exposes `barWidget.defaults` and `barWidget.schema` for
    `configPath`, `icon`, `tooltip`, `notify`, `launchGraceSeconds`,
    `keybind`, `defaultProfile` and the advanced JSON-string `apps` field,
    following the same defaults/schema contract used by other Omarchy plugins
    and usable with `omarchy bar set ltm.workspace-launcher <key> <value>
    [--json]` and Omarchy's settings UI.
  - `BarWidget.qml` reads every setting through `root.setting(...)`, uses
    `defaultProfile` when choosing the active profile, hides inline edit/remove
    actions while a valid `apps` JSON override is active, and forwards
    explicitly set overrides to `bin/launch-setup` via new flags
    `--notify`/`--no-notify`, `--launch-grace SECONDS`, `--bind KEYBIND` and
    `--apps-json JSON`. Unset fields keep falling back to
    `workspace-launcher.json`, preserving full compatibility; invalid values
    are ignored by the bar and rejected by the CLI.
  - `bin/launch-setup` accepts the new override flags: notify toggle, launch
    grace period (`0`–`300` seconds), rule-sync keybind override (empty string
    disables the bind; no rewrite/backup when the generated Lua is unchanged)
    and a validated JSON array of app entries overriding the root apps list.
  - `README.md` documents every widget setting, precedence rules, `--json` usage
    for non-string values and CLI examples.
  - Block 29 of `tests/test-scripts.sh` validates the manifest
    defaults/schema contract, static QML hooks and the override flags (notify,
    launch grace, apps JSON, keybind rule sync/disable and invalid value
    rejection).
  - Final validation (2026-12-24): 29 test blocks in `tests/test-scripts.sh`,
    `omarchy plugin validate .` and `qmllint` passed locally.
- **Future 2 — Background status service (`kind: service` + `keepLoaded`)**
  - New `Service.qml` registered as the `service` entry point in
    `manifest.json` alongside `bar-widget`, with `keepLoaded: true` so one
    service instance survives plugin hot reloads and is shared by every
    monitor/bar widget.
  - The service polls `bin/launch-setup --status` every 10 seconds
    (`refreshIntervalMs`), runs at most one status process at a time, validates
    and bounds the JSON output (size, entry count, allowed statuses and warning
    codes) and keeps live state in memory: `statuses`, `warnings`, `items`,
    `lastError`, `hasLoaded`, `lastUpdatedAt`, `refreshing` plus counters
    (`totalCount`, `openCount`, `launchingCount`, `missingCount`,
    `warningItemCount`, `hasProblems`) intended for the live bar badge.
  - New `ServiceLink.js` (`.pragma library`) lets widgets find the service
    through `bar.shell.serviceFor(moduleName)` or the shared link used by
    replacement bars, and reacts when the service loads, reloads or goes away.
    Widgets push their resolved arguments (`configPath`, active profile and
    manifest setting overrides) through `configure(args)`; changed arguments
    reset the state and refresh.
  - `BarWidget.qml` reads statuses/warnings from the shared service when
    available, requests immediate refresh after launches/relaunches, inline
    edits/removals and wizard saves, refreshes on popup open only when the
    snapshot is older than 2 seconds (`refreshStatusIfStale(2000)`), uses the
    shared refreshing state on the refresh button, and keeps the previous
    on-demand `statusProcess` as fallback for minimal shells without service
    support.
  - CI `qmllint` validation and the README validation commands now lint both
    `BarWidget.qml` and `Service.qml`; README documents the service lifecycle,
    polling, sanitized state counters and fallback behavior.
  - Block 30 of `tests/test-scripts.sh` validates the manifest service /
    `keepLoaded` contract, `Service.qml` / `ServiceLink.js` / `BarWidget.qml`
    hooks, the status JSON shape consumed by the service and the fallback
    markers.
  - Final validation (2026-12-24): 30 test blocks in `tests/test-scripts.sh`,
    `omarchy plugin validate .`, `qmllint` on both QML files, `omarchy agent
    look plugin .`, and an offscreen Quickshell harness loading `Service.qml`
    and exercising `configure()` / live status / error states passed locally.
- **Future 3 — Live badge and alert indicator on the bar icon**
  - New manifest widget settings `badge` (`enum`: `Count`, `Dot`,
    `Highlight`, `None`; default `Count`) and `alertHighlight` (`boolean`;
    default `true`) with defaults/schema entries and README documentation.
  - `BarWidget.qml` now renders live state on the bar icon: `Count` shows a
    localized `open/total` text next to the icon (using
    `Commons.I18n.formatNumber`, hidden on vertical bars), `Dot` overlays an
    accent dot while apps are not all open, and `Highlight` colors the icon in
    the accent color. The icon turns the theme's urgent color when an alert is
    active and `alertHighlight` is enabled.
  - Alert conditions reuse the shared service counters and `--status`
    warnings: broken config/status (`invalid_config`, `profile_not_found`,
    `status_failed`, `invalid_status`; unconfigured `no_config`/`empty_config`
    is not treated as an error), missing executable
    (`missingExecutableCount`), and missing generated rules file
    `~/.config/hypr/workspace-launcher.lua` while apps are configured.
  - `Service.qml` now watches the generated rules file via `FileView`
    (`rulesPath`, `rulesPresent`, `rulesAlert`, re-checked after every status
    refresh) and exposes `missingExecutableCount` / `unknownClassCount`
    helpers. The widget's local fallback status path computes the same counts
    and alerts from its own `applyStatus()` state and local rules `FileView`.
  - Tooltip appends the live `open/total` summary and alert reason; new
    localized keys `tooltip.liveCount`, `tooltip.alertConfig`,
    `tooltip.alertMissing` and `tooltip.alertRules` in `en`, `pt-BR` and `es`.
  - Block 29 updated for the 10 manifest settings and new block 31 validates
    the badge schema/options, QML/Service hooks, i18n keys and README/CHANGELOG
    markers.
  - Final validation (2026-12-24): 31 test blocks in `tests/test-scripts.sh`,
    `omarchy plugin validate .`, `qmllint` on `BarWidget.qml` and
    `Service.qml`, `omarchy agent look plugin .`, and a Quickshell offscreen
    harness exercising live badge/alert states passed locally.
- **Future 4 — Searchable, keyboard-driven popup**
  - The bar popup is now a `KeyboardPanel` with a filter field focused
    automatically on open. Typing filters the app list by name, workspace and
    window class; `↑`/`↓` move the highlighted selection, `Enter` launches the
    selected app, `1`–`9` quick-launch the first nine filtered apps, `/` focuses
    the filter and `Esc` closes the popup (or cancels an open edit/removal or
    closes the wizard).
  - Selected row highlighting follows the keyboard or filtered results; mouse
    clicks select the clicked row before launching. The wizard search field
    receives focus after discovery and `Esc` closes the wizard.
  - New localized keys `popup.searchPlaceholder`, `popup.noMatches`,
    `popup.keyboardHint` and `popup.settings` in `en`, `pt-BR` and `es`; the
    popup now also has a **Settings** button next to refresh/launch.
  - Block 32 of `tests/test-scripts.sh` validates the search/keyboard hooks,
    i18n keys and popup markup.
- **Future 5 — Shell/menu integration and full settings panel**
  - `manifest.json` now declares `panel` in `kinds` with
    `entryPoints.panel: "Settings.qml"` (alongside `bar-widget` and `service`,
    with `keepLoaded: true`). `omarchy-shell shell summon ltm.workspace-launcher`
    opens the dedicated settings overlay.
  - New `Settings.qml` panel: responsive centered `OverlayWindow` card that
    lists apps for the selected profile (chips when multiple profiles exist),
    edits an app's `name`, `workspace`, `class` and `matchTitle` via
    `--update-app`, removes apps with confirmation via `--remove-app`, edits
    root settings (icon, notifications, launch grace, keybind, default profile)
    via the new validated `--update-config` CLI flag, reloads the config, and
    opens the existing guided setup wizard through the shared service.
  - `Service.qml` registers an `IpcHandler` for target
    `ltm.workspace-launcher` with `show`, `open`, `settings`, `wizard`, `hide`,
    `close`, `toggle` and `refresh`, plus `wizardRequestSerial`/`requestWizard()`
    so the panel can ask the focused bar widget to open its existing wizard.
    `BarWidget.qml` handles the request and opens the settings panel from the
    popup's new **Settings** button (with an `omarchy-shell` fallback for
    replacement bars).
  - `bin/generate-hypr-rules` gains `--update-config`, reading a JSON root patch
    (`icon`, `notify`, `launchGraceSeconds`, `keybind`, `defaultProfile`) from
    stdin, validating the whole config, backing up with a timestamp and writing
    atomically; empty `keybind`/`defaultProfile` remove those fields. Conflicts
    with other action flags and `--profile` are rejected.
  - CI `qmllint` validation and README validation commands now lint
    `Settings.qml` too; README documents popup keyboard shortcuts, the settings
    panel, shell/IPC summon commands, `--update-config` and Hyprland keybind
    examples.
  - Blocks 32 and 33 of `tests/test-scripts.sh` validate popup keyboard/search
    hooks, panel/manifest/IPC/wizard hooks, all i18n keys used in `Settings.qml`
    and `--update-config` success, backup, field removal, validation errors and
    flag conflicts.
  - Final validation (2026-12-24): 33 test blocks in `tests/test-scripts.sh`,
    `omarchy plugin validate .`, `qmllint` on `BarWidget.qml`, `Service.qml` and
    `Settings.qml`, `omarchy agent look plugin .`, and offscreen Quickshell
    harnesses exercising the service IPC/wizard request and the settings panel
    (load, profile switch, app edit/remove, root update) passed locally.


### Changed

- Configuration and manifest schemas remain backwards compatible (`schemaVersion: 1`, `configVersion: 1`): every feature added since 1.1.0 is optional or additive, so existing configurations keep working without migration.

### Fixed

## [1.1.0] - 2026-12-23

### Added

- **Improvement 1 — Visual setup wizard in the popup**
  - New **Setup wizard** button in the popup when no apps are configured,
    keeping the existing buttons to create a default configuration and detect
    installed apps (`--init`).
  - Two-step flow: choose installed apps with search by name, `desktopId` and
    class; then reorder the selection and adjust each app's workspace.
  - Discovery via `bin/generate-hypr-rules --discover` using `Process` +
    `StdioCollector`, with error handling and a retry option.
  - Saves the configuration assembled in QML through the new
    `bin/generate-hypr-rules --init PATH --from-json --force` flag, preserving
    automatic backups, atomic writes and schema validation.
  - Visual feedback for success (temporary notice in the popup and immediate
    configuration reload) and errors (details inside the wizard).
  - New i18n keys in `en.json` and `pt-BR.json`.
  - Automated tests for `--from-json` (success, backup, refusing overwrite,
    invalid JSON, invalid workspace and invalid flag combinations) and static
    checks for the wizard hooks in QML.
- **Improvement 2 — Diagnostics command `--doctor` / `--validate`**
  - New `--doctor` and `--validate` alias flags in
    `bin/generate-hypr-rules`, with human-readable output and `--json` for
    automation.
  - Read-only config validation: existence/readability, JSON, schema
    (`notify`, `icon`, `launchGraceSeconds`, `keybind`, `defaultProfile`,
    `apps` and `profiles`), invalid/duplicate workspaces and duplicate classes
    or titles in each app list.
  - Verifies each app executable, `bin/*` execute permissions, external tools
    (`hyprctl`, `uwsm-app`, `notify-send`, `luac`) and generated rules
    integration (`workspace-launcher.lua` exists and
    `require("hypr.workspace-launcher")` is present in `hyprland.lua`).
  - Exit code `0` when there are no errors and `1` when problems are found;
    warnings (rules not generated, missing require, optional tools missing) do
    not interrupt the command. `--doctor` never writes files, creates backups
    or reloads Hyprland.
  - Automated tests covering valid config, `--json` mode, aliases, absence of
    writes/reload, warnings, broken JSON, invalid schema, missing executable,
    duplicate workspaces/classes and flag conflicts.
  - Final validation (2026-12-23): 21 test blocks in `tests/test-scripts.sh`,
    `omarchy plugin validate .`, `qmllint` and `--doctor` on the real installed
    plugin config passed without errors (11 OK, 0 warnings, 0 errors).
- Documentation of the visual wizard, the `--from-json` flag and the
  `--doctor`/`--validate` diagnostics in `README.md`.
- **Improvement 3 — Flexible window matching per application**
  - New optional fields in the app schema (root and profiles):
    `classAliases` (up to 32 alternative classes), `initialClass` and
    `titleAliases` (up to 32 alternative titles), preserving compatibility
    with existing configurations.
  - `bin/launch-setup`: open-window detection accepts any class from
    `class`/`classAliases`/`initialClass` against the Hyprland client's `class`
    and `initialClass`, plus `matchTitle`/`titleAliases` against the window
    title; apps with only an alias or `initialClass` also work as selectors
    (including `--status`, `--dry-run`, `--app` and the `enforceWorkspace`
    worker, which now receives the aliases).
  - `bin/generate-hypr-rules`: combines multiple classes/titles into a safe
    anchored regex (e.g. `"^(foo|bar)$"`) in a single `o.window(...)`, keeping
    the previous format when there are no aliases and preserving
    deduplication across profiles; `--init --from-json` preserves the new
    fields.
  - `--doctor` / `--validate`: validates types, limits and contents of
    `classAliases`, `initialClass` and `titleAliases`, detects duplicate
    classes/titles across all selectors (including aliases) and accepts the
    new fields as valid selectors.
  - New `--discover --running`: cross-references the `.desktop` scan with
    `hyprctl clients -j` and adds `running`, `observedClasses`,
    `observedTitles` and `windows` to each discovered app to suggest the real
    class/title values; requires `--discover` and fails clearly when `hyprctl`
    is unavailable.
  - Automated tests covering detection by any alias, `initialClass` when the
    class changes after mapping, `titleAliases`, valid Lua rules with
    `luac -p`, deduplication across profiles, preservation via `--from-json`,
    validation/duplicates in `--doctor`, `--discover --running`,
    `enforceWorkspace` worker with alias/`initialClass` and `--running` usage
    errors.
  - Documentation of the new fields, flexible selector example and
    `--discover --running` in `README.md`.
  - Final validation (2026-12-23): 22 test blocks in `tests/test-scripts.sh`,
    `omarchy plugin validate .`, `qmllint` and `--doctor` on the real installed
    plugin config passed without errors.
- **Improvement 4 — Templates, presets and preview**
  - New bundled templates in `examples/templates/work.json`,
    `gaming.json` and `minimal.json` with sequential workspaces, available via
    `bin/generate-hypr-rules --init [PATH] --template work|gaming|minimal`.
  - Template files are validated with the full config schema before writing,
    refuse to overwrite without `--force`, create the usual timestamped backup
    when overwriting and share the atomic write path used by `--init`.
  - New `--preview` / `--dry-run` flags print generated Lua rules to stdout
    without creating or modifying files or backups, even when combined with
    `--write`.
  - New `--export [PROFILE]` prints the validated config JSON to stdout; with a
    profile name it exports that profile as a standalone config (profile apps
    and icon plus shared root settings, without `profiles`/`defaultProfile`).
  - New `--import PATH` (or `-` for stdin) validates JSON and the full config
    schema before writing to `--config`, backs up an existing destination as
    `<PATH>.bak.<timestamp_ns>` and leaves the destination untouched on invalid
    input. Action flag conflicts are rejected for `--template`, `--preview`,
    `--export` and `--import`.
  - Automated tests in block 23 of `tests/test-scripts.sh` covering template
    generation/valid Lua output, template overwrite refusal and backup,
    preview/dry-run leaving existing rules and backups untouched, profile
    export, import with backup, stdin import, default destination, invalid
    JSON/schema/missing source rejection and action flag conflicts.
  - Documentation of templates, preview and export/import in `README.md`.
  - Final validation (2026-12-23): 23 test blocks in `tests/test-scripts.sh`,
    `omarchy plugin validate .`, `qmllint` and `--doctor` on the real installed
    plugin config passed without errors.
- **Improvement 5 — CI with GitHub Actions**
  - New workflow in `.github/workflows/validate.yml`, triggered on pushes to
    `main`, pull requests and manual dispatch (`workflow_dispatch`), with
    read-only permissions and concurrency cancellation.
  - `tests` job on `ubuntu-latest`: installs `jq` and `lua5.4` (creating the
    `luac` alias expected by the suite) and runs `./tests/test-scripts.sh`.
  - `omarchy-validators` job: sparse-clones Omarchy's `bin/` validator and
    `shell/` QML modules, then runs `omarchy plugin validate .` and
    `qmllint -I /omarchy/shell BarWidget.qml` inside an `archlinux:base`
    container with Qt 6 (`qt6-declarative`).
  - Both jobs use `set -euo pipefail` and fail immediately if the test suite,
    manifest validator or `qmllint` exits non-zero.
  - Made the long process-name test in `tests/test-scripts.sh` portable to
    Ubuntu runners using uutils coreutils by setting the process `comm` via
    `/proc/self/comm` instead of symlinking `/bin/sleep`.
  - README updated with the workflow status badge and a CI section describing
    the jobs and how to run them locally.
  - Final validation (2026-12-23): 23 test blocks in `tests/test-scripts.sh`,
    `actionlint`, `omarchy plugin validate .` and `qmllint` passed locally;
    the GitHub Actions **Validate** workflow passed both jobs (`Shell and
    Python tests` and `Omarchy validators`) on push to `main` (run 51482109061).
- **Improvement 6 — Versioning, changelog and releases**
  - Documented the semantic versioning policy in `README.md` and
    `CHANGELOG.md`: MAJOR for incompatible schema/CLI changes, MINOR for
    backwards-compatible features and PATCH for backwards-compatible fixes or
    documentation.
  - Bumped `manifest.json` `version` from `1.0.0` to `1.1.0` for the
    backwards-compatible features delivered in improvements 1–5 (visual setup
    wizard, `--doctor`/`--validate`, flexible window matching, templates,
    preview and export/import, GitHub Actions CI).
  - Restructured `CHANGELOG.md` with a persistent `[Unreleased]` section, a
    dated `[1.1.0] - 2026-12-23` section, schema compatibility notes, release
    progress checkboxes and compare/release links; marked Improvement 6 as
    completed.
  - Added block 24 to `tests/test-scripts.sh` to validate semantic version
    format, manifest/changelog version consistency, dated release headings,
    `[Unreleased]`/`Added`/`Changed`/`Fixed` sections and README versioning
    documentation.
  - Published the `v1.1.0` annotated tag and GitHub Release for this release,
    and a retrospective `v1.0.0` tag and GitHub Release at the base 1.0.0
    commit.
  - Final validation (2026-12-23): 24 test blocks in `tests/test-scripts.sh`,
    `omarchy plugin validate .`, `qmllint` and `--doctor` passed locally, and
    the GitHub Actions **Validate** workflow passed both jobs on push to
    `main`.

### Changed

- Configuration schema remains `schemaVersion: 1`: the fields added in 1.1.0
  (`classAliases`, `initialClass`, `titleAliases`) are optional, so existing
  1.0.0 configurations remain valid without migration.
- Translated `CHANGELOG.md` to English so all user-facing documentation matches
  the English `README.md` and is accessible to an international audience.

### Fixed

- Documentation fixes: remaining Portuguese sections in `README.md` translated
  to English, added a requirements section, linked `LICENSE`, updated the
  flexible selector description and added a `/usr/share/omarchy` fallback to
  the `qmllint` command; small wording fixes in `CHANGELOG.md` and recorded the
  final validation for Improvement 3.

## Improvement progress (`MELHORIAS.txt`)

- [x] 1. Visual setup wizard in the popup
- [x] 2. Diagnostics command `--doctor` / `--validate`
- [x] 3. Flexible window matching per application
- [x] 4. Templates, presets and preview
- [x] 5. CI with GitHub Actions
- [x] 6. Versioning, changelog and releases
- [x] 7. More languages
- [x] 8. More actions in the popup
- [x] 9. Config schema versioning/migration
- [x] 10. Troubleshooting documentation

## Future progress (`Futuro!.txt`)

- [x] 1. Declarative settings in the manifest (defaults + schema)
- [x] 2. Background service (`kind: service` + `keepLoaded`)
- [x] 3. Live badge/indicator on the bar icon
- [x] 4. Searchable popup with keyboard navigation
- [x] 5. Shell/menu integration and full settings window
- [x] 6. One-command support report (`--support-report`)
- [x] 7. Named scenes/presets and safe restore
- [x] 8. Reminders/scheduling
- [x] 9. Extra bar gestures/interactions
- [x] 10. Accessibility (focus, keyboard navigation, screen reader)

## [1.0.0] - 2026-12-23

### Added

- Base version of the `ltm.workspace-launcher` plugin with idempotent app
  launching into silent workspaces from the Omarchy bar.
- Validated JSON configuration, multiple profiles, `matchTitle`,
  `enforceWorkspace`, integrated `keybind` and automatic generation/sync of
  Hyprland Lua rules.
- App autodiscovery via `.desktop` (`--discover`), initial configuration
  creation (`--init`), popup status and `en`/`pt-BR` support.

[Unreleased]: https://github.com/lucasthalesmaxi-hub/omarchy-workspace-launcher/compare/v1.7.0...HEAD
[1.7.0]: https://github.com/lucasthalesmaxi-hub/omarchy-workspace-launcher/compare/v1.6.2...v1.7.0
[1.6.2]: https://github.com/lucasthalesmaxi-hub/omarchy-workspace-launcher/compare/v1.6.1...v1.6.2
[1.6.1]: https://github.com/lucasthalesmaxi-hub/omarchy-workspace-launcher/compare/v1.6.0...v1.6.1
[1.6.0]: https://github.com/lucasthalesmaxi-hub/omarchy-workspace-launcher/compare/v1.5.0...v1.6.0
[1.5.0]: https://github.com/lucasthalesmaxi-hub/omarchy-workspace-launcher/compare/v1.4.0...v1.5.0
[1.4.0]: https://github.com/lucasthalesmaxi-hub/omarchy-workspace-launcher/compare/v1.3.0...v1.4.0
[1.3.0]: https://github.com/lucasthalesmaxi-hub/omarchy-workspace-launcher/compare/v1.2.0...v1.3.0
[1.2.0]: https://github.com/lucasthalesmaxi-hub/omarchy-workspace-launcher/compare/v1.1.0...v1.2.0
[1.1.0]: https://github.com/lucasthalesmaxi-hub/omarchy-workspace-launcher/compare/v1.0.0...v1.1.0
[1.0.0]: https://github.com/lucasthalesmaxi-hub/omarchy-workspace-launcher/releases/tag/v1.0.0
