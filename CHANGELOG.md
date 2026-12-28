# Changelog

All notable changes to this project are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/)
and this project uses [semantic versioning](https://semver.org/): MAJOR for
incompatible schema/CLI changes, MINOR for backwards-compatible features and
PATCH for backwards-compatible fixes or documentation. Every release updates
`version` in `manifest.json`, moves the entries below into a dated version
section and is published as a `vX.Y.Z` git tag and GitHub Release.

## [Unreleased]

## [1.8.0] - 2026-12-28

### Added

- Workspace tiling preview in `Settings.qml` (`WorkspacePreview.qml`) built
  from real Hyprland monitor/gap/border/rounding/layout metrics, configured
  apps and live `hyprctl clients -j` windows, with workspace chips 1–10 and
  live window chips; updated by a 2 s timer only while the panel is open.
- Per-workspace layout buttons (`dwindle`/`floating`/`scrolling`) persisted to
  `~/.local/state/omarchy/workspace-layouts/<id>.lua` like `Super + L`,
  applied with `hyprctl eval` before saving and refreshing the Omarchy
  workspaces/dock views best-effort.
- Read-only `launch-setup --workspace-facts` JSON helper and
  `launch-setup --set-workspace-layout WORKSPACE MODE` CLI helper with
  validation, atomic writes and structured JSON errors.
- `WorkspacePreview.qml` adapted from `yesheytenzin/auto-workspace` (MIT,
  Copyright (c) 2026 tenzin); attribution added to the QML header, README,
  LICENSE note and new `THIRD_PARTY_NOTICES.md` with the full MIT text.
- Test block 46 covering workspace facts, layout persistence/no-op/apply
  failure/argument and symlink-state guards, static QML checks, i18n parity
  and attribution; `validate.yml`, `PKGBUILD` and README now include
  `WorkspacePreview.qml` and the new CLI flags.

### Changed

- Bumped the plugin to `1.8.0`; existing config fields remain optional, the
  config schema stays at version `1` and the new `badge` value `Progress`
  becomes the default (explicit `badge` settings are kept).
- Added the default bar badge mode `Progress`: a thin accent capsule beside
  the icon filled by the proportion of configured apps actually open (animated
  with `Style.duration` as windows map) that disappears together with the icon
  accent once every app is open or starting; on vertical bars only the icon
  accent remains. `Count`, `Dot`, `Highlight` and `None` stay available.
- Bar badge `Count` now shows only how many configured apps are not open yet
  as a single accent number (instead of the always-visible `open/total`
  fraction) and disappears once every app is open or starting, so the resting
  bar stays quiet; `Dot`/`Highlight` still mark apps that are missing, and the
  tooltip keeps the full `%1/%2 open or starting` summary.
- Popup completion row no longer repeats `(x/y)`: it becomes a plain status
  line with a check glyph ("All set" / "Tudo pronto" / "Todo listo") without
  the disabled-button fill, and "End setup" is a ghost button (hover-only
  fill) instead of the loudest filled element in the popup.
- Default bar icon switched from the gamepad glyph (`md-gamepad_variant`) to
  the neutral `md-view_grid` glyph so the launcher reads as "apps in
  workspaces" instead of "games"; the bundled `gaming` template and the
  README work-profile example keep their thematic icons (`md-gamepad_variant`
  and `md-file_document`).

## [1.7.6] - 2026-12-27

### Changed

- Bumped the plugin to `1.7.6`; existing config fields remain optional and the
  config schema stays at version `1`.

### Fixed

- Replaced `grim` desktop screenshot capture in `tests/ui-capture.py` with an
  isolated Quickshell `FloatingWindow` fixture (`frame.grabToImage`) bound
  directly to `BarWidget.qml`'s `workspaceLauncherPopup` /
  `workspaceLauncherPopupContent` items and an isolated temporary fixture
  config, eliminating any possibility of capturing other desktop windows.
- Updated `tests/test_ui_capture.py` and `README.md` to verify and document the
  isolated Quickshell fixture capture and absence of `grim`.

## [1.7.5] - 2026-12-27

### Changed

- Bumped the plugin to `1.7.5`; existing config fields remain optional and the
  config schema stays at version `1`.

### Fixed

- Hardened `tests/ui-capture.py` after the marketplace review finding on
  `1.7.4`: the helper now captures a `before` frame in memory while the popup
  is hidden and verifies `after` against `before` (`verify_popup_candidate` and
  `select_popup_card`), requiring both the card interior and top/bottom accent
  borders to have newly appeared before cropping. Pre-existing windows and
  ambiguous multi-card matches now fail without writing any image.
- Expanded `tests/test_ui_capture.py` to cover pre-existing window rejection,
  no-popup failure without writing and ambiguous multi-card rejection.

## [1.7.4] - 2026-12-27

### Added

- Added `tests/test_ui_capture.py` (test block 45) covering the privacy and
  safety guards of `tests/ui-capture.py` without a display, `grim` or Pillow:
  private 0700 output directories, rejection of symlinks/files/other-owner or
  group/world-accessible `--out` paths, atomic 0600 writes that replace
  symlinks without following them, and popup card detection/cropping.

### Changed

- Bumped the plugin to `1.7.4`; existing config fields remain optional and the
  config schema stays at version `1`.

### Fixed

- Hardened `tests/ui-capture.py` after the marketplace review finding: `grim`
  output is now piped through stdout into memory and cropped to the detected
  popup card, so full-screen screenshots are never written to disk. Output
  defaults to a new random private `0700` directory under `$XDG_RUNTIME_DIR`
  (falling back to the system temporary directory); `--out` accepts only a new
  path or an existing directory owned by the caller with mode `0700` and
  rejects symlinks, non-directories and group/world-accessible modes.
  Screenshots and `summary.json` are written atomically with mode `0600`
  (file symlinks are replaced, never followed). Updated README privacy notes
  and the CI test count to 45.

## [1.7.3] - 2026-12-27

### Added

- Added `tests/test_ui.py` (test block 44) to validate the popup layout and
  i18n text fit for `en`, `pt-BR` and `es` across font sizes 12–14 px, plus
  `tests/ui-capture.py` to capture the live popup in all three locales and
  verify the card width and equal height from pixels. README documents the
  checks and the CI test count is now 44.

### Changed

- Widened the popup from 380 to 440 logical px, increased row spacing, tuned
  the action column and used consistent Nerd Font action icons so app names
  and the keyboard hint stay on one line; the title now uses the heading font
  size.
- Reworked the setup teardown button with hover/selected colors, a consistent
  28 px height and higher contrast; refreshed `preview.png` with the current
  English popup UI.
- Shortened popup keyboard hints and the `pt-BR`/`es` unknown status labels so
  they fit their containers without wrapping or eliding.
- Bumped the plugin to `1.7.3`; existing config fields remain optional and the
  config schema stays at version `1`.

### Fixed

### [1.7.2] - 2026-12-26

### Added

### Changed

### Fixed

- Hook failure notifications now show only the hook name, executable basename
  and exit code; hook arguments are never included. Added English, Portuguese
  and Spanish messages plus regression tests asserting secret arguments and
  executable paths never reach the notification helper.
- Bumped the plugin to `1.7.2`; existing config fields remain optional and the
  config schema stays at version `1`.

## [1.7.1] - 2026-12-26

### Added

### Changed

- Extracted shared configuration limits and window-selector/validation
  helpers used by `bin/generate-hypr-rules` and `bin/launch-setup` into
  `lib/workspace_launcher_common.py`; AUR packaging now installs `lib/*.py`.
- Condensed `README.md` and the historical 1.1.0/1.2.0 `CHANGELOG.md` entries
  while preserving all documented commands, anchors and progress markers.
- Bumped the plugin to `1.7.1`; existing config fields remain optional and the
  config schema stays at version `1`.

### Fixed

- Hook failure notifications no longer include complete `preCommand` or
  `postCommand` arguments, preventing secrets or tokens from appearing in
  desktop notifications or `notify-send` process metadata. Updated the
  English, Portuguese and Spanish messages and added regression tests.
- The AUR `PKGBUILD` now fetches an immutable commit archive and verifies its
  SHA-256 checksum instead of building from a mutable Git tag with `SKIP`.
  Updated `packaging/aur/.SRCINFO` and its validation test.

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

- **Improvement 7 — More languages:** added the Spanish catalog `i18n/es.json`
  with full key/placeholder parity alongside `en` and `pt-BR`; `launch-setup
  --lang es` localizes notifications, following Omarchy's language file and
  `LC_ALL`/`LANG` fallback.
- **Improvement 8 — More actions in the popup:** inline edit, remove
  (confirmation) and force-relaunch actions, a **Refresh status** button and
  warnings (`missing_executable`, `unknown_class`). Added `launch-setup --force`
  and `generate-hypr-rules --update-app INDEX` / `--remove-app INDEX`, all with
  full validation, timestamped backup and atomic writes.
- **Improvement 9 — Config schema versioning and migration:** optional
  `configVersion` (current `1`; absent treated as legacy `1`) and
  `--migrate`; newer versions are rejected and `--doctor` warns when the field
  is missing.
- **Improvement 10 — Troubleshooting documentation:** new `## Troubleshooting`
  section in `README.md` covering rules/`hyprctl configerrors`, Flatpak/Snap and
  `StartupWMClass`, Electron selectors, `hyprctl clients -j`,
  `--discover --running`, step-by-step diagnostics and a full reference config.
- **Future 1 — Declarative widget settings in the manifest:**
  `barWidget.defaults` + `barWidget.schema` for `configPath`, `icon`,
  `tooltip`, `notify`, `launchGraceSeconds`, `keybind`, `defaultProfile` and
  JSON `apps`; the widget forwards overrides via `--notify`/`--no-notify`,
  `--launch-grace`, `--bind` and `--apps-json`.
- **Future 2 — Background status service (`kind: service` + `keepLoaded`):**
  shared `Service.qml` with polling `--status`, sanitized live state/counters,
  `ServiceLink.js` registration and local widget fallback.
- **Future 3 — Live badge and alert indicator on the bar icon:** `badge`
  (`Count`, `Dot`, `Highlight`, `None`), `alertHighlight`, live tooltip summary
  and missing-rules alerts.
- **Future 4 — Searchable, keyboard-driven popup:** `KeyboardPanel` with filter
  focused on open, `↑`/`↓`, `Enter`, `1`–`9` shortcuts, `/`, `Esc` and a
  Settings button.
- **Future 5 — Shell/menu integration and full settings panel:**
  `Settings.qml` (`kind: panel`, `omarchy-shell shell summon
  ltm.workspace-launcher`), service `IpcHandler` (`show`/`settings`/`wizard`/
  `toggle`/`refresh`), validated `--update-config`, and wizard request from the
  panel.

### Changed

- Configuration and manifest schemas remain backwards compatible
  (`schemaVersion: 1`, `configVersion: 1`): every feature added since 1.1.0 is
  optional or additive, so existing configurations keep working without
  migration.

### Fixed

## [1.1.0] - 2026-12-23

### Added

- **Improvement 1 — Visual setup wizard in the popup:** guided flow to discover
  installed apps, search/select/reorder them and set workspaces, saving through
  `generate-hypr-rules --init PATH --from-json --force` with validation,
  timestamped backup and popup feedback.
- **Improvement 2 — Diagnostics command `--doctor` / `--validate`:** read-only
  checks for config/schema/duplicates, app executables, `bin/*` permissions,
  external tools and generated-rules integration, with `--json`; exits `1` on
  errors and never writes or reloads Hyprland.
- **Improvement 3 — Flexible window matching per application:** optional
  `classAliases`, `initialClass` and `titleAliases`, combined into anchored Lua
  regexes, selector validation in `--doctor`, and `--discover --running` to
  report live window classes/titles.
- **Improvement 4 — Templates, presets and preview:** bundled
  `work`/`gaming`/`minimal` templates (`--init --template`), read-only
  `--preview`/`--dry-run`, and validated `--export [PROFILE]` / `--import PATH`
  with backup and atomic writes.
- **Improvement 5 — CI with GitHub Actions:**
  `.github/workflows/validate.yml` runs shell/Python tests on Ubuntu and
  Omarchy validators + `qmllint` in an Arch Linux container.
- **Improvement 6 — Versioning, changelog and releases:** semantic versioning
  policy, persistent `[Unreleased]` section, dated releases, compare links,
  annotated tags and GitHub Releases (`v1.0.0`, `v1.1.0`).

### Changed

- Configuration schema remains `schemaVersion: 1`; the selector fields added in
  1.1.0 are optional, so 1.0.0 configs remain valid without migration.
- Translated `CHANGELOG.md` to English so all user-facing documentation matches
  the English `README.md`.

### Fixed

- Documentation fixes: remaining Portuguese README sections translated,
  requirements section and `LICENSE` link added, flexible selector description
  updated and `/usr/share/omarchy` fallback for `qmllint` documented.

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

[Unreleased]: https://github.com/lucasthalesmaxi-hub/omarchy-workspace-launcher/compare/v1.8.0...HEAD
[1.8.0]: https://github.com/lucasthalesmaxi-hub/omarchy-workspace-launcher/compare/v1.7.6...v1.8.0
[1.7.6]: https://github.com/lucasthalesmaxi-hub/omarchy-workspace-launcher/compare/v1.7.5...v1.7.6
[1.7.5]: https://github.com/lucasthalesmaxi-hub/omarchy-workspace-launcher/compare/v1.7.4...v1.7.5
[1.7.4]: https://github.com/lucasthalesmaxi-hub/omarchy-workspace-launcher/compare/v1.7.3...v1.7.4
[1.7.3]: https://github.com/lucasthalesmaxi-hub/omarchy-workspace-launcher/compare/v1.7.2...v1.7.3
[1.7.2]: https://github.com/lucasthalesmaxi-hub/omarchy-workspace-launcher/compare/v1.7.1...v1.7.2
[1.7.1]: https://github.com/lucasthalesmaxi-hub/omarchy-workspace-launcher/compare/v1.7.0...v1.7.1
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
