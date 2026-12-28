#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

MOCK="$TMP/mockbin"
mkdir -p "$MOCK" "$TMP/state" "$TMP/runtime" "$TMP/xdgconfig/omarchy" "$TMP/xdgconfig/hypr"
chmod 700 "$TMP/runtime"
export XDG_STATE_HOME="$TMP/state"
export XDG_RUNTIME_DIR="$TMP/runtime"
export XDG_CONFIG_HOME="$TMP/xdgconfig"
export MOCK_HYPRCTL_LOG="$TMP/hyprctl.log"
export MOCK_PGREP_LOG="$TMP/pgrep.log"
export MOCK_NOTIFY_LOG="$TMP/notifications.log"
export MOCK_CLIENTS='[]'
: >"$MOCK_HYPRCTL_LOG"
: >"$MOCK_PGREP_LOG"
: >"$MOCK_NOTIFY_LOG"

cat >"$MOCK/hyprctl" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$MOCK_HYPRCTL_LOG"
if [ "${MOCK_HYPRCTL_FAIL:-0}" = "1" ]; then
  exit 1
fi
if [ "$*" = "monitors -j" ]; then
  printf '%s\n' "${MOCK_MONITORS:-[]}"
  exit 0
fi
printf '%s\n' "${MOCK_CLIENTS:-[]}"
EOF
cat >"$MOCK/pgrep" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$@" >> "$MOCK_PGREP_LOG"
last="${!#}"
if [ "$last" = "bash" ] || { [ -n "${MOCK_PGREP_RUNNING:-}" ] && [ "$last" = "$MOCK_PGREP_RUNNING" ]; }; then
  exit 0
fi
exit 1
EOF
cat >"$MOCK/notify-send" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$@" > "$MOCK_NOTIFY_LOG"
exit 0
EOF
cat >"$MOCK/uwsm-app" <<'EOF'
#!/usr/bin/env bash
if [ "${1:-}" = "--" ]; then
  shift
fi
exec "$@"
EOF
chmod +x "$MOCK/hyprctl" "$MOCK/pgrep" "$MOCK/notify-send" "$MOCK/uwsm-app"
export PATH="$MOCK:$PATH"

LAUNCH="$ROOT/bin/launch-setup"
GEN="$ROOT/bin/generate-hypr-rules"

echo "1) Test generate-hypr-rules escaping and silent workspaces"
cat >"$TMP/config.json" <<'EOF'
{
  "icon": "󰊗",
  "notify": false,
  "apps": [
    {
      "name": "Example App",
      "command": ["/bin/true"],
      "class": "org.example.App",
      "workspace": 2
    },
    {
      "name": "Missing Binary",
      "command": ["/nonexistent/binary-for-test"],
      "class": "missing.class.Test",
      "workspace": 3
    },
    {
      "name": "<img src=https://example.invalid/x>Markup",
      "command": ["/bin/true"],
      "class": "markup.Test",
      "workspace": 4
    },
    {
      "name": "Google Chrome",
      "command": ["/bin/true"],
      "class": "google-chrome",
      "workspace": "5 silent"
    },
    {
      "name": "Steam Deck",
      "command": ["/bin/true"],
      "class": "Steam Deck",
      "workspace": 6
    },
    {
      "name": "Evil\n-- injected",
      "command": ["/bin/true"],
      "class": "evil.Test",
      "workspace": 7
    },
    {
      "name": "Dash App",
      "command": ["/bin/true"],
      "class": "foo-bar",
      "workspace": 8
    },
    { "name": "Zero WS", "command": ["/bin/true"], "class": "zero.Class", "workspace": 0 },
    { "name": "Negative WS", "command": ["/bin/true"], "class": "negative.Class", "workspace": -1 },
    { "name": "Bool WS", "command": ["/bin/true"], "class": "bool.Class", "workspace": true },
    { "name": "Object WS", "command": ["/bin/true"], "class": "object.Class", "workspace": {"a": 1} },
    { "name": "Null WS", "command": ["/bin/true"], "class": "null.Class", "workspace": null },
    { "name": "Float WS", "command": ["/bin/true"], "class": "float.Class", "workspace": 2.5 }
  ]
}
EOF

LUA_OUT="$("$GEN" --config "$TMP/config.json")"
grep -Fq 'o.window({ class = "^org\\.example\\.App$" }, { workspace = "2 silent" })' <<<"$LUA_OUT"
grep -Fq 'o.window({ class = "^missing\\.class\\.Test$" }, { workspace = "3 silent" })' <<<"$LUA_OUT"
grep -Fq 'o.window({ class = "^markup\\.Test$" }, { workspace = "4 silent" })' <<<"$LUA_OUT"
grep -Fq 'o.window({ class = "^google-chrome$" }, { workspace = "5 silent" })' <<<"$LUA_OUT"
grep -Fq 'o.window({ class = "^Steam Deck$" }, { workspace = "6 silent" })' <<<"$LUA_OUT"
grep -Fq 'o.window({ class = "^foo-bar$" }, { workspace = "8 silent" })' <<<"$LUA_OUT"
! grep -Fq '5 silent silent' <<<"$LUA_OUT"
! grep -Fq -- '^-- injected' <<<"$LUA_OUT"
for invalid in zero.Class negative.Class bool.Class object.Class null.Class float.Class; do
  if grep -Fq "$invalid" <<<"$LUA_OUT"; then
    echo "invalid workspace class leaked into rules: $invalid" >&2
    exit 1
  fi
done

echo "2) Test launch-setup --dry-run"
DRY_OUT="$("$LAUNCH" --config "$TMP/config.json" --dry-run --lang en)"
jq -e '.plan | length == 13' <<<"$DRY_OUT" >/dev/null
jq -e '.launched | index("Example App") != null' <<<"$DRY_OUT" >/dev/null
jq -e '.missing | index("Missing Binary") != null' <<<"$DRY_OUT" >/dev/null
test ! -e "$XDG_STATE_HOME/omarchy-workspace-launcher/launches.json"
test ! -s "$MOCK_NOTIFY_LOG"

echo "3) Test generate-hypr-rules --write, unique backups and atomic write"
"$GEN" --config "$TMP/config.json" --write "$TMP/rules.lua" >/dev/null
test -f "$TMP/rules.lua"
"$GEN" --config "$TMP/config.json" --write "$TMP/rules.lua" >/dev/null
"$GEN" --config "$TMP/config.json" --write "$TMP/rules.lua" >/dev/null
test "$(find "$TMP" -maxdepth 1 -name 'rules.lua.bak.*' | wc -l)" -eq 2
! find "$TMP" -maxdepth 1 -name '.rules.lua.*.tmp' | grep -q .
luac -p "$TMP/rules.lua"

echo "4) Test tray-aware open detection and process-only fallback"
cat >"$TMP/tray.json" <<'EOF'
{
  "notify": false,
  "apps": [
    { "name": "Tray App", "command": ["/bin/true"], "class": "definitely-no-window-tray-xyz", "process": "bash", "workspace": 7 },
    { "name": "Process Only", "command": ["/bin/true"], "process": "bash", "workspace": 8 },
    { "name": "No Class No Process", "command": ["/bin/true"], "workspace": 9 }
  ]
}
EOF
TRAY_OUT="$("$LAUNCH" --config "$TMP/tray.json" --dry-run --lang en)"
jq -e '.plan[] | select(.name == "Tray App") | .action == "launch"' <<<"$TRAY_OUT" >/dev/null
jq -e '.already | index("Process Only") != null' <<<"$TRAY_OUT" >/dev/null
jq -e '.plan[] | select(.name == "No Class No Process") | .action == "launch"' <<<"$TRAY_OUT" >/dev/null

echo "5) Test launch grace state prevents duplicate clicks"
cat >"$TMP/grace.json" <<'EOF'
{
  "notify": false,
  "launchGraceSeconds": 60,
  "apps": [
    { "name": "Grace App", "command": ["/bin/true"], "class": "definitely-no-window-grace-xyz", "workspace": 10 }
  ]
}
EOF
GRACE_DRY="$("$LAUNCH" --config "$TMP/grace.json" --dry-run --lang en)"
jq -e '.plan[0].action == "launch"' <<<"$GRACE_DRY" >/dev/null
test ! -e "$XDG_STATE_HOME/omarchy-workspace-launcher/launches.json"
"$LAUNCH" --config "$TMP/grace.json" --lang en
test -s "$XDG_STATE_HOME/omarchy-workspace-launcher/launches.json"
test "$(stat -c %a "$XDG_STATE_HOME/omarchy-workspace-launcher/launches.json")" = "600"
GRACE_DRY2="$("$LAUNCH" --config "$TMP/grace.json" --dry-run --lang en)"
jq -e '.plan[0].action == "skip" and .plan[0].reason == "already_launching"' <<<"$GRACE_DRY2" >/dev/null
jq -e '.launched | length == 0' <<<"$GRACE_DRY2" >/dev/null
jq -e '.already | length == 0' <<<"$GRACE_DRY2" >/dev/null
sed 's/"launchGraceSeconds": 60/"launchGraceSeconds": 0/' "$TMP/grace.json" >"$TMP/grace0.json"
GRACE0_DRY="$("$LAUNCH" --config "$TMP/grace0.json" --dry-run --lang en)"
jq -e '.plan[0].action == "launch"' <<<"$GRACE0_DRY" >/dev/null

echo "6) Test invalid/missing config handling and notify: false"
: >"$MOCK_NOTIFY_LOG"
if "$LAUNCH" --config "$TMP/does-not-exist.json" --dry-run --lang en >/dev/null 2>&1; then
  echo "expected non-zero exit for missing config" >&2
  exit 1
fi
if "$LAUNCH" --config "$TMP/does-not-exist.json" --lang en >/dev/null 2>&1; then
  echo "expected non-zero exit for missing config" >&2
  exit 1
fi
test -s "$MOCK_NOTIFY_LOG"

cat >"$TMP/bad-notify.json" <<'EOF'
{ "notify": false, "apps": "not-an-array" }
EOF
: >"$MOCK_NOTIFY_LOG"
if "$LAUNCH" --config "$TMP/bad-notify.json" --lang en >/dev/null 2>&1; then
  echo "expected non-zero exit for invalid apps" >&2
  exit 1
fi
test ! -s "$MOCK_NOTIFY_LOG"

cat >"$TMP/bad-json.json" <<'EOF'
{ "notify": false, "apps": [
EOF
: >"$MOCK_NOTIFY_LOG"
if "$LAUNCH" --config "$TMP/bad-json.json" --lang en >/dev/null 2>&1; then
  echo "expected non-zero exit for malformed JSON" >&2
  exit 1
fi
test ! -s "$MOCK_NOTIFY_LOG"

for root in '[]' '"string"'; do
  printf '%s\n' "$root" >"$TMP/bad-root.json"
  if "$LAUNCH" --config "$TMP/bad-root.json" --dry-run --lang en >/dev/null 2>&1; then
    echo "expected non-zero exit for non-object root in launch-setup" >&2
    exit 1
  fi
  if "$GEN" --config "$TMP/bad-root.json" >/dev/null 2>&1; then
    echo "expected non-zero exit for non-object root in generate-hypr-rules" >&2
    exit 1
  fi
done

echo "7) Test nulls, control chars, command validation and MAX_APPS after filtering"
cat >"$TMP/edge.json" <<'EOF'
{
  "notify": false,
  "apps": [
    {"name": "Null fields", "command": ["/bin/true"], "class": null, "process": null, "workspace": 0},
    {"name": "Zero class", "command": ["/bin/true"], "class": "zero.class", "workspace": 0},
    {"name": "Neg class", "command": ["/bin/true"], "class": "neg.class", "workspace": -1},
    {"name": "String cmd", "command": "true --flag", "class": "string.cmd", "workspace": 1},
    {"name": "No cmd", "class": "no.cmd", "workspace": 1},
    {"name": null, "command": ["/bin/true"], "class": "null.name", "workspace": 1},
    {"name": "ok\r-- injected?", "command": ["/bin/true"], "class": "ok.class", "workspace": "2 silent"}
  ]
}
EOF
EDGE_DRY="$("$LAUNCH" --config "$TMP/edge.json" --dry-run --lang en)"
jq -e '.plan[] | select(.name == "Null fields" and .action == "launch")' <<<"$EDGE_DRY" >/dev/null
jq -e '[.launched[]] | index("String cmd") == null' <<<"$EDGE_DRY" >/dev/null
jq -e '[.launched[]] | index("No cmd") == null' <<<"$EDGE_DRY" >/dev/null
! grep -Fq '"None"' <<<"$EDGE_DRY"

EDGE_LUA="$TMP/edge.lua"
"$GEN" --config "$TMP/edge.json" >"$EDGE_LUA"
[ "$(grep -c 'o\.window' "$EDGE_LUA")" -eq 1 ]
grep -Fq 'o.window({ class = "^ok\\.class$" }, { workspace = "2 silent" })' "$EDGE_LUA"
! grep -Fq 'None' "$EDGE_LUA"
! grep -q $'\r' "$EDGE_LUA"
! grep -Fqx -- '-- injected?' "$EDGE_LUA"

python3 - "$TMP/many.json" <<'PY'
import json, sys
apps = [{"name": f"bad{i}", "command": [], "class": f"bad{i}.class", "workspace": 1} for i in range(40)]
apps += [{"name": "Valid One", "command": ["/bin/true"], "class": "valid.one", "workspace": 2}]
apps += [{"name": "Valid Two", "command": ["/bin/true"], "class": "valid.two", "workspace": 3}]
with open(sys.argv[1], "w", encoding="utf-8") as fh:
    json.dump({"notify": False, "apps": apps}, fh)
PY
MANY_DRY="$("$LAUNCH" --config "$TMP/many.json" --dry-run --lang en)"
jq -e '.launched == ["Valid One", "Valid Two"]' <<<"$MANY_DRY" >/dev/null
MANY_LUA="$("$GEN" --config "$TMP/many.json")"
[ "$(grep -c 'o\.window' <<<"$MANY_LUA")" -eq 2 ]

echo "8) Test hyprctl open-class detection and failure handling"
cat >"$TMP/hypr.json" <<'EOF'
{
  "notify": false,
  "apps": [
    { "name": "Open App", "command": ["/bin/true"], "class": "open.App", "workspace": 1 },
    { "name": "Closed App", "command": ["/bin/true"], "class": "closed.App", "workspace": 2 }
  ]
}
EOF
OPEN_DRY="$(MOCK_CLIENTS='[{"class":"open.App"}]' "$LAUNCH" --config "$TMP/hypr.json" --dry-run --lang en)"
jq -e '.plan[] | select(.name == "Open App") | .reason == "already_open"' <<<"$OPEN_DRY" >/dev/null
FAIL_DRY="$(MOCK_HYPRCTL_FAIL=1 "$LAUNCH" --config "$TMP/hypr.json" --dry-run --lang en)"
jq -e '.launched == []' <<<"$FAIL_DRY" >/dev/null
jq -e '[.plan[] | select(.reason == "open_state_unknown")] | length == 2' <<<"$FAIL_DRY" >/dev/null

echo "9) Test process detection: pgrep args and long process names"
: >"$MOCK_PGREP_LOG"
cat >"$TMP/process-short.json" <<'EOF'
{"notify": false, "apps": [{"name": "Short Proc", "command": ["/bin/true"], "process": "shortproc", "workspace": 1}]}
EOF
SHORT_DRY="$("$LAUNCH" --config "$TMP/process-short.json" --dry-run --lang en)"
jq -e '.launched == ["Short Proc"]' <<<"$SHORT_DRY" >/dev/null
grep -Fqx -- "-x" "$MOCK_PGREP_LOG"
grep -Fqx -- "-u" "$MOCK_PGREP_LOG"
grep -Fqx -- "$(id -u)" "$MOCK_PGREP_LOG"
grep -Fqx -- "--" "$MOCK_PGREP_LOG"
grep -Fqx -- "shortproc" "$MOCK_PGREP_LOG"

python3 -c 'import time; open("/proc/self/comm", "w").write("google-chrome-stable"[:15]); time.sleep(30)' &
LONG_PID=$!
cleanup_long() { kill "$LONG_PID" 2>/dev/null || true; }
trap 'cleanup_long; rm -rf "$TMP"' EXIT
# Wait for the process to rename its kernel comm field (truncated to 15 bytes).
for _ in {1..100}; do
  if [ "$(cat "/proc/$LONG_PID/comm" 2>/dev/null || true)" = "google-chrome-s" ]; then
    break
  fi
  sleep 0.05
done
test "$(cat "/proc/$LONG_PID/comm" 2>/dev/null || true)" = "google-chrome-s"
cat >"$TMP/process-long.json" <<'EOF'
{"notify": false, "apps": [{"name": "Chrome Stable", "command": ["/bin/true"], "process": "google-chrome-stable", "workspace": 1}]}
EOF
LONG_DRY="$("$LAUNCH" --config "$TMP/process-long.json" --dry-run --lang en)"
jq -e '.plan[] | select(.name == "Chrome Stable") | .reason == "already_open"' <<<"$LONG_DRY" >/dev/null
kill "$LONG_PID" 2>/dev/null || true
wait "$LONG_PID" 2>/dev/null || true

echo "10) Test notifications: markup escaping, cooldown, pt-BR and launch failure"
rm -rf "$XDG_STATE_HOME/omarchy-workspace-launcher"
cat >"$TMP/notify.json" <<'EOF'
{"notify": true, "apps": [{"name": "<b>Tom & Jerry</b>", "command": ["/bin/true"], "workspace": 1}]}
EOF
: >"$MOCK_NOTIFY_LOG"
"$LAUNCH" --config "$TMP/notify.json" --lang en >/dev/null
grep -Fq -- "&lt;b&gt;Tom &amp; Jerry&lt;/b&gt;" "$MOCK_NOTIFY_LOG"
! grep -Fq -- "<b>Tom" "$MOCK_NOTIFY_LOG"
grep -Fqx -- "--" "$MOCK_NOTIFY_LOG"
! grep -Fq -- "applications-games" "$MOCK_NOTIFY_LOG"
grep -Fqx -- "dialog-information" "$MOCK_NOTIFY_LOG"
"$LAUNCH" --config "$TMP/notify.json" --lang en >/dev/null
grep -Fq -- "Already launching" "$MOCK_NOTIFY_LOG"
rm -rf "$XDG_STATE_HOME/omarchy-workspace-launcher"
"$LAUNCH" --config "$TMP/notify.json" --lang pt-BR >/dev/null
grep -Fq -- "Iniciando" "$MOCK_NOTIFY_LOG"
rm -rf "$XDG_STATE_HOME/omarchy-workspace-launcher"
cat >"$TMP/fail.json" <<'EOF'
{"notify": true, "apps": [{"name": "Will Fail", "command": ["/bin/false"], "workspace": 1}]}
EOF
"$LAUNCH" --config "$TMP/fail.json" --lang en >/dev/null
grep -Fq -- "Failed to launch" "$MOCK_NOTIFY_LOG"

echo "11) Test XDG_CONFIG_HOME default paths"
cp "$TMP/config.json" "$XDG_CONFIG_HOME/omarchy/workspace-launcher.json"
"$GEN" | grep -Fq 'o.window({ class = "^org\\.example\\.App$" }, { workspace = "2 silent" })'
"$LAUNCH" --dry-run --lang en | jq -e '.launched | index("Example App") != null' >/dev/null

echo "12) Test QML plugin markup, path and icon safety static checks"
grep -Fq 'neutralizeMarkup' "$ROOT/BarWidget.qml"
grep -Fq 'sanitizeIcon' "$ROOT/BarWidget.qml"
grep -Fq 'function expandPath(value)' "$ROOT/BarWidget.qml"
grep -Fq 'root.expandPath(root.setting("configPath"' "$ROOT/BarWidget.qml"
grep -Fq 'XDG_CONFIG_HOME' "$ROOT/BarWidget.qml"
grep -Fq 'function validCommand(cmd)' "$ROOT/BarWidget.qml"
grep -Fq 'function workspaceLabel(value)' "$ROOT/BarWidget.qml"
grep -Fq 'Qt.resolvedUrl("examples/workspace-launcher.json")' "$ROOT/BarWidget.qml"
grep -Fq 'mkdir -p' "$ROOT/BarWidget.qml"
grep -Fq 'popup.createConfig' "$ROOT/BarWidget.qml"
grep -Fq 'StdioCollector' "$ROOT/BarWidget.qml"
grep -Fq '"--status"' "$ROOT/BarWidget.qml"
grep -Fq '"--app"' "$ROOT/BarWidget.qml"
TEXT_COUNT="$(grep -c 'Text {' "$ROOT/BarWidget.qml")"
PLAIN_COUNT="$(grep -c 'textFormat: Text.PlainText' "$ROOT/BarWidget.qml")"
test "$TEXT_COUNT" -eq "$PLAIN_COUNT"

echo "13) Test i18n JSON validity, parity across all catalogs and unused-key removal"
test -f "$ROOT/i18n/en.json"
test -f "$ROOT/i18n/pt-BR.json"
test -f "$ROOT/i18n/es.json"
for file in "$ROOT"/i18n/*.json; do
  jq -e 'type == "object" and all(.[]; type == "string" and length > 0)' "$file" >/dev/null
  diff -u <(jq -r 'keys[]' "$ROOT/i18n/en.json" | sort) <(jq -r 'keys[]' "$file" | sort)
  diff -u <(jq -r 'to_entries[] | "\(.key)\t\([.value | scan("%[0-9]+")] | join(","))"' "$ROOT/i18n/en.json" | sort) \
          <(jq -r 'to_entries[] | "\(.key)\t\([.value | scan("%[0-9]+")] | join(","))"' "$file" | sort)
done
for file in "$ROOT"/i18n/*.json; do
  jq -e 'has("tooltip.default") | not' "$file" >/dev/null
  jq -e 'has("popup.hint") | not' "$file" >/dev/null
done
for key in $(grep -o 'strings\.t("[^"]*"' "$ROOT/BarWidget.qml" | sed 's/^strings\.t("//; s/"$//' | sort -u); do
  for file in "$ROOT"/i18n/*.json; do
    jq -e --arg key "$key" 'has($key)' "$file" >/dev/null
  done
done

echo "14) Test launch-setup --status and --app filtering"
cat >"$TMP/status.json" <<'EOF'
{
  "notify": false,
  "launchGraceSeconds": 60,
  "apps": [
    { "name": "Open App", "command": ["/bin/true"], "class": "open.App", "workspace": 1 },
    { "name": "Closed App", "command": ["/bin/true"], "class": "closed.App", "workspace": 2 },
    { "name": "Missing App", "command": ["/nonexistent/binary-for-test"], "class": "missing.App", "workspace": 3 },
    { "name": "Tray App", "command": ["/bin/true"], "class": "tray.App", "process": "bash", "workspace": 4 }
  ]
}
EOF
rm -rf "$XDG_STATE_HOME/omarchy-workspace-launcher"
: >"$MOCK_NOTIFY_LOG"
STATUS_OUT="$(MOCK_CLIENTS='[{"class":"open.App"}]' "$LAUNCH" --config "$TMP/status.json" --status --lang en)"
jq -e 'type == "array" and length == 4' <<<"$STATUS_OUT" >/dev/null
jq -e '.[] | select(.name == "Open App") | .status == "open" and .workspace == "1"' <<<"$STATUS_OUT" >/dev/null
jq -e '.[] | select(.name == "Closed App") | .status == "closed" and .workspace == "2"' <<<"$STATUS_OUT" >/dev/null
jq -e '.[] | select(.name == "Missing App") | .status == "missing" and .workspace == "3"' <<<"$STATUS_OUT" >/dev/null
jq -e '.[] | select(.name == "Tray App") | .status == "closed" and .workspace == "4"' <<<"$STATUS_OUT" >/dev/null
test ! -e "$XDG_STATE_HOME/omarchy-workspace-launcher/launches.json"
test ! -s "$MOCK_NOTIFY_LOG"
UNKNOWN_OUT="$(MOCK_HYPRCTL_FAIL=1 "$LAUNCH" --config "$TMP/status.json" --status --lang en)"
jq -e '[.[] | select(.status == "unknown")] | length == 4' <<<"$UNKNOWN_OUT" >/dev/null
if "$LAUNCH" --config "$TMP/status.json" --status --lang en >/dev/null 2>&1; then
  STATUS_EXIT=0
else
  STATUS_EXIT=$?
fi
test "$STATUS_EXIT" -eq 0

cat >"$TMP/app-only.json" <<'EOF'
{
  "notify": true,
  "launchGraceSeconds": 60,
  "apps": [
    { "name": "Target App", "command": ["/bin/true"], "class": "target.App", "workspace": 1 },
    { "name": "Other App", "command": ["/bin/true"], "class": "other.App", "workspace": 2 }
  ]
}
EOF
APP_DRY="$("$LAUNCH" --config "$TMP/app-only.json" --app "Target App" --dry-run --lang en)"
jq -e '.plan | length == 1' <<<"$APP_DRY" >/dev/null
jq -e '.plan[0].name == "Target App" and .launched == ["Target App"]' <<<"$APP_DRY" >/dev/null
if "$LAUNCH" --config "$TMP/app-only.json" --app "No Such App" --dry-run --lang en >/dev/null 2>&1; then
  echo "expected non-zero exit for unknown --app in dry-run" >&2
  exit 1
fi
rm -rf "$XDG_STATE_HOME/omarchy-workspace-launcher"
: >"$MOCK_NOTIFY_LOG"
if "$LAUNCH" --config "$TMP/app-only.json" --app "No Such App" --lang en >/dev/null 2>&1; then
  echo "expected non-zero exit for unknown --app" >&2
  exit 1
fi
test ! -s "$MOCK_NOTIFY_LOG"
"$LAUNCH" --config "$TMP/app-only.json" --app "Target App" --lang en >/dev/null
grep -Fq -- "Launching: Target App" "$MOCK_NOTIFY_LOG"
! grep -Fq -- "Other App" "$MOCK_NOTIFY_LOG"
jq -e 'keys | length == 1' "$XDG_STATE_HOME/omarchy-workspace-launcher/launches.json" >/dev/null
STATUS_LAUNCH="$(MOCK_CLIENTS='[]' "$LAUNCH" --config "$TMP/status.json" --status --lang en)"
STATUS_SINGLE="$("$LAUNCH" --config "$TMP/app-only.json" --app "Target App" --status --lang en)"
jq -e 'type == "array" and length == 1 and .[0].name == "Target App" and .[0].status == "launching"' <<<"$STATUS_SINGLE" >/dev/null

echo "15) Test automatic Hyprland rules sync on default config"
DEFAULT_JSON="$XDG_CONFIG_HOME/omarchy/workspace-launcher.json"
RULES_LUA="$XDG_CONFIG_HOME/hypr/workspace-launcher.lua"
cp "$TMP/config.json" "$DEFAULT_JSON"
rm -f "$RULES_LUA" "$RULES_LUA".bak.*
: >"$MOCK_HYPRCTL_LOG"
"$LAUNCH" --lang en >/dev/null
test -f "$RULES_LUA"
grep -Fq 'o.window({ class = "^org\\.example\\.App$" }, { workspace = "2 silent" })' "$RULES_LUA"
grep -Fxq -- "reload" "$MOCK_HYPRCTL_LOG"
test "$(head -n 1 "$MOCK_HYPRCTL_LOG")" = "reload"

rm -f "$RULES_LUA" "$RULES_LUA".bak.*
: >"$MOCK_HYPRCTL_LOG"
"$LAUNCH" --dry-run --lang en >/dev/null
"$LAUNCH" --status --lang en >/dev/null
test ! -e "$RULES_LUA"
! grep -Fxq -- "reload" "$MOCK_HYPRCTL_LOG"

for _ in 1 2 3 4; do
  touch -d '2000-01-01 00:00:00' "$RULES_LUA"
  "$LAUNCH" --lang en >/dev/null
done
test "$(find "$XDG_CONFIG_HOME/hypr" -maxdepth 1 -name 'workspace-launcher.lua.bak.*' | wc -l)" -eq 3
! find "$XDG_CONFIG_HOME/hypr" -maxdepth 1 -name '.workspace-launcher.lua.*.tmp' | grep -q .

python3 - "$DEFAULT_JSON" <<'PY'
import json, sys
path = sys.argv[1]
data = {"notify": False, "apps": [{"name": "Synced App", "command": ["/bin/true"], "class": "synced.App", "workspace": 9}]}
with open(path, "w", encoding="utf-8") as fh:
    json.dump(data, fh, indent=2)
PY
: >"$MOCK_HYPRCTL_LOG"
"$LAUNCH" --lang en >/dev/null
grep -Fq 'o.window({ class = "^synced\\.App$" }, { workspace = "9 silent" })' "$RULES_LUA"
! grep -Fq 'org\\.example\\.App' "$RULES_LUA"
grep -Fxq -- "reload" "$MOCK_HYPRCTL_LOG"
: >"$MOCK_HYPRCTL_LOG"
"$LAUNCH" --lang en >/dev/null
! grep -Fxq -- "reload" "$MOCK_HYPRCTL_LOG"
test "$(find "$XDG_CONFIG_HOME/hypr" -maxdepth 1 -name 'workspace-launcher.lua.bak.*' | wc -l)" -eq 3

echo "16) Test multiple setup profiles (CLI, state and Lua rules)"
cat >"$TMP/profiles.json" <<'EOF'
{
  "notify": false,
  "icon": "root-icon",
  "defaultProfile": "Work",
  "apps": [
    { "name": "Root App", "command": ["/bin/true"], "class": "root.App", "workspace": 1 }
  ],
  "profiles": [
    {
      "name": "Work",
      "icon": "work-icon",
      "apps": [
        { "name": "Work App", "command": ["/bin/true"], "class": "work.App", "workspace": 2 },
        { "name": "Shared App", "command": ["/bin/true"], "class": "shared.App", "workspace": 5 }
      ]
    },
    {
      "name": "Personal",
      "apps": [
        { "name": "Personal App", "command": ["/bin/true"], "class": "personal.App", "workspace": 3 },
        { "name": "Shared App", "command": ["/bin/true"], "class": "shared.App", "workspace": 5 }
      ]
    }
  ]
}
EOF
ALL_RULES="$("$GEN" --config "$TMP/profiles.json")"
grep -Fq 'o.window({ class = "^work\\.App$" }, { workspace = "2 silent" })' <<<"$ALL_RULES"
grep -Fq 'o.window({ class = "^personal\\.App$" }, { workspace = "3 silent" })' <<<"$ALL_RULES"
grep -Fq 'o.window({ class = "^shared\\.App$" }, { workspace = "5 silent" })' <<<"$ALL_RULES"
! grep -Fq 'root\\.App' <<<"$ALL_RULES"
test "$(grep -Fc 'o.window({ class = "^shared\\.App$" }, { workspace = "5 silent" })' <<<"$ALL_RULES")" -eq 1
WORK_RULES="$("$GEN" --config "$TMP/profiles.json" --profile Work)"
grep -Fq 'class = "^work\\.App$"' <<<"$WORK_RULES"
grep -Fq 'class = "^shared\\.App$"' <<<"$WORK_RULES"
! grep -Fq 'personal\\.App' <<<"$WORK_RULES"
if "$GEN" --config "$TMP/profiles.json" --profile "No Such" >/dev/null 2>&1; then
  echo "expected non-zero exit for unknown --profile in generate-hypr-rules" >&2
  exit 1
fi

rm -rf "$XDG_STATE_HOME/omarchy-workspace-launcher"
P_DEFAULT="$("$LAUNCH" --config "$TMP/profiles.json" --dry-run --lang en)"
jq -e '.launched == ["Work App", "Shared App"]' <<<"$P_DEFAULT" >/dev/null
! grep -Fq 'Root App' <<<"$P_DEFAULT"
! grep -Fq 'Personal App' <<<"$P_DEFAULT"

mkdir -p "$XDG_STATE_HOME/omarchy-workspace-launcher"
printf 'Personal\n' >"$XDG_STATE_HOME/omarchy-workspace-launcher/active-profile"
P_ACTIVE="$("$LAUNCH" --config "$TMP/profiles.json" --dry-run --lang en)"
jq -e '.launched == ["Personal App", "Shared App"]' <<<"$P_ACTIVE" >/dev/null

printf 'Missing Profile\n' >"$XDG_STATE_HOME/omarchy-workspace-launcher/active-profile"
P_FALLBACK="$("$LAUNCH" --config "$TMP/profiles.json" --dry-run --lang en)"
jq -e '.launched == ["Work App", "Shared App"]' <<<"$P_FALLBACK" >/dev/null

P_WORK="$("$LAUNCH" --config "$TMP/profiles.json" --profile Work --dry-run --lang en)"
jq -e '.launched == ["Work App", "Shared App"]' <<<"$P_WORK" >/dev/null
P_PROFILE_APP="$("$LAUNCH" --config "$TMP/profiles.json" --profile Personal --app "Shared App" --dry-run --lang en)"
jq -e '(.plan | length) == 1 and .launched == ["Shared App"]' <<<"$P_PROFILE_APP" >/dev/null
P_STATUS="$("$LAUNCH" --config "$TMP/profiles.json" --profile Work --status --lang en)"
jq -e 'map(.name) == ["Work App", "Shared App"]' <<<"$P_STATUS" >/dev/null
if BAD_PROFILE_OUT="$("$LAUNCH" --config "$TMP/profiles.json" --profile "No Such" --dry-run --lang en 2>/dev/null)"; then
  echo "expected non-zero exit for unknown --profile in launch-setup" >&2
  exit 1
fi
jq -e '.error == "profile_not_found"' <<<"$BAD_PROFILE_OUT" >/dev/null
if "$LAUNCH" --config "$TMP/profiles.json" --profile "No Such" --lang en >/dev/null 2>&1; then
  echo "expected non-zero exit for unknown --profile without dry-run" >&2
  exit 1
fi
rm -f "$XDG_STATE_HOME/omarchy-workspace-launcher/active-profile"
jq 'del(.defaultProfile)' "$TMP/profiles.json" >"$TMP/profiles-first.json"
P_FIRST="$("$LAUNCH" --config "$TMP/profiles-first.json" --dry-run --lang en)"
jq -e '.launched == ["Work App", "Shared App"]' <<<"$P_FIRST" >/dev/null

grep -Fq 'active-profile' "$ROOT/BarWidget.qml"
grep -Fq '"--profile"' "$ROOT/BarWidget.qml"
grep -Fq 'Qt.MiddleButton' "$ROOT/BarWidget.qml"
grep -Fq 'onWheelMoved' "$ROOT/BarWidget.qml"
grep -Fq 'tooltip.profileWithApps' "$ROOT/BarWidget.qml"
grep -Fq 'function cycleProfile(step)' "$ROOT/BarWidget.qml"

echo "17) Test matchTitle rules and window detection"
cat >"$TMP/matchtitle.json" <<'EOF'
{
  "notify": false,
  "apps": [
    {
      "name": "Editor",
      "command": ["/bin/true"],
      "class": "Code",
      "matchTitle": "Project — Editor",
      "workspace": 2
    },
    {
      "name": "Title Only",
      "command": ["/bin/true"],
      "matchTitle": "File (1) [x].txt",
      "workspace": 3
    },
    {
      "name": "Class Only",
      "command": ["/bin/true"],
      "class": "plain.Class",
      "workspace": 4
    },
    {
      "name": "Bad Title",
      "command": ["/bin/true"],
      "class": "bad.Title",
      "matchTitle": "bad\n-- injected",
      "workspace": 5
    }
  ]
}
EOF
MT_RULES="$("$GEN" --config "$TMP/matchtitle.json")"
grep -Fq 'o.window({ class = "^Code$", title = "^Project — Editor$" }, { workspace = "2 silent" })' <<<"$MT_RULES"
grep -Fq 'o.window({ title = "^File \\(1\\) \\[x\\]\\.txt$" }, { workspace = "3 silent" })' <<<"$MT_RULES"
grep -Fq 'o.window({ class = "^plain\\.Class$" }, { workspace = "4 silent" })' <<<"$MT_RULES"
grep -Fq 'o.window({ class = "^bad\\.Title$" }, { workspace = "5 silent" })' <<<"$MT_RULES"
! grep -Fq 'injected' <<<"$MT_RULES"
MT_LUA="$TMP/matchtitle.lua"
printf '%s\n' "$MT_RULES" >"$MT_LUA"
luac -p "$MT_LUA"

MT_WRONG_TITLE="$(MOCK_CLIENTS='[{"class":"Code","title":"Wrong Title","workspace":{"id":2,"name":"2"}}]' "$LAUNCH" --config "$TMP/matchtitle.json" --dry-run --lang en)"
jq -e '.launched | index("Editor") != null' <<<"$MT_WRONG_TITLE" >/dev/null
MT_RIGHT_TITLE="$(MOCK_CLIENTS='[{"class":"Code","title":"Project — Editor","workspace":{"id":2,"name":"2"}},{"class":"Code","title":"Other","workspace":{"id":2,"name":"2"}}]' "$LAUNCH" --config "$TMP/matchtitle.json" --dry-run --lang en)"
jq -e '.launched | index("Editor") == null' <<<"$MT_RIGHT_TITLE" >/dev/null
jq -e '.already | index("Editor") != null' <<<"$MT_RIGHT_TITLE" >/dev/null
MT_TITLE_ONLY="$(MOCK_CLIENTS='[{"class":"anything","title":"File (1) [x].txt","workspace":{"id":3,"name":"3"}}]' "$LAUNCH" --config "$TMP/matchtitle.json" --dry-run --lang en)"
jq -e '.already | index("Title Only") != null' <<<"$MT_TITLE_ONLY" >/dev/null
MT_STATUS="$(MOCK_CLIENTS='[{"class":"Code","title":"Project — Editor"},{"class":"plain.Class","title":"Any"}]' "$LAUNCH" --config "$TMP/matchtitle.json" --status --lang en)"
jq -e '.[] | select(.name == "Editor") | .status == "open"' <<<"$MT_STATUS" >/dev/null
jq -e '.[] | select(.name == "Title Only") | .status == "closed"' <<<"$MT_STATUS" >/dev/null
jq -e '.[] | select(.name == "Class Only") | .status == "open"' <<<"$MT_STATUS" >/dev/null

echo "18) Test enforceWorkspace delayed-window fallback and dry-run isolation"
mkdir -p "$TMP/enforcebin"
cat >"$TMP/enforcebin/hyprctl" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$MOCK_ENFORCE_LOG"
if [ "${1:-}" = "clients" ]; then
  n=0
  if [ -f "$MOCK_ENFORCE_COUNT" ]; then
    n="$(cat "$MOCK_ENFORCE_COUNT")"
  fi
  echo $((n + 1)) >"$MOCK_ENFORCE_COUNT"
  if [ "$n" -eq 0 ]; then
    printf '%s\n' '[{"address":"0x100","class":"Other","title":"Other","workspace":{"id":1,"name":"1"}}]'
  else
    printf '%s\n' '[{"address":"0x100","class":"Other","title":"Other","workspace":{"id":1,"name":"1"}},{"address":"0xNOTHEX","class":"Delayed.App","title":"Delayed","workspace":{"id":1,"name":"1"}},{"address":"0xAbC","class":"Delayed.App","title":"Delayed","workspace":{"id":1,"name":"1"}}]'
  fi
  exit 0
fi
exit 0
EOF
chmod +x "$TMP/enforcebin/hyprctl"
export MOCK_ENFORCE_LOG="$TMP/enforce.log"
export MOCK_ENFORCE_COUNT="$TMP/enforce.count"
: >"$MOCK_ENFORCE_LOG"
rm -f "$MOCK_ENFORCE_COUNT"
cat >"$TMP/enforce.json" <<'EOF'
{
  "notify": false,
  "apps": [
    {
      "name": "Delayed App",
      "command": ["/bin/true"],
      "class": "Delayed.App",
      "matchTitle": "Delayed",
      "workspace": 5,
      "enforceWorkspace": true,
      "enforceTimeoutSeconds": 5
    }
  ]
}
EOF
rm -rf "$XDG_STATE_HOME/omarchy-workspace-launcher"
OLD_PATH="$PATH"
export PATH="$TMP/enforcebin:$PATH"
"$LAUNCH" --config "$TMP/enforce.json" --dry-run --lang en >/dev/null
sleep 0.8
! grep -Fq 'dispatch' "$MOCK_ENFORCE_LOG"
test "$(cat "$MOCK_ENFORCE_COUNT")" -eq 1

rm -f "$MOCK_ENFORCE_COUNT"
: >"$MOCK_ENFORCE_LOG"
"$LAUNCH" --config "$TMP/enforce.json" --lang en >/dev/null
ENFORCE_FOUND=0
for _ in $(seq 1 40); do
  if grep -Fq -- 'dispatch movetoworkspacesilent 5,address:0xAbC' "$MOCK_ENFORCE_LOG"; then
    ENFORCE_FOUND=1
    break
  fi
  sleep 0.1
done
PATH="$OLD_PATH"
test "$ENFORCE_FOUND" -eq 1
! grep -Fq '0xNOTHEX' "$MOCK_ENFORCE_LOG"
grep -Fq -- 'clients -j' "$MOCK_ENFORCE_LOG"

echo "19) Test desktop discovery (--discover), --init and integrated keybind (o.bind)"
DESK_HOME="$TMP/deskhome"
DESK_DATA_HOME="$TMP/desk-data-home"
DESK_DATA_DIR="$TMP/desk-data-dir"
mkdir -p "$DESK_HOME" "$DESK_DATA_HOME/applications" "$DESK_DATA_DIR/applications"

cat >"$DESK_DATA_HOME/applications/ztestchrome.desktop" <<'EOF'
[Desktop Entry]
Type=Application
Name=ZTest Chrome
Exec=/bin/true --flag %U %f
StartupWMClass=ZTestChromeWM
EOF
cat >"$DESK_DATA_HOME/applications/zteststeam.desktop" <<'EOF'
[Desktop Entry]
Type=Application
Name=ZTest Steam
Exec=/bin/true %f
StartupWMClass=ZTestSteamWM
EOF
cat >"$DESK_DATA_HOME/applications/ztesthidden.desktop" <<'EOF'
[Desktop Entry]
Type=Application
Name=ZTest Hidden
Exec=/bin/true
NoDisplay=true
StartupWMClass=ZTestHiddenWM
EOF
cat >"$DESK_DATA_HOME/applications/ztesthiddentwo.desktop" <<'EOF'
[Desktop Entry]
Type=Application
Name=ZTest Hidden Two
Exec=/bin/true
Hidden=true
StartupWMClass=ZTestHiddenTwoWM
EOF
cat >"$DESK_DATA_HOME/applications/ztestmissing.desktop" <<'EOF'
[Desktop Entry]
Type=Application
Name=ZTest Missing
Exec=/nonexistent/ztest-missing %U
StartupWMClass=ZTestMissingWM
EOF
cat >"$DESK_DATA_HOME/applications/ztestlink.desktop" <<'EOF'
[Desktop Entry]
Type=Link
Name=ZTest Link
Exec=/bin/true
URL=https://example.invalid/
EOF
cat >"$DESK_DATA_HOME/applications/ztestpercent.desktop" <<'EOF'
[Desktop Entry]
Type=Application
Name=ZTest 100% Tool
Comment=First duplicate value
Comment=Second duplicate value
Exec=/bin/true --tag=100%%
StartupWMClass=ZTestPercentWM
EOF
cat >"$DESK_DATA_HOME/applications/ztestoverride.desktop" <<'EOF'
[Desktop Entry]
Type=Application
Name=ZTest Override
Exec=/bin/true
StartupWMClass=ZTestUserOverrideWM
EOF
cat >"$DESK_DATA_DIR/applications/ztestoverride.desktop" <<'EOF'
[Desktop Entry]
Type=Application
Name=ZTest Override System
Exec=/bin/true
StartupWMClass=ZTestSystemOverrideWM
EOF
cat >"$DESK_DATA_DIR/applications/ztestfaketool.desktop" <<'EOF'
[Desktop Entry]
Type=Application
Name=ZTest Fake Tool
Exec=/bin/true %u
EOF

disc_run() {
  HOME="$DESK_HOME" XDG_DATA_HOME="$DESK_DATA_HOME" XDG_DATA_DIRS="$DESK_DATA_DIR" "$GEN" "$@"
}

DISC_FILTERED="$(disc_run --discover "ztestchrome,zteststeam")"
jq -e 'length == 2' <<<"$DISC_FILTERED" >/dev/null
jq -e '.[] | select(.desktopId == "ztestchrome.desktop") | .name == "ZTest Chrome" and .class == "ZTestChromeWM" and .classSource == "StartupWMClass" and .command == ["/bin/true", "--flag"]' <<<"$DISC_FILTERED" >/dev/null
jq -e '.[] | select(.desktopId == "zteststeam.desktop") | .name == "ZTest Steam" and .class == "ZTestSteamWM" and .classSource == "StartupWMClass" and .command == ["/bin/true"]' <<<"$DISC_FILTERED" >/dev/null
! grep -Fq 'ztesthidden' <<<"$DISC_FILTERED"

DISC_HIDDEN="$(disc_run --discover "ztesthidden,ztesthiddentwo,ztestmissing,ztestlink")"
jq -e 'length == 0' <<<"$DISC_HIDDEN" >/dev/null

DISC_FAKE="$(disc_run --discover "ztestfaketool")"
jq -e 'length == 1 and .[0].desktopId == "ztestfaketool.desktop" and .[0].class == "ztestfaketool" and .[0].classSource == "desktopId" and .[0].command == ["/bin/true"]' <<<"$DISC_FAKE" >/dev/null

DISC_OVERRIDE="$(disc_run --discover "ztestoverride")"
jq -e 'length == 1 and .[0].name == "ZTest Override" and .[0].class == "ZTestUserOverrideWM"' <<<"$DISC_OVERRIDE" >/dev/null

DISC_PERCENT="$(disc_run --discover "ztestpercent")"
jq -e 'length == 1 and .[0].name == "ZTest 100% Tool" and .[0].command == ["/bin/true", "--tag=100"]' <<<"$DISC_PERCENT" >/dev/null

INIT_PATH="$TMP/init-config.json"
disc_run --init "$INIT_PATH" --apps "zteststeam,ztestchrome" >/dev/null
jq -e . "$INIT_PATH" >/dev/null
jq -e '.apps | length == 2' "$INIT_PATH" >/dev/null
jq -e '.apps[0].name == "ZTest Steam" and .apps[0].workspace == 1 and .apps[0].class == "ZTestSteamWM" and .apps[0].command == ["/bin/true"]' "$INIT_PATH" >/dev/null
jq -e '.apps[1].name == "ZTest Chrome" and .apps[1].workspace == 2 and .apps[1].class == "ZTestChromeWM" and .apps[1].command == ["/bin/true", "--flag"]' "$INIT_PATH" >/dev/null
"$GEN" --config "$INIT_PATH" | grep -Fq 'o.window({ class = "^ZTestChromeWM$" }, { workspace = "2 silent" })'

cp "$INIT_PATH" "$TMP/init-original.json"
if disc_run --init "$INIT_PATH" --apps "ztestfaketool" >/dev/null 2>&1; then
  echo "expected --init to refuse overwriting an existing config without --force" >&2
  exit 1
fi
cmp -s "$INIT_PATH" "$TMP/init-original.json"

disc_run --init "$INIT_PATH" --apps "ztestfaketool" --force >/dev/null
jq -e '.apps | length == 1 and .[0].name == "ZTest Fake Tool" and .[0].workspace == 1 and .[0].class == "ztestfaketool"' "$INIT_PATH" >/dev/null
test "$(find "$TMP" -maxdepth 1 -name 'init-config.json.bak.*' | wc -l)" -eq 1
INIT_BACKUP="$(find "$TMP" -maxdepth 1 -name 'init-config.json.bak.*' | head -n 1)"
cmp -s "$INIT_BACKUP" "$TMP/init-original.json"

HOME="$DESK_HOME" XDG_DATA_HOME="$DESK_DATA_HOME" XDG_DATA_DIRS="$DESK_DATA_DIR" XDG_CONFIG_HOME="$TMP/init-default-cfg" "$GEN" --init --apps "ztestchrome" >/dev/null
test -f "$TMP/init-default-cfg/omarchy/workspace-launcher.json"
jq -e '.apps | length == 1 and .[0].name == "ZTest Chrome"' "$TMP/init-default-cfg/omarchy/workspace-launcher.json" >/dev/null

BIND_JSON="$TMP/keybind.json"
cat >"$BIND_JSON" <<'EOF'
{
  "notify": false,
  "keybind": "SUPER + SHIFT + W",
  "apps": [
    { "name": "Bind App", "command": ["/bin/true"], "class": "bind.App", "workspace": 2 }
  ]
}
EOF
LAUNCH_ABS="$(realpath "$ROOT/bin/launch-setup")"
BIND_JSON_ABS="$(realpath "$BIND_JSON")"
BIND_LUA="$("$GEN" --config "$BIND_JSON")"
grep -Fq 'o.bind("SUPER + SHIFT + W", "Workspace Launcher", "' <<<"$BIND_LUA"
grep -Fq "'$LAUNCH_ABS' --config '$BIND_JSON_ABS'" <<<"$BIND_LUA"
printf '%s\n' "$BIND_LUA" >"$TMP/keybind.lua"
luac -p "$TMP/keybind.lua"

CLI_BIND_LUA="$("$GEN" --config "$BIND_JSON" --bind "SUPER + SHIFT + ALT + L")"
grep -Fq 'o.bind("SUPER + SHIFT + ALT + L", "Workspace Launcher"' <<<"$CLI_BIND_LUA"
! grep -Fq 'SUPER + SHIFT + W' <<<"$CLI_BIND_LUA"
printf '%s\n' "$CLI_BIND_LUA" >"$TMP/keybind-cli.lua"
luac -p "$TMP/keybind-cli.lua"

if "$GEN" --config "$BIND_JSON" --bind 'SUPER + "W"' >/dev/null 2>&1; then
  echo "expected invalid --bind to be rejected" >&2
  exit 1
fi

mkdir -p "$TMP/bind-default-cfg/omarchy"
cp "$BIND_JSON" "$TMP/bind-default-cfg/omarchy/workspace-launcher.json"
DEFAULT_BIND_LUA="$(XDG_CONFIG_HOME="$TMP/bind-default-cfg" "$GEN")"
grep -Fq "o.bind(\"SUPER + SHIFT + W\", \"Workspace Launcher\", \"'$LAUNCH_ABS'\")" <<<"$DEFAULT_BIND_LUA"
! grep -Fq -- "--config" <<<"$DEFAULT_BIND_LUA"
printf '%s\n' "$DEFAULT_BIND_LUA" >"$TMP/keybind-default.lua"
luac -p "$TMP/keybind-default.lua"

SYNC_JSON="$XDG_CONFIG_HOME/omarchy/workspace-launcher.json"
cat >"$SYNC_JSON" <<'EOF'
{
  "notify": false,
  "keybind": "SUPER + SHIFT + W",
  "apps": [
    { "name": "Bind Sync App", "command": ["/bin/true"], "class": "bindsync.App", "workspace": 7 }
  ]
}
EOF
rm -f "$RULES_LUA" "$RULES_LUA".bak.*
: >"$MOCK_HYPRCTL_LOG"
"$LAUNCH" --lang en >/dev/null
grep -Fq 'o.bind("SUPER + SHIFT + W", "Workspace Launcher"' "$RULES_LUA"
grep -Fq 'o.window({ class = "^bindsync\\.App$" }, { workspace = "7 silent" })' "$RULES_LUA"
! grep -Fq -- "--config" "$RULES_LUA"
luac -p "$RULES_LUA"
touch -d '2000-01-01 00:00:00' "$RULES_LUA"
: >"$MOCK_HYPRCTL_LOG"
"$LAUNCH" --lang en >/dev/null
grep -Fq 'o.bind("SUPER + SHIFT + W", "Workspace Launcher"' "$RULES_LUA"
luac -p "$RULES_LUA"

echo "20) Test visual wizard backend (--from-json) and QML hooks"
WIZ_JSON="$TMP/wizard.json"
cat >"$TMP/wizard-payload.json" <<'EOF'
{
  "icon": "󰊗",
  "notify": true,
  "launchGraceSeconds": 20,
  "apps": [
    {
      "name": "Wizard Chrome",
      "command": ["/bin/true", "--flag"],
      "class": "WizardChromeWM",
      "workspace": 2
    },
    {
      "name": "Wizard Steam",
      "command": ["/bin/true"],
      "class": "WizardSteamWM",
      "workspace": 5
    }
  ]
}
EOF
"$GEN" --init "$WIZ_JSON" --from-json <"$TMP/wizard-payload.json" >/dev/null
jq -e '.icon == "󰊗" and .notify == true and .launchGraceSeconds == 20 and (.apps | length) == 2' "$WIZ_JSON" >/dev/null
jq -e '.apps[0].name == "Wizard Chrome" and .apps[0].workspace == 2 and .apps[0].class == "WizardChromeWM" and .apps[0].command == ["/bin/true", "--flag"]' "$WIZ_JSON" >/dev/null
jq -e '.apps[1].name == "Wizard Steam" and .apps[1].workspace == 5 and .apps[1].class == "WizardSteamWM"' "$WIZ_JSON" >/dev/null
"$GEN" --config "$WIZ_JSON" | grep -Fq 'o.window({ class = "^WizardChromeWM$" }, { workspace = "2 silent" })'
"$GEN" --config "$WIZ_JSON" | grep -Fq 'o.window({ class = "^WizardSteamWM$" }, { workspace = "5 silent" })'

cp "$WIZ_JSON" "$TMP/wizard-original.json"
if "$GEN" --init "$WIZ_JSON" --from-json <"$TMP/wizard-payload.json" >/dev/null 2>&1; then
  echo "expected --init --from-json to refuse overwrite without --force" >&2
  exit 1
fi
cmp -s "$WIZ_JSON" "$TMP/wizard-original.json"
cat >"$TMP/wizard-updated.json" <<'EOF'
{"notify": false, "apps": [{"name": "Wizard Only", "command": ["/bin/true"], "class": "WizardOnlyWM", "workspace": "7"}]}
EOF
"$GEN" --init "$WIZ_JSON" --from-json --force <"$TMP/wizard-updated.json" >/dev/null
jq -e '.notify == false and (.apps | length) == 1 and .apps[0].class == "WizardOnlyWM" and .apps[0].workspace == "7"' "$WIZ_JSON" >/dev/null
test "$(find "$TMP" -maxdepth 1 -name 'wizard.json.bak.*' | wc -l)" -eq 1
cmp -s "$(find "$TMP" -maxdepth 1 -name 'wizard.json.bak.*' | head -n 1)" "$TMP/wizard-original.json"

cp "$WIZ_JSON" "$TMP/wizard-before-invalid.json"
if "$GEN" --init "$WIZ_JSON" --from-json --force >/dev/null 2>&1 <<<'{"apps": ['; then
  echo "expected malformed JSON stdin to be rejected" >&2
  exit 1
fi
cmp -s "$WIZ_JSON" "$TMP/wizard-before-invalid.json"
if "$GEN" --init "$WIZ_JSON" --from-json --force >/dev/null 2>&1 <<<'{"apps":[{"name":"Bad","command":["/bin/true"],"workspace":0}]}'; then
  echo "expected invalid workspace from stdin to be rejected" >&2
  exit 1
fi
cmp -s "$WIZ_JSON" "$TMP/wizard-before-invalid.json"
if "$GEN" --config "$TMP/config.json" --from-json <"$TMP/wizard-payload.json" >/dev/null 2>&1; then
  echo "expected --from-json without --init to fail" >&2
  exit 1
fi
if "$GEN" --init "$TMP/never-created.json" --from-json --apps "x" <"$TMP/wizard-payload.json" >/dev/null 2>&1; then
  echo "expected --from-json with --apps to fail" >&2
  exit 1
fi
test ! -e "$TMP/never-created.json"
if "$GEN" --init "$TMP/never-created.json" --from-json --force >/dev/null 2>&1 <<<'{"profiles":[],"apps":[]}'; then
  echo "expected profiles input to be rejected by --from-json" >&2
  exit 1
fi
test ! -e "$TMP/never-created.json"
XDG_CONFIG_HOME="$TMP/wizard-default-cfg" "$GEN" --init --from-json <"$TMP/wizard-payload.json" >/dev/null
jq -e '(.apps | length) == 2' "$TMP/wizard-default-cfg/omarchy/workspace-launcher.json" >/dev/null

grep -Fq 'function openWizard()' "$ROOT/BarWidget.qml"
grep -Fq '"--discover"' "$ROOT/BarWidget.qml"
grep -Fq '"--from-json"' "$ROOT/BarWidget.qml"
grep -Fq 'wizardFilteredApps' "$ROOT/BarWidget.qml"
grep -Fq 'wizardToggleApp' "$ROOT/BarWidget.qml"
grep -Fq 'wizardMoveSelected' "$ROOT/BarWidget.qml"
grep -Fq 'wizardAdjustWorkspace' "$ROOT/BarWidget.qml"
grep -Fq 'wizardBuildConfig' "$ROOT/BarWidget.qml"
grep -Fq 'popup.wizard' "$ROOT/BarWidget.qml"
grep -Fq 'wizard.saved' "$ROOT/BarWidget.qml"

echo "21) Test --doctor/--validate diagnostics"
DOC_CFG="$TMP/doctor-cfg"
mkdir -p "$DOC_CFG/omarchy" "$DOC_CFG/hypr"
cat >"$DOC_CFG/omarchy/workspace-launcher.json" <<'EOF'
{
  "notify": false,
  "configVersion": 1,
  "apps": [
    { "name": "Doctor App One", "command": ["/bin/true"], "class": "doctor.One", "workspace": 1 },
    { "name": "Doctor App Two", "command": ["/bin/true"], "class": "doctor.Two", "workspace": 2 }
  ]
}
EOF
"$GEN" --config "$DOC_CFG/omarchy/workspace-launcher.json" --write "$DOC_CFG/hypr/workspace-launcher.lua"
printf '%s\n' 'require("hypr.workspace-launcher")' >"$DOC_CFG/hypr/hyprland.lua"
DOC_OUT="$(XDG_CONFIG_HOME="$DOC_CFG" "$GEN" --config "$DOC_CFG/omarchy/workspace-launcher.json" --doctor)"
grep -Fq '[OK] config:schema: config schema is valid' <<<"$DOC_OUT"
! grep -Fq '[FAIL]' <<<"$DOC_OUT"
grep -Fq 'Summary: 13 ok, 0 warning(s), 0 error(s) -> OK' <<<"$DOC_OUT"
DOC_JSON="$(XDG_CONFIG_HOME="$DOC_CFG" "$GEN" --config "$DOC_CFG/omarchy/workspace-launcher.json" --validate --json)"
jq -e '.ok == true and .summary.errors == 0 and .summary.warnings == 0 and (.checks | length == 13)' <<<"$DOC_JSON" >/dev/null
jq -e '.checks[] | select(.name == "tool:hyprctl" and .status == "ok")' <<<"$DOC_JSON" >/dev/null
jq -e '.checks[] | select(.name == "executables" and .status == "ok")' <<<"$DOC_JSON" >/dev/null

: >"$MOCK_HYPRCTL_LOG"
BEFORE_RULES="$(cat "$DOC_CFG/hypr/workspace-launcher.lua")"
XDG_CONFIG_HOME="$DOC_CFG" "$GEN" --config "$DOC_CFG/omarchy/workspace-launcher.json" --doctor >/dev/null
test ! -s "$MOCK_HYPRCTL_LOG"
test "$(cat "$DOC_CFG/hypr/workspace-launcher.lua")" = "$BEFORE_RULES"
test "$(find "$DOC_CFG/hypr" -maxdepth 1 -name '*.bak.*' | wc -l)" -eq 0

# Missing rules/hyprland require are warnings, not fatal errors.
DOC_WARN_CFG="$TMP/doctor-warn-cfg"
mkdir -p "$DOC_WARN_CFG/omarchy"
cp "$DOC_CFG/omarchy/workspace-launcher.json" "$DOC_WARN_CFG/omarchy/workspace-launcher.json"
DOC_WARN_JSON="$(XDG_CONFIG_HOME="$DOC_WARN_CFG" "$GEN" --config "$DOC_WARN_CFG/omarchy/workspace-launcher.json" --doctor --json)"
jq -e '.ok == true and .summary.errors == 0 and .summary.warnings >= 2' <<<"$DOC_WARN_JSON" >/dev/null
jq -e '.checks[] | select(.name == "rules:file" and .status == "warning")' <<<"$DOC_WARN_JSON" >/dev/null
jq -e '.checks[] | select(.name == "rules:loaded" and .status == "warning")' <<<"$DOC_WARN_JSON" >/dev/null
test ! -e "$DOC_WARN_CFG/hypr/workspace-launcher.lua"

# Missing config, broken JSON and schema errors exit 1.
if DOC_MISSING="$(XDG_CONFIG_HOME="$DOC_CFG" "$GEN" --config "$TMP/doctor-missing.json" --doctor --json 2>/dev/null)"; then
  echo "expected --doctor to fail for missing config" >&2
  exit 1
fi
jq -e '.ok == false and (.checks[] | select(.name == "config" and .status == "error"))' <<<"$DOC_MISSING" >/dev/null
printf '{"apps": [' >"$TMP/doctor-broken.json"
if DOC_BROKEN="$(XDG_CONFIG_HOME="$DOC_CFG" "$GEN" --config "$TMP/doctor-broken.json" --doctor --json 2>/dev/null)"; then
  echo "expected --doctor to fail for broken JSON" >&2
  exit 1
fi
jq -e '.ok == false and (.checks[] | select(.name == "config:json" and .status == "error"))' <<<"$DOC_BROKEN" >/dev/null

cat >"$TMP/doctor-bad.json" <<'EOF'
{
  "notify": "yes",
  "launchGraceSeconds": 999,
  "keybind": "BAD\"KEY",
  "apps": [
    { "name": "Missing Binary", "command": ["/nonexistent/doctor-test"], "class": "same.Class", "workspace": 1 },
    { "name": "Broken Workspace", "command": ["/bin/true"], "class": "same.Class", "workspace": 0 },
    { "name": "Duplicate Workspace", "command": ["/bin/true"], "class": "other.Class", "workspace": 1 },
    { "name": "Duplicate Class", "command": ["/bin/true"], "class": "same.Class", "workspace": 2 }
  ]
}
EOF
if DOC_BAD_OUT="$(XDG_CONFIG_HOME="$DOC_CFG" "$GEN" --config "$TMP/doctor-bad.json" --doctor 2>&1)"; then
  echo "expected --doctor to fail for invalid schema/executables/duplicates" >&2
  exit 1
fi
grep -Fq "'notify' must be a boolean" <<<"$DOC_BAD_OUT"
grep -Fq "'launchGraceSeconds' must be between 0 and 300" <<<"$DOC_BAD_OUT"
grep -Fq "invalid 'keybind' value" <<<"$DOC_BAD_OUT"
grep -Fq "invalid or missing 'workspace'" <<<"$DOC_BAD_OUT"
grep -Fq "duplicate workspace '1'" <<<"$DOC_BAD_OUT"
grep -Fq "duplicate class 'same.Class'" <<<"$DOC_BAD_OUT"
grep -Fq 'executable not found: /nonexistent/doctor-test' <<<"$DOC_BAD_OUT"
DOC_PROFILES_JSON="$(XDG_CONFIG_HOME="$DOC_CFG" "$GEN" --config "$TMP/profiles.json" --doctor --json)"
jq -e '.ok == true and .summary.errors == 0' <<<"$DOC_PROFILES_JSON" >/dev/null

# --doctor/--validate conflicts and --json without --doctor are rejected.
if XDG_CONFIG_HOME="$DOC_CFG" "$GEN" --config "$TMP/doctor-bad.json" --doctor --write "$TMP/doctor-never.lua" >/dev/null 2>&1; then
  echo "expected --doctor with --write to fail" >&2
  exit 1
fi
test ! -e "$TMP/doctor-never.lua"
if XDG_CONFIG_HOME="$DOC_CFG" "$GEN" --config "$TMP/doctor-bad.json" --json >/dev/null 2>&1; then
  echo "expected --json without --doctor to fail" >&2
  exit 1
fi

echo "22) Test flexible window matching (classAliases, initialClass, titleAliases) and --discover --running"
cat >"$TMP/flex.json" <<'EOF'
{
  "notify": false,
  "apps": [
    {
      "name": "Flex Class",
      "command": ["/bin/true"],
      "class": "primary.Class",
      "classAliases": ["alias.One", "alias.Two"],
      "initialClass": "initial.Class",
      "workspace": 2
    },
    {
      "name": "Flex Title",
      "command": ["/bin/true"],
      "matchTitle": "Primary Title",
      "titleAliases": ["Alt Title (1)"],
      "workspace": 3
    },
    {
      "name": "Initial Only",
      "command": ["/bin/true"],
      "initialClass": "initial.Only",
      "workspace": 4
    }
  ]
}
EOF
FLEX_RULES="$("$GEN" --config "$TMP/flex.json")"
grep -Fq 'o.window({ class = "^(primary\\.Class|alias\\.One|alias\\.Two|initial\\.Class)$" }, { workspace = "2 silent" })' <<<"$FLEX_RULES"
grep -Fq 'o.window({ title = "^(Primary Title|Alt Title \\(1\\))$" }, { workspace = "3 silent" })' <<<"$FLEX_RULES"
grep -Fq 'o.window({ class = "^initial\\.Only$" }, { workspace = "4 silent" })' <<<"$FLEX_RULES"
printf '%s\n' "$FLEX_RULES" >"$TMP/flex.lua"
luac -p "$TMP/flex.lua"

FLEX_STATUS="$(MOCK_CLIENTS='[{"class":"alias.One","title":"x"},{"class":"Changed.Later","initialClass":"initial.Class","title":"y"},{"class":"anything","title":"Alt Title (1)"}]' "$LAUNCH" --config "$TMP/flex.json" --status --lang en)"
jq -e '.[] | select(.name == "Flex Class") | .status == "open"' <<<"$FLEX_STATUS" >/dev/null
jq -e '.[] | select(.name == "Flex Title") | .status == "open"' <<<"$FLEX_STATUS" >/dev/null
jq -e '.[] | select(.name == "Initial Only") | .status == "closed"' <<<"$FLEX_STATUS" >/dev/null

for alias in alias.One alias.Two; do
  ALIAS_DRY="$(MOCK_CLIENTS="[{\"class\":\"$alias\",\"title\":\"Wrong Title\"}]" "$LAUNCH" --config "$TMP/flex.json" --dry-run --lang en)"
  jq -e '.plan[] | select(.name == "Flex Class") | .reason == "already_open"' <<<"$ALIAS_DRY" >/dev/null
done
INITIAL_DRY="$(MOCK_CLIENTS='[{"class":"Changed.Later","initialClass":"initial.Only","title":"x"}]' "$LAUNCH" --config "$TMP/flex.json" --dry-run --lang en)"
jq -e '.plan[] | select(.name == "Initial Only") | .reason == "already_open"' <<<"$INITIAL_DRY" >/dev/null
INITIAL_MAPPED_DRY="$(MOCK_CLIENTS='[{"class":"Changed.Later","initialClass":"initial.Class","title":"x"}]' "$LAUNCH" --config "$TMP/flex.json" --dry-run --lang en)"
jq -e '.plan[] | select(.name == "Flex Class") | .reason == "already_open"' <<<"$INITIAL_MAPPED_DRY" >/dev/null
TITLE_ALIAS_DRY="$(MOCK_CLIENTS='[{"class":"Whatever","title":"Alt Title (1)"}]' "$LAUNCH" --config "$TMP/flex.json" --dry-run --lang en)"
jq -e '.plan[] | select(.name == "Flex Title") | .reason == "already_open"' <<<"$TITLE_ALIAS_DRY" >/dev/null
jq -e '.plan[] | select(.name == "Flex Class") | .action == "launch"' <<<"$TITLE_ALIAS_DRY" >/dev/null
WRONG_DRY="$(MOCK_CLIENTS='[{"class":"alias.Three","title":"Wrong Title"}]' "$LAUNCH" --config "$TMP/flex.json" --dry-run --lang en)"
jq -e '.plan[] | select(.name == "Flex Class") | .action == "launch"' <<<"$WRONG_DRY" >/dev/null
jq -e '.plan[] | select(.name == "Flex Title") | .action == "launch"' <<<"$WRONG_DRY" >/dev/null
jq -e '.plan[] | select(.name == "Initial Only") | .action == "launch"' <<<"$WRONG_DRY" >/dev/null

cat >"$TMP/flex-profiles.json" <<'EOF'
{
  "notify": false,
  "profiles": [
    {
      "name": "One",
      "apps": [
        {
          "name": "Flex Shared",
          "command": ["/bin/true"],
          "class": "shared.Class",
          "classAliases": ["shared.Alias"],
          "workspace": 5
        }
      ]
    },
    {
      "name": "Two",
      "apps": [
        {
          "name": "Flex Shared",
          "command": ["/bin/true"],
          "class": "shared.Class",
          "classAliases": ["shared.Alias"],
          "workspace": 5
        }
      ]
    }
  ]
}
EOF
FLEX_PROFILE_RULES="$("$GEN" --config "$TMP/flex-profiles.json")"
test "$(grep -c 'o\.window' <<<"$FLEX_PROFILE_RULES")" -eq 1

cat >"$TMP/flex-payload.json" <<'EOF'
{
  "notify": false,
  "apps": [
    {
      "name": "Flex From Json",
      "command": ["/bin/true"],
      "classAliases": ["one.Class", "two.Class"],
      "initialClass": "initial.Json",
      "titleAliases": ["Title One", "Title Two"],
      "workspace": 6
    }
  ]
}
EOF
"$GEN" --init "$TMP/flex-init.json" --from-json <"$TMP/flex-payload.json" >/dev/null
jq -e '.apps[0].classAliases == ["one.Class", "two.Class"] and .apps[0].initialClass == "initial.Json" and .apps[0].titleAliases == ["Title One", "Title Two"] and .apps[0].workspace == 6' "$TMP/flex-init.json" >/dev/null
FLEX_INIT_RULES="$("$GEN" --config "$TMP/flex-init.json")"
grep -Fq 'o.window({ class = "^(one\\.Class|two\\.Class|initial\\.Json)$", title = "^(Title One|Title Two)$" }, { workspace = "6 silent" })' <<<"$FLEX_INIT_RULES"
printf '%s\n' "$FLEX_INIT_RULES" >"$TMP/flex-init.lua"
luac -p "$TMP/flex-init.lua"

FLEX_DOC_CFG="$TMP/flex-doctor-cfg"
mkdir -p "$FLEX_DOC_CFG/omarchy"
cp "$TMP/flex.json" "$FLEX_DOC_CFG/omarchy/workspace-launcher.json"
FLEX_DOC_JSON="$(XDG_CONFIG_HOME="$FLEX_DOC_CFG" "$GEN" --config "$FLEX_DOC_CFG/omarchy/workspace-launcher.json" --doctor --json)"
jq -e '.ok == true and .summary.errors == 0' <<<"$FLEX_DOC_JSON" >/dev/null
cat >"$TMP/flex-bad.json" <<'EOF'
{
  "notify": false,
  "apps": [
    {
      "name": "Bad Aliases",
      "command": ["/bin/true"],
      "class": "bad.Class",
      "classAliases": "not-array",
      "initialClass": 5,
      "titleAliases": ["good", "bad\nline"],
      "workspace": 1
    },
    {
      "name": "Alias One",
      "command": ["/bin/true"],
      "class": "first.Class",
      "classAliases": ["shared.Alias"],
      "workspace": 2
    },
    {
      "name": "Alias Two",
      "command": ["/bin/true"],
      "class": "second.Class",
      "classAliases": ["shared.Alias"],
      "workspace": 3
    }
  ]
}
EOF
if FLEX_BAD_DOC="$(XDG_CONFIG_HOME="$FLEX_DOC_CFG" "$GEN" --config "$TMP/flex-bad.json" --doctor 2>&1)"; then
  echo "expected --doctor to fail for invalid alias fields" >&2
  exit 1
fi
grep -Fq "'classAliases' must be a JSON array" <<<"$FLEX_BAD_DOC"
grep -Fq "'initialClass' must be a string" <<<"$FLEX_BAD_DOC"
grep -Fq "invalid 'titleAliases' value 'bad line'" <<<"$FLEX_BAD_DOC"
grep -Fq "duplicate class 'shared.Alias'" <<<"$FLEX_BAD_DOC"

DISC_PLAIN="$(disc_run --discover "ztestchrome")"
jq -e '.[0] | has("running") | not' <<<"$DISC_PLAIN" >/dev/null
RUNNING_JSON="$(MOCK_CLIENTS='[{"address":"0xabc","class":"ChangedChrome","initialClass":"ZTestChromeWM","title":"ZTest Chrome Window","workspace":{"id":2,"name":"2"}}]' disc_run --discover "ztestchrome,zteststeam" --running)"
jq -e 'length == 2' <<<"$RUNNING_JSON" >/dev/null
jq -e '.[] | select(.desktopId == "ztestchrome.desktop") | .running == true and .observedClasses == ["ChangedChrome", "ZTestChromeWM"] and .observedTitles == ["ZTest Chrome Window"] and (.windows | length == 1) and .windows[0].class == "ChangedChrome" and .windows[0].initialClass == "ZTestChromeWM" and .windows[0].workspace == 2' <<<"$RUNNING_JSON" >/dev/null
jq -e '.[] | select(.desktopId == "zteststeam.desktop") | .running == false and .observedClasses == [] and .observedTitles == [] and .windows == []' <<<"$RUNNING_JSON" >/dev/null
if "$GEN" --running >/dev/null 2>&1; then
  echo "expected --running without --discover to fail" >&2
  exit 1
fi
if MOCK_HYPRCTL_FAIL=1 disc_run --discover "ztestchrome" --running >/dev/null 2>&1; then
  echo "expected --discover --running to fail when hyprctl fails" >&2
  exit 1
fi

: >"$MOCK_HYPRCTL_LOG"
MOCK_CLIENTS='[{"address":"0xaaa","class":"alias.One","title":"x","workspace":{"id":1,"name":"1"}}]' "$LAUNCH" --enforce-worker --worker-class "" --worker-class-aliases '["alias.One"]' --worker-initial-class "" --worker-title "" --worker-title-aliases '[]' --worker-workspace 6 --worker-timeout 1 --worker-existing ""
grep -Fq -- 'dispatch movetoworkspacesilent 6,address:0xaaa' "$MOCK_HYPRCTL_LOG"
: >"$MOCK_HYPRCTL_LOG"
MOCK_CLIENTS='[{"address":"0xbbb","class":"Changed","initialClass":"initial.Class","title":"x","workspace":{"id":1,"name":"1"}}]' "$LAUNCH" --enforce-worker --worker-class "" --worker-class-aliases '[]' --worker-initial-class "initial.Class" --worker-title "" --worker-title-aliases '[]' --worker-workspace 7 --worker-timeout 1 --worker-existing ""
grep -Fq -- 'dispatch movetoworkspacesilent 7,address:0xbbb' "$MOCK_HYPRCTL_LOG"

echo "23) Test templates, preview/dry-run and export/import"
for tpl in work gaming minimal; do
  TPL_CFG="$TMP/template-$tpl.json"
  "$GEN" --init "$TPL_CFG" --template "$tpl" >/dev/null
  jq -e . "$TPL_CFG" >/dev/null
  jq -e '(.apps | length) > 0 and ([.apps[].workspace] == [range(1; (.apps | length) + 1)])' "$TPL_CFG" >/dev/null
  TPL_RULES="$("$GEN" --config "$TPL_CFG")"
  printf '%s\n' "$TPL_RULES" >"$TMP/template-$tpl.lua"
  luac -p "$TMP/template-$tpl.lua"
done
jq -e '(.apps | length) == 3 and .apps[0].name == "Google Chrome" and .apps[2].workspace == 3 and .icon == "󰈙"' "$TMP/template-work.json" >/dev/null
jq -e '(.apps | length) == 4 and .apps[0].name == "Steam" and .apps[3].workspace == 4 and .icon == "󰊗"' "$TMP/template-gaming.json" >/dev/null
jq -e '(.apps | length) == 2 and .notify == false and .apps[1].workspace == 2 and .icon == "󰕰"' "$TMP/template-minimal.json" >/dev/null
jq -e '.icon == "󰕰"' "$ROOT/examples/workspace-launcher.json" >/dev/null
grep -Fq 'return root.configIcon !== "" ? root.configIcon : "󰕰"' "$ROOT/BarWidget.qml"
grep -Fq 'icon: "󰕰"' "$ROOT/BarWidget.qml"
cp "$TMP/template-minimal.json" "$TMP/template-minimal-before.json"
if "$GEN" --init "$TMP/template-minimal.json" --template gaming >/dev/null 2>&1; then
  echo "expected --template to refuse overwriting without --force" >&2
  exit 1
fi
cmp -s "$TMP/template-minimal.json" "$TMP/template-minimal-before.json"
"$GEN" --init "$TMP/template-minimal.json" --template gaming --force >/dev/null
jq -e '(.apps | length) == 4' "$TMP/template-minimal.json" >/dev/null
test "$(find "$TMP" -maxdepth 1 -name 'template-minimal.json.bak.*' | wc -l)" -eq 1
TPL_BACKUP="$(find "$TMP" -maxdepth 1 -name 'template-minimal.json.bak.*' | head -n 1)"
cmp -s "$TPL_BACKUP" "$TMP/template-minimal-before.json"
if "$GEN" --init "$TMP/never-template.json" --template does-not-exist >/dev/null 2>&1; then
  echo "expected unknown --template to fail" >&2
  exit 1
fi
test ! -e "$TMP/never-template.json"
if "$GEN" --template work >/dev/null 2>&1; then
  echo "expected --template without --init to fail" >&2
  exit 1
fi
if "$GEN" --init "$TMP/never-template.json" --template work --apps "x" >/dev/null 2>&1; then
  echo "expected --template with --apps to fail" >&2
  exit 1
fi
if "$GEN" --init "$TMP/never-template.json" --template work --from-json >/dev/null 2>&1 <<<'{}'; then
  echo "expected --template with --from-json to fail" >&2
  exit 1
fi
test ! -e "$TMP/never-template.json"

cat >"$TMP/preview.json" <<'EOF'
{
  "notify": false,
  "apps": [
    { "name": "Preview App", "command": ["/bin/true"], "class": "preview.App", "workspace": 2 }
  ]
}
EOF
"$GEN" --config "$TMP/preview.json" --preview >"$TMP/preview.lua"
grep -Fq 'o.window({ class = "^preview\\.App$" }, { workspace = "2 silent" })' "$TMP/preview.lua"
luac -p "$TMP/preview.lua"
PREVIEW_DIR="$TMP/preview-dir"
mkdir -p "$PREVIEW_DIR"
printf '%s\n' '-- existing rules' >"$PREVIEW_DIR/workspace-launcher.lua"
cp "$PREVIEW_DIR/workspace-launcher.lua" "$TMP/preview-rules-before.lua"
"$GEN" --config "$TMP/preview.json" --write "$PREVIEW_DIR/workspace-launcher.lua" --preview >"$TMP/preview-write.lua"
cmp -s "$TMP/preview.lua" "$TMP/preview-write.lua"
cmp -s "$PREVIEW_DIR/workspace-launcher.lua" "$TMP/preview-rules-before.lua"
test "$(find "$PREVIEW_DIR" -maxdepth 1 -name '*.bak.*' | wc -l)" -eq 0
"$GEN" --config "$TMP/preview.json" --write "$PREVIEW_DIR/new-rules.lua" --dry-run >"$TMP/dry-run.lua"
cmp -s "$TMP/preview.lua" "$TMP/dry-run.lua"
test ! -e "$PREVIEW_DIR/new-rules.lua"
if "$GEN" --config "$TMP/preview.json" --preview --init "$TMP/preview-never.json" >/dev/null 2>&1; then
  echo "expected --preview with --init to fail" >&2
  exit 1
fi
if "$GEN" --config "$TMP/preview.json" --preview --discover "chrome" >/dev/null 2>&1; then
  echo "expected --preview with --discover to fail" >&2
  exit 1
fi
test ! -e "$TMP/preview-never.json"

cat >"$TMP/export-source.json" <<'EOF'
{
  "icon": "root.icon",
  "notify": false,
  "launchGraceSeconds": 15,
  "keybind": "SUPER + SHIFT + W",
  "defaultProfile": "Work",
  "profiles": [
    {
      "name": "Work",
      "icon": "work.icon",
      "apps": [
        {
          "name": "Work One",
          "command": ["/bin/true"],
          "class": "work.One",
          "classAliases": ["work.Alt"],
          "workspace": 1
        },
        {
          "name": "Work Two",
          "command": ["/bin/true"],
          "class": "work.Two",
          "initialClass": "work.Init",
          "workspace": 2
        }
      ]
    },
    {
      "name": "Play",
      "apps": [
        {
          "name": "Play One",
          "command": ["/bin/true"],
          "class": "play.One",
          "workspace": 5
        }
      ]
    }
  ]
}
EOF
EXPORT_ALL="$("$GEN" --config "$TMP/export-source.json" --export)"
jq -e '(.profiles | length) == 2 and .defaultProfile == "Work"' <<<"$EXPORT_ALL" >/dev/null
EXPORT_WORK="$("$GEN" --config "$TMP/export-source.json" --export Work)"
jq -e '.icon == "work.icon" and .notify == false and .launchGraceSeconds == 15 and .keybind == "SUPER + SHIFT + W" and (has("profiles") | not) and (has("defaultProfile") | not) and (.apps | length) == 2 and .apps[0].classAliases == ["work.Alt"] and .apps[1].initialClass == "work.Init"' <<<"$EXPORT_WORK" >/dev/null
EXPORT_PLAY="$("$GEN" --config "$TMP/export-source.json" --export Play)"
jq -e '.icon == "root.icon" and (.apps | length) == 1 and .apps[0].name == "Play One" and .apps[0].workspace == 5' <<<"$EXPORT_PLAY" >/dev/null
if "$GEN" --config "$TMP/export-source.json" --export Missing >/dev/null 2>&1; then
  echo "expected --export of unknown profile to fail" >&2
  exit 1
fi
printf '%s\n' "$EXPORT_WORK" >"$TMP/export-work.json"
printf '%s\n' "$EXPORT_PLAY" >"$TMP/export-play.json"
EXPORTED_RULES="$("$GEN" --config "$TMP/export-work.json")"
grep -Fq 'o.window({ class = "^(work\\.One|work\\.Alt)$" }, { workspace = "1 silent" })' <<<"$EXPORTED_RULES"
grep -Fq 'o.window({ class = "^(work\\.Two|work\\.Init)$" }, { workspace = "2 silent" })' <<<"$EXPORTED_RULES"
printf '%s\n' "$EXPORTED_RULES" >"$TMP/export-work.lua"
luac -p "$TMP/export-work.lua"

IMPORT_DEST="$TMP/import-dest.json"
printf '%s\n' '{"notify":true,"apps":[{"name":"Old App","command":["/bin/true"],"class":"old.App","workspace":1}]}' >"$IMPORT_DEST"
cp "$IMPORT_DEST" "$TMP/import-old.json"
"$GEN" --config "$IMPORT_DEST" --import "$TMP/export-work.json" >/dev/null
jq -e '.icon == "work.icon" and (.apps | length) == 2 and .apps[0].name == "Work One"' "$IMPORT_DEST" >/dev/null
test "$(find "$TMP" -maxdepth 1 -name 'import-dest.json.bak.*' | wc -l)" -eq 1
IMPORT_BACKUP="$(find "$TMP" -maxdepth 1 -name 'import-dest.json.bak.*' | head -n 1)"
cmp -s "$IMPORT_BACKUP" "$TMP/import-old.json"
"$GEN" --config "$TMP/import-profiles.json" --import "$TMP/export-source.json" >/dev/null
jq -e '(.profiles | length) == 2 and .defaultProfile == "Work"' "$TMP/import-profiles.json" >/dev/null
printf '%s\n' "$EXPORT_PLAY" | "$GEN" --config "$TMP/import-stdin.json" --import - >/dev/null
jq -e '.apps[0].name == "Play One"' "$TMP/import-stdin.json" >/dev/null
XDG_CONFIG_HOME="$TMP/import-default-cfg" "$GEN" --import "$TMP/export-work.json" >/dev/null
test -f "$TMP/import-default-cfg/omarchy/workspace-launcher.json"
jq -e '.apps[0].name == "Work One"' "$TMP/import-default-cfg/omarchy/workspace-launcher.json" >/dev/null

cp "$IMPORT_DEST" "$TMP/import-preserve.json"
printf '{"apps": [' >"$TMP/import-invalid.json"
IMPORT_BAK_COUNT="$(find "$TMP" -maxdepth 1 -name 'import-dest.json.bak.*' | wc -l)"
if "$GEN" --config "$IMPORT_DEST" --import "$TMP/import-invalid.json" >/dev/null 2>&1; then
  echo "expected --import of invalid JSON to fail" >&2
  exit 1
fi
cmp -s "$IMPORT_DEST" "$TMP/import-preserve.json"
test "$(find "$TMP" -maxdepth 1 -name 'import-dest.json.bak.*' | wc -l)" -eq "$IMPORT_BAK_COUNT"
cat >"$TMP/import-bad-schema.json" <<'EOF'
{
  "notify": false,
  "apps": [
    { "name": "Duplicate One", "command": ["/bin/true"], "class": "dup.App", "workspace": 1 },
    { "name": "Duplicate Two", "command": ["/bin/true"], "class": "dup.App", "workspace": 1 }
  ]
}
EOF
if "$GEN" --config "$IMPORT_DEST" --import "$TMP/import-bad-schema.json" >/dev/null 2>&1; then
  echo "expected --import of invalid schema to fail" >&2
  exit 1
fi
cmp -s "$IMPORT_DEST" "$TMP/import-preserve.json"
test "$(find "$TMP" -maxdepth 1 -name 'import-dest.json.bak.*' | wc -l)" -eq "$IMPORT_BAK_COUNT"
if "$GEN" --config "$TMP/import-never.json" --import "$TMP/no-such-import.json" >/dev/null 2>&1; then
  echo "expected --import of missing file to fail" >&2
  exit 1
fi
test ! -e "$TMP/import-never.json"
if "$GEN" --config "$IMPORT_DEST" --import "$TMP/export-work.json" --preview >/dev/null 2>&1; then
  echo "expected --import with --preview to fail" >&2
  exit 1
fi
if "$GEN" --config "$TMP/export-source.json" --export Work --write "$TMP/export-never.lua" >/dev/null 2>&1; then
  echo "expected --export with --write to fail" >&2
  exit 1
fi
test ! -e "$TMP/export-never.lua"

echo "24) Test versioning policy, manifest/changelog consistency and release metadata"
MANIFEST_VERSION="$(jq -r '.version' "$ROOT/manifest.json")"
[[ "$MANIFEST_VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]
grep -Fq '## [Unreleased]' "$ROOT/CHANGELOG.md"
UNRELEASED_LINE="$(grep -nF -m1 '## [Unreleased]' "$ROOT/CHANGELOG.md" | cut -d: -f1)"
RELEASE_PATTERN="^## \\[${MANIFEST_VERSION}\\] - [0-9]{4}-[0-9]{2}-[0-9]{2}$"
RELEASE_LINE="$(grep -nE -m1 "$RELEASE_PATTERN" "$ROOT/CHANGELOG.md" | cut -d: -f1)"
test -n "$UNRELEASED_LINE"
test -n "$RELEASE_LINE"
test "$UNRELEASED_LINE" -lt "$RELEASE_LINE"
FIRST_RELEASE="$(grep -E '^## \[[0-9]+\.[0-9]+\.[0-9]+\] - [0-9]{4}-[0-9]{2}-[0-9]{2}$' "$ROOT/CHANGELOG.md" | head -n1)"
test "$FIRST_RELEASE" = "$(grep -E "$RELEASE_PATTERN" "$ROOT/CHANGELOG.md" | head -n1)"
test "$(grep -cE '^## \[[0-9]+\.[0-9]+\.[0-9]+\] - [0-9]{4}-[0-9]{2}-[0-9]{2}$' "$ROOT/CHANGELOG.md")" -ge 2
for CHANGELOG_SECTION in Added Changed Fixed; do
  grep -Fq "### $CHANGELOG_SECTION" "$ROOT/CHANGELOG.md"
done
grep -Fq -- '- [x] 6. Versioning, changelog and releases' "$ROOT/CHANGELOG.md"
grep -Fq "[Unreleased]:" "$ROOT/CHANGELOG.md"
grep -Fq "[$MANIFEST_VERSION]:" "$ROOT/CHANGELOG.md"
grep -Fq '## Versioning and releases' "$ROOT/README.md"
grep -Fq 'Semantic Versioning' "$ROOT/README.md"
grep -Fq 'vX.Y.Z' "$ROOT/README.md"

echo "25) Test Spanish localization and script language detection"
cat >"$TMP/es-lang.json" <<'EOF'
{"notify": true, "apps": [{"name": "App Español", "command": ["/bin/true"], "workspace": 1}]}
EOF
rm -rf "$XDG_STATE_HOME/omarchy-workspace-launcher"
: >"$MOCK_NOTIFY_LOG"
"$LAUNCH" --config "$TMP/es-lang.json" --lang es >/dev/null
grep -Fq -- "Lanzando: App Español" "$MOCK_NOTIFY_LOG"
ES_CONFIG="$TMP/es-config"
mkdir -p "$ES_CONFIG/omarchy"
printf 'es-ES\n' >"$ES_CONFIG/omarchy/language"
rm -rf "$XDG_STATE_HOME/omarchy-workspace-launcher"
: >"$MOCK_NOTIFY_LOG"
XDG_CONFIG_HOME="$ES_CONFIG" "$LAUNCH" --config "$TMP/es-lang.json" >/dev/null
grep -Fq -- "Lanzando: App Español" "$MOCK_NOTIFY_LOG"
ENV_CONFIG="$TMP/es-env-config"
mkdir -p "$ENV_CONFIG"
rm -rf "$XDG_STATE_HOME/omarchy-workspace-launcher"
: >"$MOCK_NOTIFY_LOG"
XDG_CONFIG_HOME="$ENV_CONFIG" LC_ALL=es_ES.UTF-8 LANG=es_ES.UTF-8 "$LAUNCH" --config "$TMP/es-lang.json" >/dev/null
grep -Fq -- "Lanzando: App Español" "$MOCK_NOTIFY_LOG"
rm -rf "$XDG_STATE_HOME/omarchy-workspace-launcher"
: >"$MOCK_NOTIFY_LOG"
if "$LAUNCH" --config "$TMP/no-existe-es.json" --lang es >/dev/null 2>&1; then
  echo "expected missing config with --lang es to fail" >&2
  exit 1
fi
grep -Fq -- "Archivo de configuración no encontrado" "$MOCK_NOTIFY_LOG"
if "$LAUNCH" --config "$TMP/es-lang.json" --dry-run --lang fr >/dev/null 2>&1; then
  echo "expected unsupported --lang fr to fail" >&2
  exit 1
fi

echo "26) Test popup actions backend: --force relaunch, status warnings, --update-app and --remove-app"
cat >"$TMP/force.json" <<'EOF'
{"notify": false, "launchGraceSeconds": 60, "apps": [
  {"name": "Force App", "command": ["/bin/true"], "class": "force.App", "workspace": 1}
]}
EOF
rm -rf "$XDG_STATE_HOME/omarchy-workspace-launcher"
F_OPEN="$(MOCK_CLIENTS='[{"class":"force.App"}]' "$LAUNCH" --config "$TMP/force.json" --dry-run --lang en)"
jq -e '.plan[0].reason == "already_open" and (.launched | length) == 0' <<<"$F_OPEN" >/dev/null
F_FORCE="$(MOCK_CLIENTS='[{"class":"force.App"}]' "$LAUNCH" --config "$TMP/force.json" --app "Force App" --force --dry-run --lang en)"
jq -e '.plan[0].action == "launch" and .launched == ["Force App"]' <<<"$F_FORCE" >/dev/null
: >"$MOCK_NOTIFY_LOG"
"$LAUNCH" --config "$TMP/force.json" --lang en >/dev/null
F_GRACE="$(MOCK_CLIENTS='[]' "$LAUNCH" --config "$TMP/force.json" --app "Force App" --dry-run --lang en)"
jq -e '.plan[0].reason == "already_launching"' <<<"$F_GRACE" >/dev/null
F_GRACE_FORCE="$(MOCK_CLIENTS='[]' "$LAUNCH" --config "$TMP/force.json" --app "Force App" --force --dry-run --lang en)"
jq -e '.plan[0].action == "launch"' <<<"$F_GRACE_FORCE" >/dev/null
rm -rf "$XDG_STATE_HOME/omarchy-workspace-launcher"

cat >"$TMP/warn.json" <<'EOF'
{"notify": false, "apps": [
  {"name": "Has Class", "command": ["/bin/true"], "class": "warn.Has", "workspace": 1},
  {"name": "No Class", "command": ["/bin/true"], "process": "bash", "workspace": 2},
  {"name": "Missing Bin", "command": ["/nonexistent/warn-missing"], "class": "warn.Missing", "workspace": 3}
]}
EOF
WARN_STATUS="$(MOCK_CLIENTS='[{"class":"warn.Has"}]' "$LAUNCH" --config "$TMP/warn.json" --status --lang en)"
jq -e '.[] | select(.name == "Has Class") | .status == "open" and .classKnown == true and .executableMissing == false and (.warnings | length) == 0' <<<"$WARN_STATUS" >/dev/null
jq -e '.[] | select(.name == "No Class") | .classKnown == false and (.warnings | index("unknown_class") != null)' <<<"$WARN_STATUS" >/dev/null
jq -e '.[] | select(.name == "Missing Bin") | .status == "missing" and .executableMissing == true and (.warnings | index("missing_executable") != null)' <<<"$WARN_STATUS" >/dev/null

cat >"$TMP/mutate.json" <<'EOF'
{
  "notify": false,
  "keybind": "SUPER + SHIFT + W",
  "apps": [
    { "name": "Mutate One", "command": ["/bin/true"], "class": "mutate.One", "workspace": 1, "process": "mutone" },
    { "name": "Mutate Two", "command": ["/bin/true"], "class": "mutate.Two", "workspace": 2 }
  ]
}
EOF
cp "$TMP/mutate.json" "$TMP/mutate-before.json"
printf '%s\n' '{"name":"Mutate One Edited","workspace":3,"class":"mutate.OneNew"}' | "$GEN" --config "$TMP/mutate.json" --update-app 1 >/dev/null
jq -e '.keybind == "SUPER + SHIFT + W" and .apps[0].name == "Mutate One Edited" and .apps[0].workspace == 3 and .apps[0].class == "mutate.OneNew" and .apps[0].process == "mutone" and (.apps | length) == 2' "$TMP/mutate.json" >/dev/null
test "$(find "$TMP" -maxdepth 1 -name 'mutate.json.bak.*' | wc -l)" -eq 1
cmp -s "$(find "$TMP" -maxdepth 1 -name 'mutate.json.bak.*' | head -n1)" "$TMP/mutate-before.json"
"$GEN" --config "$TMP/mutate.json" | grep -Fq 'o.window({ class = "^mutate\\.OneNew$" }, { workspace = "3 silent" })'

cp "$TMP/mutate.json" "$TMP/mutate-invalid-before.json"
BAK_BEFORE="$(find "$TMP" -maxdepth 1 -name 'mutate.json.bak.*' | wc -l)"
for BAD_PATCH in '{"workspace":0}' '{"unknown":1}' '{"name":""}'; do
  if printf '%s\n' "$BAD_PATCH" | "$GEN" --config "$TMP/mutate.json" --update-app 1 >/dev/null 2>&1; then
    echo "expected --update-app with invalid patch to fail: $BAD_PATCH" >&2
    exit 1
  fi
done
cmp -s "$TMP/mutate.json" "$TMP/mutate-invalid-before.json"
test "$(find "$TMP" -maxdepth 1 -name 'mutate.json.bak.*' | wc -l)" -eq "$BAK_BEFORE"
if printf '%s' '{"apps": [' | "$GEN" --config "$TMP/mutate.json" --update-app 1 >/dev/null 2>&1; then
  echo "expected --update-app with malformed JSON to fail" >&2
  exit 1
fi
cmp -s "$TMP/mutate.json" "$TMP/mutate-invalid-before.json"
if printf '%s\n' '{"workspace":1}' | "$GEN" --config "$TMP/mutate.json" --update-app 99 >/dev/null 2>&1; then
  echo "expected --update-app out of range to fail" >&2
  exit 1
fi
cmp -s "$TMP/mutate.json" "$TMP/mutate-invalid-before.json"
if printf '%s\n' '{}' | "$GEN" --config "$TMP/mutate.json" --update-app 1 --write "$TMP/mutate-never.lua" >/dev/null 2>&1; then
  echo "expected --update-app with --write to fail" >&2
  exit 1
fi
test ! -e "$TMP/mutate-never.lua"
if printf '%s\n' '{}' | "$GEN" --config "$TMP/mutate.json" --update-app 1 --remove-app 1 >/dev/null 2>&1; then
  echo "expected --update-app with --remove-app to fail" >&2
  exit 1
fi
if "$GEN" --config "$TMP/mutate.json" --remove-app 1 --discover >/dev/null 2>&1; then
  echo "expected --remove-app with --discover to fail" >&2
  exit 1
fi
if "$GEN" --config "$TMP/mutate.json" --remove-app 1 --doctor >/dev/null 2>&1; then
  echo "expected --remove-app with --doctor to fail" >&2
  exit 1
fi

cat >"$TMP/mutate-profiles.json" <<'EOF'
{
  "notify": false,
  "defaultProfile": "Work",
  "profiles": [
    { "name": "Work", "apps": [
      { "name": "Work App", "command": ["/bin/true"], "class": "work.App", "workspace": 1 },
      { "name": "Shared", "command": ["/bin/true"], "class": "shared.App", "workspace": 2 }
    ]},
    { "name": "Play", "apps": [
      { "name": "Play App", "command": ["/bin/true"], "class": "play.App", "workspace": 3 }
    ]}
  ]
}
EOF
printf '%s\n' '{"workspace":4}' | "$GEN" --config "$TMP/mutate-profiles.json" --profile Work --update-app 2 >/dev/null
jq -e '.profiles[0].apps[1].workspace == 4 and .profiles[1].apps[0].workspace == 3' "$TMP/mutate-profiles.json" >/dev/null
"$GEN" --config "$TMP/mutate-profiles.json" --profile Play --remove-app 1 >/dev/null
jq -e '(.profiles[1].apps | length) == 0 and (.profiles[0].apps | length) == 2' "$TMP/mutate-profiles.json" >/dev/null
if printf '%s\n' '{"workspace":5}' | "$GEN" --config "$TMP/mutate-profiles.json" --profile Nope --update-app 1 >/dev/null 2>&1; then
  echo "expected --update-app with unknown profile to fail" >&2
  exit 1
fi

cat >"$TMP/mutate-single.json" <<'EOF'
{"notify": false, "apps": [{"name": "Solo", "command": ["/bin/true"], "class": "solo.App", "workspace": 1}]}
EOF
if "$GEN" --config "$TMP/mutate-single.json" --remove-app 1 >/dev/null 2>&1; then
  echo "expected --remove-app of last app to fail" >&2
  exit 1
fi
jq -e '(.apps | length) == 1' "$TMP/mutate-single.json" >/dev/null
test "$(find "$TMP" -maxdepth 1 -name 'mutate-single.json.bak.*' | wc -l)" -eq 0

grep -Fq 'function relaunchApp(name)' "$ROOT/BarWidget.qml"
grep -Fq '"--force"' "$ROOT/BarWidget.qml"
grep -Fq 'function refreshStatusManual()' "$ROOT/BarWidget.qml"
grep -Fq 'function openEditApp(index)' "$ROOT/BarWidget.qml"
grep -Fq 'function startUpdateApp()' "$ROOT/BarWidget.qml"
grep -Fq 'function requestRemoveApp(index)' "$ROOT/BarWidget.qml"
grep -Fq 'function confirmRemoveApp()' "$ROOT/BarWidget.qml"
grep -Fq '"--update-app"' "$ROOT/BarWidget.qml"
grep -Fq '"--remove-app"' "$ROOT/BarWidget.qml"
grep -Fq 'function warningsFor(name)' "$ROOT/BarWidget.qml"
grep -Fq 'function warningLabelFor(name)' "$ROOT/BarWidget.qml"
grep -Fq 'popup.action.edit' "$ROOT/BarWidget.qml"
grep -Fq 'popup.action.relaunch' "$ROOT/BarWidget.qml"
grep -Fq 'popup.action.remove' "$ROOT/BarWidget.qml"
grep -Fq 'popup.refresh' "$ROOT/BarWidget.qml"
grep -Fq 'popup.warning.missingExecutable' "$ROOT/BarWidget.qml"
grep -Fq 'popup.warning.unknownClass' "$ROOT/BarWidget.qml"
grep -Fq 'mutationProcess' "$ROOT/BarWidget.qml"

echo "27) Test config schema versioning and migration (configVersion, --migrate)"
MIG_CFG="$TMP/migrate-cfg"
mkdir -p "$MIG_CFG/omarchy"
cat >"$MIG_CFG/omarchy/workspace-launcher.json" <<'EOF'
{
  "notify": false,
  "apps": [
    { "name": "Migrate App", "command": ["/bin/true"], "class": "migrate.App", "workspace": 1 }
  ]
}
EOF
cp "$MIG_CFG/omarchy/workspace-launcher.json" "$TMP/migrate-before.json"
XDG_CONFIG_HOME="$MIG_CFG" "$GEN" --migrate >/dev/null
jq -e '.configVersion == 1 and .notify == false and (.apps | length) == 1 and .apps[0].class == "migrate.App"' "$MIG_CFG/omarchy/workspace-launcher.json" >/dev/null
test "$(find "$MIG_CFG/omarchy" -maxdepth 1 -name 'workspace-launcher.json.bak.*' | wc -l)" -eq 1
jq -e 'del(.configVersion)' "$MIG_CFG/omarchy/workspace-launcher.json" >"$TMP/migrate-after-minus.json"
jq -S . "$TMP/migrate-before.json" >"$TMP/migrate-before-norm.json"
jq -S . "$TMP/migrate-after-minus.json" >"$TMP/migrate-after-norm.json"
cmp -s "$TMP/migrate-before-norm.json" "$TMP/migrate-after-norm.json"
BAK_BEFORE="$(find "$MIG_CFG/omarchy" -maxdepth 1 -name 'workspace-launcher.json.bak.*' | wc -l)"
XDG_CONFIG_HOME="$MIG_CFG" "$GEN" --migrate >/dev/null
test "$(find "$MIG_CFG/omarchy" -maxdepth 1 -name 'workspace-launcher.json.bak.*' | wc -l)" -eq "$BAK_BEFORE"

cat >"$TMP/migrate-newer.json" <<'EOF'
{"notify": false, "configVersion": 2, "apps": [{"name":"A","command":["/bin/true"],"class":"a.Class","workspace":1}]}
EOF
cp "$TMP/migrate-newer.json" "$TMP/migrate-newer-before.json"
if "$GEN" --config "$TMP/migrate-newer.json" --migrate >/dev/null 2>&1; then
  echo "expected --migrate of newer configVersion to fail" >&2
  exit 1
fi
cmp -s "$TMP/migrate-newer.json" "$TMP/migrate-newer-before.json"
test "$(find "$TMP" -maxdepth 1 -name 'migrate-newer.json.bak.*' | wc -l)" -eq 0

for BAD in '"abc"' '0' '-1' 'true' '1.5'; do
  printf '{"notify": false, "configVersion": %s, "apps": [{"name":"A","command":["/bin/true"],"class":"a.Class","workspace":1}]}\n' "$BAD" >"$TMP/migrate-bad.json"
  if "$GEN" --config "$TMP/migrate-bad.json" --migrate >/dev/null 2>&1; then
    echo "expected --migrate of invalid configVersion $BAD to fail" >&2
    exit 1
  fi
done

cat >"$TMP/migrate-doc-warn.json" <<'EOF'
{"notify": false, "apps": [{"name":"A","command":["/bin/true"],"class":"a.Class","workspace":1}]}
EOF
MIG_DOC_WARN="$(XDG_CONFIG_HOME="$MIG_CFG" "$GEN" --config "$TMP/migrate-doc-warn.json" --doctor --json)"
jq -e '.ok == true and (.checks[] | select(.name == "schema:configVersion" and .status == "warning"))' <<<"$MIG_DOC_WARN" >/dev/null
if MIG_DOC_NEW="$(XDG_CONFIG_HOME="$MIG_CFG" "$GEN" --config "$TMP/migrate-newer.json" --doctor --json 2>/dev/null)"; then
  echo "expected --doctor of newer configVersion to fail" >&2
  exit 1
fi
jq -e '.ok == false and (.checks[] | select(.name == "schema:configVersion" and .status == "error"))' <<<"$MIG_DOC_NEW" >/dev/null

if "$LAUNCH" --config "$TMP/migrate-newer.json" --dry-run --lang en >/dev/null 2>&1; then
  echo "expected launch-setup to fail for newer configVersion" >&2
  exit 1
fi

if "$GEN" --config "$TMP/migrate-import.json" --import "$TMP/migrate-newer.json" >/dev/null 2>&1; then
  echo "expected --import of newer configVersion to fail" >&2
  exit 1
fi
test ! -e "$TMP/migrate-import.json"

if "$GEN" --config "$MIG_CFG/omarchy/workspace-launcher.json" --migrate --write "$TMP/migrate-never.lua" >/dev/null 2>&1; then
  echo "expected --migrate with --write to fail" >&2
  exit 1
fi
test ! -e "$TMP/migrate-never.lua"
if "$GEN" --config "$MIG_CFG/omarchy/workspace-launcher.json" --migrate --doctor >/dev/null 2>&1; then
  echo "expected --migrate with --doctor to fail" >&2
  exit 1
fi
if "$GEN" --config "$MIG_CFG/omarchy/workspace-launcher.json" --migrate --update-app 1 >/dev/null 2>&1; then
  echo "expected --migrate with --update-app to fail" >&2
  exit 1
fi

echo "28) Test troubleshooting documentation anchors"
grep -Fq '## Troubleshooting' "$ROOT/README.md"
grep -Fq 'hyprctl configerrors' "$ROOT/README.md"
grep -Fq 'StartupWMClass' "$ROOT/README.md"
grep -Fq 'hyprctl clients -j' "$ROOT/README.md"
grep -Fq -- '--discover --running' "$ROOT/README.md"
grep -Fq '"$GEN" --doctor' "$ROOT/README.md"
grep -Fq '"configVersion": 1' "$ROOT/README.md"
grep -Fq '"classAliases":' "$ROOT/README.md"
grep -Fq '"keybind": "SUPER + SHIFT + W"' "$ROOT/README.md"
grep -Fq '"profiles": [' "$ROOT/README.md"
grep -Fq 'enforceWorkspace' "$ROOT/README.md"

echo "29) Test declarative widget settings (manifest defaults/schema, overrides)"
jq -e '.barWidget.defaults | type == "object"' "$ROOT/manifest.json" >/dev/null
jq -e '.barWidget.schema | type == "array" and length == 14' "$ROOT/manifest.json" >/dev/null
jq -e '(.barWidget.defaults | keys | length) == 14' "$ROOT/manifest.json" >/dev/null
for SETTING_KEY in configPath icon tooltip notify launchGraceSeconds keybind defaultProfile apps badge alertHighlight reminder reminderAfterHour reminderRepeatMinutes edgeGesture; do
  jq -e --arg key "$SETTING_KEY" '.barWidget.defaults | has($key)' "$ROOT/manifest.json" >/dev/null
  jq -e --arg key "$SETTING_KEY" '[.barWidget.schema[] | select(.key == $key)] | length == 1' "$ROOT/manifest.json" >/dev/null
  jq -e --arg key "$SETTING_KEY" '
    .barWidget as $bw
    | ($bw.schema[] | select(.key == $key)) as $field
    | ($bw.defaults[$key] == $field.defaultValue)
      and ($field.label | type == "string" and length > 0)
      and ($field.description | type == "string" and length > 0)
  ' "$ROOT/manifest.json" >/dev/null
  grep -Fq "root.setting(\"$SETTING_KEY\"" "$ROOT/BarWidget.qml"
done
jq -e '.barWidget.schema | all(.[]; (.type == "string" or .type == "boolean" or .type == "integer" or .type == "enum" or .type == "path") and (.key | type == "string" and length > 0))' "$ROOT/manifest.json" >/dev/null
jq -e '.barWidget.defaults.notify == true and .barWidget.defaults.launchGraceSeconds == 20' "$ROOT/manifest.json" >/dev/null
jq -e '.barWidget.schema[] | select(.key == "notify") | .type == "boolean"' "$ROOT/manifest.json" >/dev/null
jq -e '.barWidget.schema[] | select(.key == "launchGraceSeconds") | .type == "integer" and .min == 0 and .max == 300 and .step == 1' "$ROOT/manifest.json" >/dev/null
jq -e '.barWidget.schema[] | select(.key == "configPath") | .type == "path"' "$ROOT/manifest.json" >/dev/null
jq -e '.barWidget.schema[] | select(.key == "apps") | .type == "string"' "$ROOT/manifest.json" >/dev/null
grep -Fq 'function settingOverrideArgs()' "$ROOT/BarWidget.qml"
grep -Fq '"--notify"' "$ROOT/BarWidget.qml"
grep -Fq '"--no-notify"' "$ROOT/BarWidget.qml"
grep -Fq '"--launch-grace"' "$ROOT/BarWidget.qml"
grep -Fq '"--bind"' "$ROOT/BarWidget.qml"
grep -Fq '"--apps-json"' "$ROOT/BarWidget.qml"
grep -Fq 'root.defaultProfileSetting' "$ROOT/BarWidget.qml"
grep -Fq 'root.appsOverrideActive' "$ROOT/BarWidget.qml"
grep -Fq 'enabled: !root.appsOverrideActive && appActions.revealed' "$ROOT/BarWidget.qml"

FUTURE_CFG="$TMP/future-settings.json"
cat >"$FUTURE_CFG" <<'EOF'
{
  "notify": false,
  "launchGraceSeconds": 60,
  "apps": [
    { "name": "Config App", "command": ["/bin/true"], "class": "config.App", "workspace": 1 }
  ]
}
EOF
rm -rf "$XDG_STATE_HOME/omarchy-workspace-launcher"
: >"$MOCK_NOTIFY_LOG"
"$LAUNCH" --config "$FUTURE_CFG" --app "Config App" --notify --lang en >/dev/null
grep -Fq -- "Launching: Config App" "$MOCK_NOTIFY_LOG"

FUTURE_NOTIFY_CFG="$TMP/future-notify.json"
cat >"$FUTURE_NOTIFY_CFG" <<'EOF'
{
  "notify": true,
  "launchGraceSeconds": 60,
  "apps": [
    { "name": "Notify App", "command": ["/bin/true"], "class": "notify.App", "workspace": 1 }
  ]
}
EOF
rm -rf "$XDG_STATE_HOME/omarchy-workspace-launcher"
: >"$MOCK_NOTIFY_LOG"
"$LAUNCH" --config "$FUTURE_NOTIFY_CFG" --app "Notify App" --no-notify --lang en >/dev/null
test ! -s "$MOCK_NOTIFY_LOG"
rm -rf "$XDG_STATE_HOME/omarchy-workspace-launcher"
"$LAUNCH" --config "$FUTURE_NOTIFY_CFG" --app "Notify App" --lang en >/dev/null
grep -Fq -- "Launching: Notify App" "$MOCK_NOTIFY_LOG"
: >"$MOCK_NOTIFY_LOG"
"$LAUNCH" --config "$FUTURE_NOTIFY_CFG" --app "Notify App" --lang en >/dev/null
grep -Fq -- "Already launching: Notify App" "$MOCK_NOTIFY_LOG"
: >"$MOCK_NOTIFY_LOG"
"$LAUNCH" --config "$FUTURE_NOTIFY_CFG" --app "Notify App" --launch-grace 0 --lang en >/dev/null
grep -Fq -- "Launching: Notify App" "$MOCK_NOTIFY_LOG"
if "$LAUNCH" --config "$FUTURE_NOTIFY_CFG" --dry-run --launch-grace -1 >/dev/null 2>&1; then
  echo "expected negative --launch-grace to be rejected" >&2
  exit 1
fi
if "$LAUNCH" --config "$FUTURE_NOTIFY_CFG" --dry-run --launch-grace nope >/dev/null 2>&1; then
  echo "expected non-numeric --launch-grace to be rejected" >&2
  exit 1
fi

OVERRIDE_JSON='[{"name":"Override App","command":["/bin/true"],"class":"override.App","workspace":4}]'
OVERRIDE_DRY="$("$LAUNCH" --config "$FUTURE_CFG" --apps-json "$OVERRIDE_JSON" --dry-run --lang en)"
jq -e '(.plan | length) == 1 and .plan[0].name == "Override App" and .plan[0].workspace == "4"' <<<"$OVERRIDE_DRY" >/dev/null
jq -e '.launched == ["Override App"]' <<<"$OVERRIDE_DRY" >/dev/null
OVERRIDE_STATUS="$("$LAUNCH" --config "$FUTURE_CFG" --apps-json "$OVERRIDE_JSON" --status --lang en)"
jq -e 'type == "array" and length == 1 and .[0].name == "Override App" and .[0].workspace == "4"' <<<"$OVERRIDE_STATUS" >/dev/null
for BAD_APPS_JSON in '[' '{"name":"X"}' '[]' '[{"bad":true}]'; do
  if BAD_OUT="$("$LAUNCH" --config "$FUTURE_CFG" --apps-json "$BAD_APPS_JSON" --dry-run --lang en 2>/dev/null)"; then
    echo "expected invalid --apps-json to be rejected: $BAD_APPS_JSON" >&2
    exit 1
  fi
  jq -e '.error == "invalid_config"' <<<"$BAD_OUT" >/dev/null
done

cat >"$DEFAULT_JSON" <<'EOF'
{
  "notify": false,
  "keybind": "SUPER + SHIFT + OLD",
  "apps": [
    { "name": "Bind App", "command": ["/bin/true"], "class": "bind.App", "workspace": 2 }
  ]
}
EOF
rm -f "$RULES_LUA" "$RULES_LUA".bak.*
rm -rf "$XDG_STATE_HOME/omarchy-workspace-launcher"
: >"$MOCK_HYPRCTL_LOG"
"$LAUNCH" --lang en --bind "SUPER + SHIFT + NEW" >/dev/null
test -f "$RULES_LUA"
grep -Fq 'o.bind("SUPER + SHIFT + NEW"' "$RULES_LUA"
! grep -Fq 'SUPER + SHIFT + OLD' "$RULES_LUA"
FUTURE_BACKUPS="$(find "$XDG_CONFIG_HOME/hypr" -maxdepth 1 -name 'workspace-launcher.lua.bak.*' | wc -l)"
: >"$MOCK_HYPRCTL_LOG"
"$LAUNCH" --lang en --bind "SUPER + SHIFT + NEW" --force >/dev/null
! grep -Fxq -- "reload" "$MOCK_HYPRCTL_LOG"
test "$(find "$XDG_CONFIG_HOME/hypr" -maxdepth 1 -name 'workspace-launcher.lua.bak.*' | wc -l)" -eq "$FUTURE_BACKUPS"
: >"$MOCK_HYPRCTL_LOG"
"$LAUNCH" --lang en --bind "" --force >/dev/null
! grep -Fq 'o.bind(' "$RULES_LUA"
grep -Fxq -- "reload" "$MOCK_HYPRCTL_LOG"
if "$LAUNCH" --lang en --dry-run --bind 'BAD"QUOTE' >/dev/null 2>&1; then
  echo "expected invalid --bind to be rejected" >&2
  exit 1
fi

grep -Fq 'Future 1' "$ROOT/CHANGELOG.md"
grep -Fq -- '- [x] 1. Declarative settings in the manifest (defaults + schema)' "$ROOT/CHANGELOG.md"
grep -Fq 'barWidget.defaults' "$ROOT/README.md"
grep -Fq 'omarchy bar set ltm.workspace-launcher notify false --json' "$ROOT/README.md"
grep -Fq -- '--no-notify' "$ROOT/README.md"
grep -Fq -- '--launch-grace' "$ROOT/README.md"
grep -Fq -- '--apps-json' "$ROOT/README.md"

echo "30) Test background status service and widget fallback"
jq -e '(.kinds | index("bar-widget")) != null and (.kinds | index("service")) != null' "$ROOT/manifest.json" >/dev/null
jq -e '.entryPoints.barWidget == "BarWidget.qml" and .entryPoints.service == "Service.qml"' "$ROOT/manifest.json" >/dev/null
jq -e '.keepLoaded == true' "$ROOT/manifest.json" >/dev/null
test -f "$ROOT/Service.qml"
test -f "$ROOT/ServiceLink.js"
grep -Fq '.pragma library' "$ROOT/ServiceLink.js"
for SERVICE_LINK_FN in current register unregister subscribe unsubscribe notify; do
  grep -Fq "function $SERVICE_LINK_FN(" "$ROOT/ServiceLink.js"
done
grep -Fq 'ServiceLink.register(root)' "$ROOT/Service.qml"
grep -Fq 'ServiceLink.unregister(root)' "$ROOT/Service.qml"
grep -Fq 'property var shell: null' "$ROOT/Service.qml"
grep -Fq '/bin/launch-setup' "$ROOT/Service.qml"
grep -Fq '"--status"' "$ROOT/Service.qml"
grep -Fq 'StdioCollector' "$ROOT/Service.qml"
grep -Fq 'function configure(args)' "$ROOT/Service.qml"
grep -Fq 'function statusCommand()' "$ROOT/Service.qml"
grep -Fq 'function refresh()' "$ROOT/Service.qml"
grep -Fq 'function refreshIfStale(maxAgeMs)' "$ROOT/Service.qml"
grep -Fq 'function applyStatus(raw)' "$ROOT/Service.qml"
grep -Fq 'id: hyprEvents' "$ROOT/Service.qml"
grep -Fq '.socket2.sock' "$ROOT/Service.qml"
grep -Fq 'id: statusEventDebounce' "$ROOT/Service.qml"
! grep -Fq 'id: pollTimer' "$ROOT/Service.qml"
grep -Fq 'property var statuses: ({})' "$ROOT/Service.qml"
grep -Fq 'property var warnings: ({})' "$ROOT/Service.qml"
grep -Fq 'readonly property int totalCount' "$ROOT/Service.qml"
grep -Fq 'readonly property int openCount' "$ROOT/Service.qml"
grep -Fq 'readonly property int launchingCount' "$ROOT/Service.qml"
grep -Fq 'readonly property int missingCount' "$ROOT/Service.qml"
grep -Fq 'readonly property bool hasProblems' "$ROOT/Service.qml"
grep -Fq 'root.failStatus' "$ROOT/Service.qml"
grep -Fq 'root.refreshPending' "$ROOT/Service.qml"
grep -Fq 'ServiceLink.js' "$ROOT/BarWidget.qml"
grep -Fq 'property var svc: null' "$ROOT/BarWidget.qml"
grep -Fq 'serviceFor(root.moduleName)' "$ROOT/BarWidget.qml"
grep -Fq 'ServiceLink.current()' "$ROOT/BarWidget.qml"
grep -Fq 'ServiceLink.subscribe' "$ROOT/BarWidget.qml"
grep -Fq 'function resolveService()' "$ROOT/BarWidget.qml"
grep -Fq 'function pushServiceConfig()' "$ROOT/BarWidget.qml"
grep -Fq 'function refreshStatusIfStale(maxAgeMs)' "$ROOT/BarWidget.qml"
grep -Fq 'root.svc.statuses' "$ROOT/BarWidget.qml"
grep -Fq 'root.svc.warnings' "$ROOT/BarWidget.qml"
grep -Fq 'root.statusBusy' "$ROOT/BarWidget.qml"
grep -Fq 'root.svc.refreshing' "$ROOT/BarWidget.qml"
grep -Fq 'id: statusProcess' "$ROOT/BarWidget.qml"
grep -Fq 'root.applyStatus(text)' "$ROOT/BarWidget.qml"
grep -Fq 'id: serviceResolveTimer' "$ROOT/BarWidget.qml"
grep -Fq 'refreshStatusIfStale(2000)' "$ROOT/BarWidget.qml"
grep -Fq 'Service.qml' "$ROOT/.github/workflows/validate.yml"
grep -Fq 'Service.qml' "$ROOT/README.md"
grep -Fq 'keepLoaded' "$ROOT/README.md"
grep -Fq 'Future 2' "$ROOT/CHANGELOG.md"
grep -Fq -- '- [x] 2. Background service' "$ROOT/CHANGELOG.md"

cat >"$TMP/service-status.json" <<'EOF'
{
  "notify": false,
  "apps": [
    { "name": "Svc Open", "command": ["/bin/true"], "class": "svc.Open", "workspace": 1 },
    { "name": "Svc Missing", "command": ["/nonexistent/svc-missing"], "class": "svc.Missing", "workspace": 2 },
    { "name": "Svc Unknown", "command": ["/bin/true"], "workspace": 3 }
  ]
}
EOF
SVC_STATUS="$(MOCK_CLIENTS='[{"class":"svc.Open"}]' "$LAUNCH" --config "$TMP/service-status.json" --status --lang en)"
jq -e 'type == "array" and length == 3' <<<"$SVC_STATUS" >/dev/null
jq -e '.[] | select(.name == "Svc Open") | .status == "open" and .workspace == "1"' <<<"$SVC_STATUS" >/dev/null
jq -e '.[] | select(.name == "Svc Missing") | .status == "missing" and ((.warnings | index("missing_executable")) != null)' <<<"$SVC_STATUS" >/dev/null
jq -e '.[] | select(.name == "Svc Unknown") | .status == "closed" and ((.warnings | index("unknown_class")) != null)' <<<"$SVC_STATUS" >/dev/null
if SVC_ERR="$("$LAUNCH" --config "$TMP/service-missing-config.json" --status --lang en 2>/dev/null)"; then
  echo "expected missing config --status to fail" >&2
  exit 1
fi
jq -e '.error == "no_config"' <<<"$SVC_ERR" >/dev/null

echo "31) Test live bar badge, alert highlight and badge settings"
jq -e '.barWidget.defaults.badge == "Progress" and .barWidget.defaults.alertHighlight == true' "$ROOT/manifest.json" >/dev/null
jq -e '.barWidget.schema[] | select(.key == "badge") | .type == "enum" and .defaultValue == "Progress" and (.options == ["Progress", "Count", "Dot", "Highlight", "None"])' "$ROOT/manifest.json" >/dev/null
grep -Fq 'readonly property bool badgeProgressActive' "$ROOT/BarWidget.qml"
grep -Fq 'readonly property bool badgeProgressVisible' "$ROOT/BarWidget.qml"
grep -Fq 'readonly property real badgeOpenRatio' "$ROOT/BarWidget.qml"
grep -Fq 'id: badgeProgressTrack' "$ROOT/BarWidget.qml"
grep -Fq 'id: badgeProgressFill' "$ROOT/BarWidget.qml"
grep -Fq 'if (clean === "progress") return "Progress"' "$ROOT/BarWidget.qml"
jq -e '.barWidget.schema[] | select(.key == "alertHighlight") | .type == "boolean" and .defaultValue == true' "$ROOT/manifest.json" >/dev/null
grep -Fq 'readonly property string badgeMode' "$ROOT/BarWidget.qml"
grep -Fq 'readonly property bool alertHighlightEnabled' "$ROOT/BarWidget.qml"
grep -Fq 'root.setting("badge"' "$ROOT/BarWidget.qml"
grep -Fq 'root.setting("alertHighlight"' "$ROOT/BarWidget.qml"
grep -Fq 'badgeCountText' "$ROOT/BarWidget.qml"
grep -Fq 'badgeIncomplete' "$ROOT/BarWidget.qml"
grep -Fq 'badgeHighlightActive' "$ROOT/BarWidget.qml"
grep -Fq 'badgeDotVisible' "$ROOT/BarWidget.qml"
grep -Fq 'alertActive' "$ROOT/BarWidget.qml"
grep -Fq 'configAlert' "$ROOT/BarWidget.qml"
grep -Fq 'missingAlert' "$ROOT/BarWidget.qml"
grep -Fq 'rulesAlert' "$ROOT/BarWidget.qml"
grep -Fq 'id: badgeCountButton' "$ROOT/BarWidget.qml"
grep -Fq 'id: liveDot' "$ROOT/BarWidget.qml"
grep -Fq 'Commons.I18n.formatNumber(root.badgeProgressCount)' "$ROOT/BarWidget.qml"
grep -Fq 'readonly property int badgeMissingCount' "$ROOT/BarWidget.qml"
grep -Fq 'Commons.I18n.formatNumber(root.badgeMissingCount)' "$ROOT/BarWidget.qml"
grep -Fq 'readonly property bool configAlert' "$ROOT/BarWidget.qml"
grep -Fq 'localStatusLoaded' "$ROOT/BarWidget.qml"
grep -Fq 'localRulesPresent' "$ROOT/BarWidget.qml"
grep -Fq 'function localWarningCount(code)' "$ROOT/BarWidget.qml"
grep -Fq 'function localStatusCount(status)' "$ROOT/BarWidget.qml"
grep -Fq 'root.statusError' "$ROOT/BarWidget.qml"
grep -Fq 'tooltip.liveCount' "$ROOT/BarWidget.qml"
grep -Fq 'tooltip.alertConfig' "$ROOT/BarWidget.qml"
grep -Fq 'tooltip.alertMissing' "$ROOT/BarWidget.qml"
grep -Fq 'tooltip.alertRules' "$ROOT/BarWidget.qml"
grep -Fq 'rulesPath' "$ROOT/Service.qml"
grep -Fq 'readonly property bool rulesAlert' "$ROOT/Service.qml"
grep -Fq 'id: rulesFile' "$ROOT/Service.qml"
grep -Fq 'missingExecutableCount' "$ROOT/Service.qml"
grep -Fq 'unknownClassCount' "$ROOT/Service.qml"
grep -Fq 'function countWarningCode(code)' "$ROOT/Service.qml"
grep -Fq 'rulesFile.reload()' "$ROOT/Service.qml"
for I18N_FILE in "$ROOT"/i18n/*.json; do
  for BADGE_KEY in tooltip.liveCount tooltip.pendingCount tooltip.alertConfig tooltip.alertMissing tooltip.alertRules; do
    jq -e --arg key "$BADGE_KEY" 'has($key)' "$I18N_FILE" >/dev/null
  done
done
grep -Fq 'Future 3' "$ROOT/CHANGELOG.md"
grep -Fq -- '- [x] 3. Live badge/indicator on the bar icon' "$ROOT/CHANGELOG.md"
grep -Fq '| `badge` |' "$ROOT/README.md"
grep -Fq '| `alertHighlight` |' "$ROOT/README.md"
grep -Fq 'omarchy bar set ltm.workspace-launcher badge Dot' "$ROOT/README.md"
grep -Fq 'omarchy bar set ltm.workspace-launcher alertHighlight false --json' "$ROOT/README.md"

echo "32) Test searchable keyboard-driven popup"
for POPUP_I18N_KEY in popup.searchPlaceholder popup.noMatches popup.keyboardHint popup.settings; do
  for I18N_FILE in "$ROOT"/i18n/*.json; do
    jq -e --arg key "$POPUP_I18N_KEY" 'has($key)' "$I18N_FILE" >/dev/null
  done
done
grep -Fq 'property string popupQuery' "$ROOT/BarWidget.qml"
grep -Fq 'property int popupSelectedIndex' "$ROOT/BarWidget.qml"
grep -Fq 'readonly property var popupFilteredApps' "$ROOT/BarWidget.qml"
grep -Fq 'function clampPopupSelection()' "$ROOT/BarWidget.qml"
grep -Fq 'function movePopupSelection(delta)' "$ROOT/BarWidget.qml"
grep -Fq 'function launchSelectedPopupApp()' "$ROOT/BarWidget.qml"
grep -Fq 'function launchPopupShortcut(position)' "$ROOT/BarWidget.qml"
grep -Fq 'function focusPopupSearch()' "$ROOT/BarWidget.qml"
grep -Fq 'id: popupSearchField' "$ROOT/BarWidget.qml"
grep -Fq 'model: root.popupFilteredApps' "$ROOT/BarWidget.qml"
grep -Fq 'KeyboardPanel {' "$ROOT/BarWidget.qml"
grep -Fq 'id: popupKeys' "$ROOT/BarWidget.qml"
grep -Fq 'Keys.priority: Keys.BeforeItem' "$ROOT/BarWidget.qml"
grep -Fq 'root.movePopupSelection(1)' "$ROOT/BarWidget.qml"
grep -Fq 'root.movePopupSelection(-1)' "$ROOT/BarWidget.qml"
grep -Fq 'root.launchSelectedPopupApp()' "$ROOT/BarWidget.qml"
grep -Fq 'root.launchPopupShortcut(parseInt(event.text, 10))' "$ROOT/BarWidget.qml"
grep -Fq 'root.focusPopupSearch()' "$ROOT/BarWidget.qml"
grep -Fq 'popup.keyboardHint' "$ROOT/BarWidget.qml"
grep -Fq 'popup.searchPlaceholder' "$ROOT/BarWidget.qml"
grep -Fq 'popup.noMatches' "$ROOT/BarWidget.qml"
grep -Fq 'forceActiveFocus()' "$ROOT/BarWidget.qml"
grep -Fq 'appRow.selected' "$ROOT/BarWidget.qml"
grep -Fq 'onPopupFilteredAppsChanged' "$ROOT/BarWidget.qml"

echo "33) Test settings panel, shell summon/IPC, wizard request and --update-config"
jq -e '(.kinds | index("panel")) != null and .entryPoints.panel == "Settings.qml"' "$ROOT/manifest.json" >/dev/null
test -f "$ROOT/Settings.qml"
grep -Fq 'property var shell: null' "$ROOT/Settings.qml"
grep -Fq 'property var manifest: null' "$ROOT/Settings.qml"
grep -Fq 'property bool opened: false' "$ROOT/Settings.qml"
grep -Fq 'function open(payloadJson)' "$ROOT/Settings.qml"
grep -Fq 'function close()' "$ROOT/Settings.qml"
grep -Fq 'function dismiss()' "$ROOT/Settings.qml"
grep -Fq '"--update-app"' "$ROOT/Settings.qml"
grep -Fq '"--remove-app"' "$ROOT/Settings.qml"
grep -Fq '"--update-config"' "$ROOT/Settings.qml"
grep -Fq 'OverlayWindow {' "$ROOT/Settings.qml"
grep -Fq 'Keys.onPressed' "$ROOT/Settings.qml"
grep -Fq 'requestWizard' "$ROOT/Settings.qml"
grep -Fq 'root.shell.barConfig' "$ROOT/Settings.qml"
grep -Fq 'settings.widgetOverrideNote' "$ROOT/Settings.qml"
for SETTINGS_KEY in $(grep -o 'strings\.t("[^"]*"' "$ROOT/Settings.qml" | sed 's/^strings\.t("//; s/"$//' | sort -u); do
  for I18N_FILE in "$ROOT"/i18n/*.json; do
    jq -e --arg key "$SETTINGS_KEY" 'has($key)' "$I18N_FILE" >/dev/null
  done
done
grep -Fq 'IpcHandler {' "$ROOT/Service.qml"
grep -Fq 'target: "ltm.workspace-launcher"' "$ROOT/Service.qml"
grep -Fq 'function show(): void' "$ROOT/Service.qml"
grep -Fq 'function settings(): void' "$ROOT/Service.qml"
grep -Fq 'function wizard(): void' "$ROOT/Service.qml"
grep -Fq 'function toggle(): void' "$ROOT/Service.qml"
grep -Fq 'wizardRequestSerial' "$ROOT/Service.qml"
grep -Fq 'function requestWizard()' "$ROOT/Service.qml"
grep -Fq 'function summonPanel(payloadJson)' "$ROOT/Service.qml"
grep -Fq 'function hidePanel()' "$ROOT/Service.qml"
grep -Fq 'function openSettingsPanel()' "$ROOT/BarWidget.qml"
grep -Fq 'bar.shell.summon(root.moduleName' "$ROOT/BarWidget.qml"
grep -Fq 'omarchy-shell' "$ROOT/BarWidget.qml"
grep -Fq 'function openWizardFromRequest()' "$ROOT/BarWidget.qml"
grep -Fq 'onWizardRequestSerialChanged' "$ROOT/BarWidget.qml"
grep -Fq 'popup.settings' "$ROOT/BarWidget.qml"
grep -Fq 'Settings.qml' "$ROOT/.github/workflows/validate.yml"
grep -Fq 'Settings.qml' "$ROOT/README.md"
grep -Fq 'omarchy-shell shell summon ltm.workspace-launcher' "$ROOT/README.md"
grep -Fq 'omarchy-shell ltm.workspace-launcher settings' "$ROOT/README.md"
grep -Fq -- '--update-config' "$ROOT/README.md"
grep -Fq 'Future 4' "$ROOT/CHANGELOG.md"
grep -Fq 'Future 5' "$ROOT/CHANGELOG.md"
grep -Fq -- '- [x] 4. Searchable popup with keyboard navigation' "$ROOT/CHANGELOG.md"
grep -Fq -- '- [x] 5. Shell/menu integration and full settings window' "$ROOT/CHANGELOG.md"

PANEL_CFG="$TMP/panel-config.json"
cat >"$PANEL_CFG" <<'EOF'
{
  "icon": "A",
  "notify": true,
  "launchGraceSeconds": 20,
  "keybind": "SUPER + SHIFT + OLD",
  "defaultProfile": "Work",
  "profiles": [
    { "name": "Work", "apps": [
      { "name": "Work App", "command": ["/bin/true"], "class": "work.App", "workspace": 1 }
    ]},
    { "name": "Play", "apps": [
      { "name": "Play App", "command": ["/bin/true"], "class": "play.App", "workspace": 2 }
    ]}
  ]
}
EOF
cp "$PANEL_CFG" "$TMP/panel-config-original.json"
printf '%s\n' '{"icon":"B","notify":false,"launchGraceSeconds":35,"keybind":"SUPER + SHIFT + NEW","defaultProfile":"Play"}' \
  | "$GEN" --config "$PANEL_CFG" --update-config >/dev/null
jq -e '.icon == "B" and .notify == false and .launchGraceSeconds == 35 and .keybind == "SUPER + SHIFT + NEW" and .defaultProfile == "Play" and (.profiles | length) == 2 and .profiles[0].apps[0].name == "Work App" and .profiles[1].apps[0].name == "Play App"' "$PANEL_CFG" >/dev/null
test "$(find "$TMP" -maxdepth 1 -name 'panel-config.json.bak.*' | wc -l)" -eq 1
cmp -s "$(find "$TMP" -maxdepth 1 -name 'panel-config.json.bak.*' | head -n 1)" "$TMP/panel-config-original.json"
printf '%s\n' '{"keybind":"","defaultProfile":""}' | "$GEN" --config "$PANEL_CFG" --update-config >/dev/null
jq -e '(has("keybind") | not) and (has("defaultProfile") | not) and .notify == false and .icon == "B"' "$PANEL_CFG" >/dev/null
test "$(find "$TMP" -maxdepth 1 -name 'panel-config.json.bak.*' | wc -l)" -eq 2
cp "$PANEL_CFG" "$TMP/panel-config-before-invalid.json"
if printf '%s\n' '{"bogus":1}' | "$GEN" --config "$PANEL_CFG" --update-config >/dev/null 2>&1; then
  echo "expected --update-config unknown field to fail" >&2
  exit 1
fi
if printf '%s\n' '{"launchGraceSeconds":301}' | "$GEN" --config "$PANEL_CFG" --update-config >/dev/null 2>&1; then
  echo "expected --update-config invalid grace to fail" >&2
  exit 1
fi
if printf '%s\n' '{"keybind":"BAD\"QUOTE"}' | "$GEN" --config "$PANEL_CFG" --update-config >/dev/null 2>&1; then
  echo "expected --update-config invalid keybind to fail" >&2
  exit 1
fi
if printf '%s\n' '{}' | "$GEN" --config "$PANEL_CFG" --update-config >/dev/null 2>&1; then
  echo "expected --update-config empty patch to fail" >&2
  exit 1
fi
if "$GEN" --config "$PANEL_CFG" --update-config >/dev/null 2>&1 <<<'{"notify":'; then
  echo "expected --update-config malformed JSON to fail" >&2
  exit 1
fi
if printf '%s\n' '{"notify":false}' | "$GEN" --config "$PANEL_CFG" --profile Work --update-config >/dev/null 2>&1; then
  echo "expected --update-config with --profile to fail" >&2
  exit 1
fi
if printf '%s\n' '{"notify":false}' | "$GEN" --config "$PANEL_CFG" --update-config --doctor >/dev/null 2>&1; then
  echo "expected --update-config with --doctor to fail" >&2
  exit 1
fi
cmp -s "$PANEL_CFG" "$TMP/panel-config-before-invalid.json"
test "$(find "$TMP" -maxdepth 1 -name 'panel-config.json.bak.*' | wc -l)" -eq 2

echo "34) Test sanitized support report (--support-report)"
SUPPORT_CFG="$TMP/support-config.json"
cat >"$SUPPORT_CFG" <<EOF
{
  "icon": "X",
  "notify": false,
  "apps": [
    {
      "name": "Support App",
      "command": ["/bin/true", "--token=supersecret123", "--password", "hunter2", "https://user:pw@example.com/path", "$HOME/private-app"],
      "class": "support.App",
      "workspace": 1
    }
  ]
}
EOF
cp "$SUPPORT_CFG" "$TMP/support-config-original.json"
SUPPORT_CLIENTS="[{\"class\":\"support.App\",\"title\":\"$HOME/secret-window.txt\"}]"
MOCK_CLIENTS="$SUPPORT_CLIENTS" "$GEN" --config "$SUPPORT_CFG" --support-report "$TMP/support-report.json" >/dev/null
jq -e --arg version "$(jq -r .version "$ROOT/manifest.json")" '
  .reportVersion == 1
  and .plugin.id == "ltm.workspace-launcher"
  and .plugin.version == $version
  and (.environment.system | length > 0)
  and .tools.hyprctl.found == true
  and .tools["uwsm-app"].found == true
  and .doctor.ok == true
  and .config.valid == true
  and .config.data.apps[0].command[1] == "--token=<redacted>"
  and .config.data.apps[0].command[2] == "--password"
  and .config.data.apps[0].command[3] == "<redacted>"
  and (.config.data.apps[0].command[4] | startswith("https://<redacted>@example.com/"))
  and (.config.data.apps[0].command[5] | startswith("~/private-app"))
  and (.hyprctl.clients[0].title | startswith("~/secret-window.txt"))
  and (.rules.rulesFile.path | type == "string")
  and (.rules.hyprlandLua.path | type == "string")
' "$TMP/support-report.json" >/dev/null
! grep -Fq 'supersecret123' "$TMP/support-report.json"
! grep -Fq 'hunter2' "$TMP/support-report.json"
! grep -Fq 'user:pw' "$TMP/support-report.json"
! grep -Fq "$HOME" "$TMP/support-report.json"
cmp -s "$SUPPORT_CFG" "$TMP/support-config-original.json"
test "$(find "$TMP" -maxdepth 1 -name 'support-config.json.bak.*' | wc -l)" -eq 0

SUPPORT_TEXT="$(MOCK_CLIENTS="$SUPPORT_CLIENTS" "$GEN" --config "$SUPPORT_CFG" --support-report --format txt)"
grep -Fq 'Support Report' <<<"$SUPPORT_TEXT"
grep -Fq 'Config (sanitized)' <<<"$SUPPORT_TEXT"
grep -Fq -- '--token=<redacted>' <<<"$SUPPORT_TEXT"
! grep -Fq 'supersecret123' <<<"$SUPPORT_TEXT"
! grep -Fq "$HOME" <<<"$SUPPORT_TEXT"
MOCK_CLIENTS="$SUPPORT_CLIENTS" "$GEN" --config "$SUPPORT_CFG" --support-report --json | jq -e '.reportVersion == 1 and .plugin.id == "ltm.workspace-launcher"' >/dev/null
MOCK_CLIENTS='[]' "$GEN" --config "$SUPPORT_CFG" --support-report "$TMP/support-report.txt" >/dev/null
grep -Fq 'Support Report' "$TMP/support-report.txt"
if MOCK_CLIENTS='[]' "$GEN" --config "$SUPPORT_CFG" --support-report "$TMP/support-report-forced.txt" --format json >/dev/null; then
  jq -e '.reportVersion == 1' "$TMP/support-report-forced.txt" >/dev/null
else
  echo "expected --support-report --format json to succeed" >&2
  exit 1
fi
printf '%s\n' '{"apps": [' >"$TMP/support-broken.json"
MOCK_CLIENTS='[]' "$GEN" --config "$TMP/support-broken.json" --support-report "$TMP/support-broken-report.json" >/dev/null
jq -e '.config.valid == false and .config.data == null and .doctor.ok == false and (.doctor.summary.errors > 0)' "$TMP/support-broken-report.json" >/dev/null
if "$GEN" --config "$SUPPORT_CFG" --support-report --doctor >/dev/null 2>&1; then
  echo "expected --support-report with --doctor to fail" >&2
  exit 1
fi
if "$GEN" --config "$SUPPORT_CFG" --support-report --write >/dev/null 2>&1; then
  echo "expected --support-report with --write to fail" >&2
  exit 1
fi
if "$GEN" --config "$SUPPORT_CFG" --format json >/dev/null 2>&1; then
  echo "expected --format without --support-report to fail" >&2
  exit 1
fi
if "$GEN" --config "$SUPPORT_CFG" --support-report --format txt --json >/dev/null 2>&1; then
  echo "expected --support-report --format txt --json to fail" >&2
  exit 1
fi

echo "35) Test named scenes, rules/launch composition and safe backup restore"
SCENES_CFG="$TMP/scenes-config.json"
cat >"$SCENES_CFG" <<'EOF'
{
  "apps": [
    { "name": "Root App", "command": ["/bin/true"], "class": "root.App", "workspace": 1 }
  ],
  "profiles": [
    { "name": "Work", "apps": [
      { "name": "Work App", "command": ["/bin/true"], "class": "work.App", "workspace": 2 }
    ]}
  ],
  "scenes": [
    { "name": "Dev", "icon": "D", "apps": [
      { "name": "Editor", "command": ["/bin/true"], "class": "editor.App", "workspace": 3 },
      { "name": "Terminal", "command": ["/bin/true"], "class": "term.App", "workspace": 4 }
    ]},
    { "name": "Streaming", "apps": [
      { "name": "OBS", "command": ["/bin/true"], "class": "obs.App", "workspace": 5 },
      { "name": "Editor", "command": ["/bin/true"], "class": "editor.App", "workspace": 3 }
    ]}
  ]
}
EOF
rm -rf "$XDG_STATE_HOME/omarchy-workspace-launcher"
SCENE_DEV="$(MOCK_CLIENTS='[]' "$LAUNCH" --config "$SCENES_CFG" --scene Dev --dry-run --lang en)"
jq -e '[.plan[].name] == ["Editor", "Terminal"] and .launched == ["Editor", "Terminal"]' <<<"$SCENE_DEV" >/dev/null
SCENE_COMBINED="$(MOCK_CLIENTS='[]' "$LAUNCH" --config "$SCENES_CFG" --scene Dev,Streaming --dry-run --lang en)"
jq -e '[.plan[].name] == ["Editor", "Terminal", "OBS"]' <<<"$SCENE_COMBINED" >/dev/null
SCENE_REPEATED="$(MOCK_CLIENTS='[]' "$LAUNCH" --config "$SCENES_CFG" --scene Dev --scene Streaming --dry-run --lang en)"
jq -e '[.plan[].name] == ["Editor", "Terminal", "OBS"]' <<<"$SCENE_REPEATED" >/dev/null
SCENE_WITH_PROFILE="$(MOCK_CLIENTS='[]' "$LAUNCH" --config "$SCENES_CFG" --profile Work --scene Dev --dry-run --lang en)"
jq -e '[.plan[].name] == ["Work App", "Editor", "Terminal"]' <<<"$SCENE_WITH_PROFILE" >/dev/null
SCENE_APP_FILTER="$(MOCK_CLIENTS='[]' "$LAUNCH" --config "$SCENES_CFG" --scene Dev --app Terminal --dry-run --lang en)"
jq -e '[.plan[].name] == ["Terminal"]' <<<"$SCENE_APP_FILTER" >/dev/null
SCENE_STATUS="$(MOCK_CLIENTS='[]' "$LAUNCH" --config "$SCENES_CFG" --scene Dev --status --lang en)"
jq -e 'type == "array" and ([.[].name] == ["Editor", "Terminal"])' <<<"$SCENE_STATUS" >/dev/null
if SCENE_BAD="$(MOCK_CLIENTS='[]' "$LAUNCH" --config "$SCENES_CFG" --scene Missing --dry-run --lang en)"; then
  echo "expected unknown scene to fail" >&2
  exit 1
fi
jq -e '.error == "scene_not_found" and .name == "Missing"' <<<"$SCENE_BAD" >/dev/null
SCENE_LUA="$("$GEN" --config "$SCENES_CFG")"
grep -Fq 'o.window({ class = "^work\\.App$" }, { workspace = "2 silent" })' <<<"$SCENE_LUA"
grep -Fq 'o.window({ class = "^editor\\.App$" }, { workspace = "3 silent" })' <<<"$SCENE_LUA"
grep -Fq 'o.window({ class = "^term\\.App$" }, { workspace = "4 silent" })' <<<"$SCENE_LUA"
grep -Fq 'o.window({ class = "^obs\\.App$" }, { workspace = "5 silent" })' <<<"$SCENE_LUA"
test "$(grep -Fc 'o.window({ class = "^editor\\.App$" }, { workspace = "3 silent" })' <<<"$SCENE_LUA")" -eq 1
SCENE_PROFILE_LUA="$("$GEN" --config "$SCENES_CFG" --profile Work)"
grep -Fq 'class = "^work\\.App$"' <<<"$SCENE_PROFILE_LUA"
grep -Fq 'class = "^editor\\.App$"' <<<"$SCENE_PROFILE_LUA"
grep -Fq 'class = "^obs\\.App$"' <<<"$SCENE_PROFILE_LUA"
printf '%s\n' "$SCENE_LUA" >"$TMP/scenes-rules.lua"
luac -p "$TMP/scenes-rules.lua"

cat >"$TMP/scenes-only.json" <<'EOF'
{
  "scenes": [
    { "name": "Solo", "apps": [
      { "name": "Solo App", "command": ["/bin/true"], "class": "solo.App", "workspace": 1 }
    ]}
  ]
}
EOF
MOCK_CLIENTS='[]' "$LAUNCH" --config "$TMP/scenes-only.json" --scene Solo --dry-run --lang en | jq -e '[.plan[].name] == ["Solo App"]' >/dev/null
"$GEN" --config "$TMP/scenes-only.json" | grep -Fq 'o.window({ class = "^solo\\.App$" }, { workspace = "1 silent" })'
"$GEN" --config "$TMP/scenes-only.json" --doctor --json | jq -e '.ok == true and ([.checks[] | select(.name == "schema:scenes" and .status == "error")] | length == 0)' >/dev/null
"$GEN" --config "$TMP/scenes-only-imported.json" --import "$TMP/scenes-only.json" >/dev/null
jq -e '.scenes[0].name == "Solo" and (.scenes[0].apps | length) == 1' "$TMP/scenes-only-imported.json" >/dev/null

cat >"$TMP/scenes-bad.json" <<'EOF'
{
  "apps": [ { "name": "Ok App", "command": ["/bin/true"], "class": "ok.App", "workspace": 1 } ],
  "scenes": "not-an-array"
}
EOF
if SCENES_BAD_DOC="$(MOCK_CLIENTS='[]' "$GEN" --config "$TMP/scenes-bad.json" --doctor --json 2>/dev/null)"; then
  echo "expected invalid scenes type doctor to fail" >&2
  exit 1
fi
jq -e '[.checks[] | select(.name == "schema:scenes" and .status == "error")] | length == 1' <<<"$SCENES_BAD_DOC" >/dev/null
if MOCK_CLIENTS='[]' "$LAUNCH" --config "$TMP/scenes-bad.json" --dry-run --lang en >/dev/null 2>&1; then
  echo "expected invalid scenes type launch-setup to fail" >&2
  exit 1
fi
cat >"$TMP/scenes-dup.json" <<'EOF'
{
  "apps": [ { "name": "Ok App", "command": ["/bin/true"], "class": "ok.App", "workspace": 1 } ],
  "scenes": [
    { "name": "Dup", "apps": [ { "name": "One", "command": ["/bin/true"], "class": "one.App", "workspace": 2 } ] },
    { "name": "Dup", "apps": [ { "name": "Two", "command": ["/bin/true"], "class": "two.App", "workspace": 3 } ] }
  ]
}
EOF
if SCENES_DUP_DOC="$(MOCK_CLIENTS='[]' "$GEN" --config "$TMP/scenes-dup.json" --doctor --json 2>/dev/null)"; then
  echo "expected duplicate scene names doctor to fail" >&2
  exit 1
fi
jq -e '[.checks[] | select(.name == "scene:2" and .status == "error" and (.message | contains("duplicate scene name")))] | length == 1' <<<"$SCENES_DUP_DOC" >/dev/null

BACKUP_CFG="$TMP/backup-config.json"
cat >"$BACKUP_CFG" <<'EOF'
{
  "notify": false,
  "apps": [
    { "name": "Backup App", "command": ["/bin/true"], "class": "backup.App", "workspace": 1 }
  ]
}
EOF
rm -f "$BACKUP_CFG".bak.*
printf '%s\n' '{"notify":true}' | "$GEN" --config "$BACKUP_CFG" --update-config >/dev/null
printf '%s\n' '{"launchGraceSeconds":30}' | "$GEN" --config "$BACKUP_CFG" --update-config >/dev/null
test "$(find "$TMP" -maxdepth 1 -name 'backup-config.json.bak.*' | wc -l)" -eq 2
NEWEST_BACKUP="$(ls -t "$TMP"/backup-config.json.bak.* | head -n1)"
BACKUP_LIST_JSON="$("$GEN" --config "$BACKUP_CFG" --list-backups --json)"
jq -e --arg newest "$NEWEST_BACKUP" 'type == "array" and length == 2 and .[0].path == $newest and all(.[]; .valid == true and .bytes > 0 and (.mtime | length > 0))' <<<"$BACKUP_LIST_JSON" >/dev/null
"$GEN" --config "$BACKUP_CFG" --list-backups | grep -Fq 'valid'
"$GEN" --config "$BACKUP_CFG" --list-backups | grep -Fq "$(basename "$NEWEST_BACKUP")"
"$GEN" --config "$BACKUP_CFG" --restore-backup latest >/dev/null
jq -e '.notify == true and (has("launchGraceSeconds") | not)' "$BACKUP_CFG" >/dev/null
test "$(find "$TMP" -maxdepth 1 -name 'backup-config.json.bak.*' | wc -l)" -eq 3
OLDEST_BACKUP="$(ls -tr "$TMP"/backup-config.json.bak.* | head -n1)"
"$GEN" --config "$BACKUP_CFG" --restore-backup "$OLDEST_BACKUP" >/dev/null
jq -e '.notify == false' "$BACKUP_CFG" >/dev/null
test "$(find "$TMP" -maxdepth 1 -name 'backup-config.json.bak.*' | wc -l)" -eq 4
INVALID_BACKUP="$TMP/backup-config.json.bak.invalid"
printf '%s\n' '{"apps": [' >"$INVALID_BACKUP"
INVALID_LIST_JSON="$("$GEN" --config "$BACKUP_CFG" --list-backups --json)"
jq -e --arg path "$INVALID_BACKUP" 'any(.[]; .path == $path and .valid == false and (.error | length > 0))' <<<"$INVALID_LIST_JSON" >/dev/null
cp "$BACKUP_CFG" "$TMP/backup-before-invalid.json"
if "$GEN" --config "$BACKUP_CFG" --restore-backup "$INVALID_BACKUP" >/dev/null 2>&1; then
  echo "expected invalid backup restore to fail" >&2
  exit 1
fi
cmp -s "$BACKUP_CFG" "$TMP/backup-before-invalid.json"
INVALID_SCHEMA_BACKUP="$TMP/backup-config.json.bak.schema"
printf '%s\n' '{"apps":[{"name":"Bad","command":["/bin/true"],"workspace":0}]}' >"$INVALID_SCHEMA_BACKUP"
if "$GEN" --config "$BACKUP_CFG" --restore-backup "$INVALID_SCHEMA_BACKUP" >/dev/null 2>&1; then
  echo "expected schema-invalid backup restore to fail" >&2
  exit 1
fi
cmp -s "$BACKUP_CFG" "$TMP/backup-before-invalid.json"
"$GEN" --config "$BACKUP_CFG" --restore-backup latest >/dev/null
"$GEN" --config "$TMP/no-backups-config.json" --list-backups --json | jq -e 'length == 0' >/dev/null
"$GEN" --config "$TMP/no-backups-config.json" --list-backups | grep -Fq 'No config backups found.'
if "$GEN" --config "$TMP/no-backups-config.json" --restore-backup latest >/dev/null 2>&1; then
  echo "expected --restore-backup latest without backups to fail" >&2
  exit 1
fi
if "$GEN" --config "$BACKUP_CFG" --restore-backup "$TMP/no-such-backup.bak" >/dev/null 2>&1; then
  echo "expected missing backup source to fail" >&2
  exit 1
fi
if "$GEN" --config "$BACKUP_CFG" --list-backups --doctor >/dev/null 2>&1; then
  echo "expected --list-backups with --doctor to fail" >&2
  exit 1
fi
if "$GEN" --config "$BACKUP_CFG" --restore-backup latest --doctor >/dev/null 2>&1; then
  echo "expected --restore-backup with --doctor to fail" >&2
  exit 1
fi
if "$GEN" --config "$BACKUP_CFG" --restore-backup latest --json >/dev/null 2>&1; then
  echo "expected --restore-backup with --json to fail" >&2
  exit 1
fi

grep -Fq 'property var scenes: []' "$ROOT/BarWidget.qml"
grep -Fq 'root.scenes = cleanScenes' "$ROOT/BarWidget.qml"
grep -Fq 'function launchScene(name)' "$ROOT/BarWidget.qml"
grep -Fq 'root.launcherCommand(["--scene", key], false)' "$ROOT/BarWidget.qml"
grep -Fq 'id: sceneChip' "$ROOT/BarWidget.qml"
grep -Fq 'model: root.scenes' "$ROOT/BarWidget.qml"
grep -Fq 'popup.scenes' "$ROOT/BarWidget.qml"
for I18N_FILE in "$ROOT"/i18n/*.json; do
  jq -e 'has("popup.scenes")' "$I18N_FILE" >/dev/null
done
grep -Fq -- '--support-report' "$ROOT/README.md"
grep -Fq 'Scenes are named groups' "$ROOT/README.md"
grep -Fq -- '--scene Dev' "$ROOT/README.md"
grep -Fq -- '--list-backups' "$ROOT/README.md"
grep -Fq -- '--restore-backup latest' "$ROOT/README.md"
grep -Fq 'Future 6' "$ROOT/CHANGELOG.md"
grep -Fq 'Future 7' "$ROOT/CHANGELOG.md"
grep -Fq -- '- [x] 6. One-command support report (`--support-report`)' "$ROOT/CHANGELOG.md"
grep -Fq -- '- [x] 7. Named scenes/presets and safe restore' "$ROOT/CHANGELOG.md"

echo "36) Test daily setup reminder settings, CLI check/silence and notifications"
jq -e '.barWidget.defaults.reminder == "Off" and .barWidget.defaults.reminderAfterHour == 9 and .barWidget.defaults.reminderRepeatMinutes == 60' "$ROOT/manifest.json" >/dev/null
jq -e '.barWidget.schema[] | select(.key == "reminder") | .type == "enum" and .defaultValue == "Off" and (.options == ["Off", "Once", "Repeat"])' "$ROOT/manifest.json" >/dev/null
jq -e '.barWidget.schema[] | select(.key == "reminderAfterHour") | .type == "integer" and .min == 0 and .max == 23 and .defaultValue == 9' "$ROOT/manifest.json" >/dev/null
jq -e '.barWidget.schema[] | select(.key == "reminderRepeatMinutes") | .type == "integer" and .min == 5 and .max == 720 and .defaultValue == 60' "$ROOT/manifest.json" >/dev/null
grep -Fq 'readonly property string reminderMode' "$ROOT/BarWidget.qml"
grep -Fq 'configureReminder' "$ROOT/BarWidget.qml"
grep -Fq 'onReminderConfigChanged' "$ROOT/BarWidget.qml"
grep -Fq 'root.setting("reminder"' "$ROOT/BarWidget.qml"
grep -Fq 'root.setting("reminderAfterHour"' "$ROOT/BarWidget.qml"
grep -Fq 'root.setting("reminderRepeatMinutes"' "$ROOT/BarWidget.qml"
grep -Fq 'property string reminderMode' "$ROOT/Service.qml"
grep -Fq 'function configureReminder(options)' "$ROOT/Service.qml"
grep -Fq 'function runReminderCheck()' "$ROOT/Service.qml"
grep -Fq 'function silenceReminder()' "$ROOT/Service.qml"
grep -Fq '"--reminder-check"' "$ROOT/Service.qml"
grep -Fq '"--reminder-silence"' "$ROOT/Service.qml"
grep -Fq 'id: reminderCheckTimer' "$ROOT/Service.qml"
grep -Fq 'id: reminderProcess' "$ROOT/Service.qml"
grep -Fq 'function silence(): void' "$ROOT/Service.qml"
grep -Fq 'function remind(): void' "$ROOT/Service.qml"
grep -Fq 'function silenceReminder()' "$ROOT/Settings.qml"
grep -Fq 'settings.silenceReminder' "$ROOT/Settings.qml"
grep -Fq 'reminder_body' "$ROOT/bin/launch-setup"

REM_CFG="$TMP/reminder.json"
cat >"$REM_CFG" <<'EOF'
{
  "notify": true,
  "apps": [
    { "name": "Reminder App", "command": ["/bin/true"], "class": "reminder.App", "workspace": 1 }
  ]
}
EOF
reminder_reset() {
  rm -rf "$XDG_STATE_HOME/omarchy-workspace-launcher"
  : >"$MOCK_NOTIFY_LOG"
}
TODAY="$(date +%Y-%m-%d)"
reminder_reset
MOCK_CLIENTS='[]' "$LAUNCH" --config "$REM_CFG" --reminder-check --reminder-mode once --reminder-after-hour 0 --reminder-repeat-minutes 60 --lang en >/dev/null
grep -Fq -- "hasn't been launched today yet" "$MOCK_NOTIFY_LOG"
jq -e --arg day "$TODAY" '.lastNotifiedDate == $day and (.lastNotifiedAt | type == "number")' "$XDG_STATE_HOME/omarchy-workspace-launcher/reminder.json" >/dev/null
: >"$MOCK_NOTIFY_LOG"
MOCK_CLIENTS='[]' "$LAUNCH" --config "$REM_CFG" --reminder-check --reminder-mode once --reminder-after-hour 0 --reminder-repeat-minutes 60 --lang en >/dev/null
test ! -s "$MOCK_NOTIFY_LOG"
: >"$MOCK_NOTIFY_LOG"
MOCK_CLIENTS='[]' "$LAUNCH" --config "$REM_CFG" --reminder-check --reminder-mode repeat --reminder-after-hour 0 --reminder-repeat-minutes 60 --lang en >/dev/null
test ! -s "$MOCK_NOTIFY_LOG"
python3 - "$XDG_STATE_HOME/omarchy-workspace-launcher/reminder.json" <<'PY'
import json, sys, time
path = sys.argv[1]
with open(path, encoding="utf-8") as fh:
    data = json.load(fh)
data["lastNotifiedAt"] = time.time() - 7200
with open(path, "w", encoding="utf-8") as fh:
    json.dump(data, fh)
PY
: >"$MOCK_NOTIFY_LOG"
MOCK_CLIENTS='[]' "$LAUNCH" --config "$REM_CFG" --reminder-check --reminder-mode repeat --reminder-after-hour 0 --reminder-repeat-minutes 60 --lang en >/dev/null
grep -Fq -- "hasn't been launched today yet" "$MOCK_NOTIFY_LOG"
: >"$MOCK_NOTIFY_LOG"
"$LAUNCH" --reminder-silence >/dev/null
jq -e --arg day "$TODAY" '.silencedDate == $day' "$XDG_STATE_HOME/omarchy-workspace-launcher/reminder.json" >/dev/null
MOCK_CLIENTS='[]' "$LAUNCH" --config "$REM_CFG" --reminder-check --reminder-mode repeat --reminder-after-hour 0 --reminder-repeat-minutes 60 --lang en >/dev/null
test ! -s "$MOCK_NOTIFY_LOG"
reminder_reset
MOCK_CLIENTS='[{"class":"reminder.App"}]' "$LAUNCH" --config "$REM_CFG" --reminder-check --reminder-mode once --reminder-after-hour 0 --lang en >/dev/null
test ! -s "$MOCK_NOTIFY_LOG"
reminder_reset
MOCK_CLIENTS='[]' "$LAUNCH" --config "$REM_CFG" --lang en >/dev/null
: >"$MOCK_NOTIFY_LOG"
MOCK_CLIENTS='[]' "$LAUNCH" --config "$REM_CFG" --reminder-check --reminder-mode once --reminder-after-hour 0 --lang en >/dev/null
test ! -s "$MOCK_NOTIFY_LOG"
cat >"$TMP/reminder-off.json" <<'EOF'
{
  "notify": false,
  "apps": [
    { "name": "Reminder App", "command": ["/bin/true"], "class": "reminder.App", "workspace": 1 }
  ]
}
EOF
reminder_reset
MOCK_CLIENTS='[]' "$LAUNCH" --config "$TMP/reminder-off.json" --reminder-check --reminder-mode once --reminder-after-hour 0 --lang en >/dev/null
test ! -s "$MOCK_NOTIFY_LOG"
reminder_reset
MOCK_CLIENTS='[]' "$LAUNCH" --config "$REM_CFG" --reminder-check --reminder-mode once --reminder-after-hour 0 --lang pt-BR >/dev/null
grep -Fq -- "ainda não foi aberto hoje" "$MOCK_NOTIFY_LOG"
if [ "$(date +%H)" -lt 23 ]; then
  reminder_reset
  MOCK_CLIENTS='[]' "$LAUNCH" --config "$REM_CFG" --reminder-check --reminder-mode once --reminder-after-hour 23 --lang en >/dev/null
  test ! -s "$MOCK_NOTIFY_LOG"
fi
grep -Fq -- '--reminder-silence' "$ROOT/README.md"
grep -Fq 'omarchy-shell ltm.workspace-launcher silence' "$ROOT/README.md"
grep -Fq 'Future 8' "$ROOT/CHANGELOG.md"
grep -Fq -- '- [x] 8. Reminders/scheduling' "$ROOT/CHANGELOG.md"

echo "37) Test accessibility (focus, Tab/Enter, tooltips and accessible names)"
grep -Fq 'Accessible.role: Accessible.Button' "$ROOT/BarWidget.qml"
grep -Fq 'Accessible.name: strings.t("popup.title")' "$ROOT/BarWidget.qml"
grep -Fq 'Accessible.name: strings.t("popup.searchPlaceholder")' "$ROOT/BarWidget.qml"
grep -Fq 'Accessible.name: strings.t("wizard.moveUp")' "$ROOT/BarWidget.qml"
grep -Fq 'Accessible.name: strings.t("wizard.workspaceIncrease")' "$ROOT/BarWidget.qml"
grep -Fq 'activeFocusOnTab: true' "$ROOT/BarWidget.qml"
grep -Fq 'activeFocusOnTab: visible' "$ROOT/BarWidget.qml"
grep -Fq 'focusable: true' "$ROOT/BarWidget.qml"
grep -Fq 'PanelToolTip {' "$ROOT/BarWidget.qml"
grep -Fq 'var searchFocused = popupSearchField && popupSearchField.activeFocus' "$ROOT/BarWidget.qml"
grep -Fq 'var keysFocused = popupKeys.activeFocus' "$ROOT/BarWidget.qml"
grep -Fq 'if (!searchFocused && !keysFocused) return' "$ROOT/BarWidget.qml"
grep -Fq 'Accessible.role: Accessible.Button' "$ROOT/Settings.qml"
grep -Fq 'Accessible.name: text' "$ROOT/Settings.qml"
grep -Fq 'Accessible.name: strings.t("popup.editName")' "$ROOT/Settings.qml"
grep -Fq 'Accessible.name: strings.t("settings.icon")' "$ROOT/Settings.qml"
grep -Fq 'Accessible.name: strings.t("settings.selectProfile")' "$ROOT/Settings.qml"
grep -Fq 'PanelToolTip {' "$ROOT/Settings.qml"
grep -Fq 'activeFocusOnTab: true' "$ROOT/Settings.qml"
grep -Fq 'tooltipText: text' "$ROOT/Settings.qml"
for QML_FILE in "$ROOT"/*.qml; do
  QML_TEXT_COUNT="$(grep -c 'Text {' "$QML_FILE" || true)"
  QML_PLAIN_COUNT="$(grep -c 'textFormat: Text.PlainText' "$QML_FILE" || true)"
  test "$QML_TEXT_COUNT" -eq "$QML_PLAIN_COUNT"
done
grep -Fq 'Future 10' "$ROOT/CHANGELOG.md"
grep -Fq -- '- [x] 10. Accessibility (focus, keyboard navigation, screen reader)' "$ROOT/CHANGELOG.md"
grep -Fq '### Accessibility' "$ROOT/README.md"
grep -Fq 'Accessible.name' "$ROOT/README.md"

echo "38) Test bar gestures: Shift+scroll workspace, drag app and edge popup"
jq -e '.barWidget.defaults.edgeGesture == false' "$ROOT/manifest.json" >/dev/null
jq -e '.barWidget.schema[] | select(.key == "edgeGesture") | .type == "boolean" and .defaultValue == false' "$ROOT/manifest.json" >/dev/null
grep -Fq 'readonly property bool edgeGestureEnabled' "$ROOT/BarWidget.qml"
grep -Fq 'root.setting("edgeGesture"' "$ROOT/BarWidget.qml"
grep -Fq 'Edge {' "$ROOT/BarWidget.qml"
grep -Fq 'id: edgeDetector' "$ROOT/BarWidget.qml"
grep -Fq 'property bool popupPeeking: false' "$ROOT/BarWidget.qml"
grep -Fq 'id: edgeLeaveTimer' "$ROOT/BarWidget.qml"
grep -Fq 'HoverHandler { id: popupHover }' "$ROOT/BarWidget.qml"
grep -Fq 'onReached: if (!root.popupOpen && root.edgeGestureEnabled)' "$ROOT/BarWidget.qml"
grep -Fq 'WheelHandler {' "$ROOT/BarWidget.qml"
grep -Fq 'PointerDevice.Mouse | PointerDevice.TouchPad' "$ROOT/BarWidget.qml"
grep -Fq 'root.handleBarWheel(event.angleDelta.y, event.modifiers)' "$ROOT/BarWidget.qml"
grep -Fq 'function handleBarWheel(delta, modifiers)' "$ROOT/BarWidget.qml"
grep -Fq 'Qt.ShiftModifier' "$ROOT/BarWidget.qml"
grep -Fq 'function switchWorkspace(step)' "$ROOT/BarWidget.qml"
grep -Fq 'Hyprland.dispatch("hl.dsp.focus({ workspace =' "$ROOT/BarWidget.qml"
grep -Fq 'm+1' "$ROOT/BarWidget.qml"
grep -Fq 'm-1' "$ROOT/BarWidget.qml"
grep -Fq 'function queueBarWheel(delta)' "$ROOT/BarWidget.qml"
grep -Fq 'id: wheelFallbackTimer' "$ROOT/BarWidget.qml"
grep -Fq 'property int popupDraggingIndex: 0' "$ROOT/BarWidget.qml"
grep -Fq 'property int popupDragTarget: 0' "$ROOT/BarWidget.qml"
grep -Fq 'function cancelPopupDrag()' "$ROOT/BarWidget.qml"
grep -Fq 'function updatePopupDragTarget(px, py)' "$ROOT/BarWidget.qml"
grep -Fq 'function moveAppToWorkspace(index, workspace)' "$ROOT/BarWidget.qml"
grep -Fq 'id: workspaceDropRow' "$ROOT/BarWidget.qml"
grep -Fq 'id: popupDragGhost' "$ROOT/BarWidget.qml"
grep -Fq 'onPositionChanged: function(mouse)' "$ROOT/BarWidget.qml"
grep -Fq 'root.moveAppToWorkspace(appRow.index, target)' "$ROOT/BarWidget.qml"
grep -Fq 'JSON.stringify({ workspace: ws })' "$ROOT/BarWidget.qml"
grep -Fq 'root.mutationArgs()' "$ROOT/BarWidget.qml"
grep -Fq 'popup.moveToWorkspace' "$ROOT/BarWidget.qml"
for I18N_FILE in "$ROOT"/i18n/*.json; do
  jq -e 'has("popup.moveToWorkspace")' "$I18N_FILE" >/dev/null
done
test -f "$ROOT/Edge.qml"
grep -Fq 'PanelWindow {' "$ROOT/Edge.qml"
grep -Fq 'WlrLayershell.namespace: "omarchy-workspace-launcher-edge"' "$ROOT/Edge.qml"
grep -Fq 'WlrLayershell.keyboardFocus: WlrKeyboardFocus.None' "$ROOT/Edge.qml"
grep -Fq 'interval: 1000' "$ROOT/Edge.qml"
grep -Fq 'signal reached()' "$ROOT/Edge.qml"
grep -Fq 'Edge.qml' "$ROOT/.github/workflows/validate.yml"
grep -Fq 'Edge.qml' "$ROOT/README.md"
grep -Fq 'edgeGesture' "$ROOT/README.md"
grep -Fq 'Shift+scroll' "$ROOT/README.md"
grep -Fq 'Drag an app row' "$ROOT/README.md"
grep -Fq 'Future 9' "$ROOT/CHANGELOG.md"
grep -Fq -- '- [x] 9. Extra bar gestures/interactions' "$ROOT/CHANGELOG.md"

echo "39) Test popup layout, status semantics and translation parity"
for I18N_FILE in "$ROOT/i18n/en.json" "$ROOT/i18n/es.json" "$ROOT/i18n/pt-BR.json"; do
  jq -e 'has("popup.launchCount") and has("popup.setupComplete") and has("popup.refresh") and has("popup.settings")' "$I18N_FILE" >/dev/null
done
test "$(jq -r 'keys | sort | join(" ")' "$ROOT/i18n/en.json")" = "$(jq -r 'keys | sort | join(" ")' "$ROOT/i18n/es.json")"
test "$(jq -r 'keys | sort | join(" ")' "$ROOT/i18n/en.json")" = "$(jq -r 'keys | sort | join(" ")' "$ROOT/i18n/pt-BR.json")"
grep -Fq 'popup.fittedContentWidth(root.wizardOpen ? Style.space(340) : Style.space(440))' "$ROOT/BarWidget.qml"
grep -Fq 'iconText: "󰑐"' "$ROOT/BarWidget.qml"
grep -Fq 'iconText: "󰒓"' "$ROOT/BarWidget.qml"
grep -Fq 'readonly property int setupMissingCount' "$ROOT/BarWidget.qml"
grep -Fq 'Style.space(18)' "$ROOT/BarWidget.qml"
grep -Fq 'Style.space(46)' "$ROOT/BarWidget.qml"
grep -Fq 'Style.space(76)' "$ROOT/BarWidget.qml"
grep -Fq 'readonly property bool revealed: appRowArea.containsMouse || appRow.selected' "$ROOT/BarWidget.qml"
grep -Fq 'return "#4ADE80"' "$ROOT/BarWidget.qml"
grep -Fq 'return "#FBBF24"' "$ROOT/BarWidget.qml"
grep -Fq 'return "#F87171"' "$ROOT/BarWidget.qml"
grep -Fq 'strings.t("popup.setupComplete")' "$ROOT/BarWidget.qml"
if grep -Fq 'strings.t("popup.setupComplete").arg' "$ROOT/BarWidget.qml"; then
  echo "popup.setupComplete must not repeat the x/y fraction" >&2
  exit 1
fi
grep -Fq '[1.6.0] - ' "$ROOT/CHANGELOG.md"

echo "40) Test session orchestration, snapshot, teardown, hooks, doctor fix and service IPC"
SESSION_CFG="$TMP/session-config"
SESSION_XDG="$TMP/session-xdg"
mkdir -p "$SESSION_XDG/hypr" "$SESSION_XDG/omarchy"
cat >"$SESSION_CFG" <<'EOF'
{
  "notify": false,
  "apps": [],
  "profiles": [{
    "name": "Work",
    "preCommand": ["/usr/bin/touch", "PRE_MARKER"],
    "postCommand": ["/usr/bin/touch", "POST_MARKER"],
    "autoSwitchOnMonitor": "HDMI-A-1",
    "apps": [{"name":"Window App","command":["/bin/true"],"class":"window.App","workspace":3,"delaySeconds":0.02,"waitForClass":"dependency.App"},{"name":"Title Window","command":["/bin/true"],"class":"title.App","matchTitle":"Target Title","workspace":4}]
  }]
}
EOF
sed -i "s|PRE_MARKER|$TMP/pre-hook|; s|POST_MARKER|$TMP/post-hook|" "$SESSION_CFG"
SESSION_PLAN="$(MOCK_CLIENTS='[{"class":"dependency.App","mapped":true}]' "$LAUNCH" --config "$SESSION_CFG" --profile Work --dry-run --lang en)"
jq -e '.plan[0].waitForClass == "dependency.App" and .plan[0].delaySeconds == 0.02' <<<"$SESSION_PLAN" >/dev/null
test ! -e "$TMP/pre-hook"
MOCK_CLIENTS='[{"class":"dependency.App","mapped":true}]' "$LAUNCH" --config "$SESSION_CFG" --profile Work --no-notify --lang en >/dev/null
test -f "$TMP/pre-hook"
SWITCH_OUT="$(XDG_STATE_HOME="$TMP/state" "$LAUNCH" --config "$SESSION_CFG" --switch-profile Work)"
jq -e '.activeProfile == "Work"' <<<"$SWITCH_OUT" >/dev/null

MOCK_CLIENTS='[{"address":"0xabc123","class":"window.App","title":"Window","mapped":true},{"address":"not-an-address","class":"window.App","mapped":true},{"address":"0xdef456","class":"other.App","mapped":true},{"address":"0xdef457","class":"title.App","title":"Target Title","mapped":true},{"address":"0xdef458","class":"title.App","title":"Other","mapped":true}]' \
  "$LAUNCH" --config "$SESSION_CFG" --profile Work --teardown --dry-run | jq -e '.plan | length == 2 and .[0].address == "0xabc123" and .[1].address == "0xdef457"' >/dev/null
: >"$MOCK_HYPRCTL_LOG"
MOCK_CLIENTS='[{"address":"0xabc123","class":"window.App","title":"Window","mapped":true},{"address":"not-an-address","class":"window.App","mapped":true}]' \
  "$LAUNCH" --config "$SESSION_CFG" --profile Work --teardown --no-notify >/dev/null
grep -Fqx -- 'dispatch closewindow address:0xabc123' "$MOCK_HYPRCTL_LOG"
! grep -Fq 'address:not-an-address' "$MOCK_HYPRCTL_LOG"
test -f "$TMP/post-hook"

# Hook failures must not leak hook arguments into notifications (or notify-send argv).
HOOK_FAIL_CFG="$TMP/hook-fail.json"
cat >"$HOOK_FAIL_CFG" <<'EOF'
{
  "notify": true,
  "preCommand": ["/bin/false", "SECRET_PRE_HOOK_TOKEN"],
  "apps": [{"name":"Hook App","command":["/bin/true"],"class":"hook.App","workspace":1}]
}
EOF
: >"$MOCK_NOTIFY_LOG"
set +e
"$LAUNCH" --config "$HOOK_FAIL_CFG" --lang en >/dev/null 2>&1
HOOK_PRE_EXIT=$?
set -e
test "$HOOK_PRE_EXIT" -eq 1
grep -Fq 'Setup hook preCommand (false) failed (exit 1).' "$MOCK_NOTIFY_LOG"
! grep -Fq 'SECRET_PRE_HOOK_TOKEN' "$MOCK_NOTIFY_LOG"
! grep -Fq '/bin/false' "$MOCK_NOTIFY_LOG"

HOOK_POST_FAIL_CFG="$TMP/hook-post-fail.json"
cat >"$HOOK_POST_FAIL_CFG" <<'EOF'
{
  "notify": true,
  "postCommand": ["/bin/false", "SECRET_POST_HOOK_TOKEN"],
  "apps": [{"name":"Hook App","command":["/bin/true"],"class":"hook.App","workspace":1}]
}
EOF
: >"$MOCK_NOTIFY_LOG"
set +e
MOCK_CLIENTS='[]' "$LAUNCH" --config "$HOOK_POST_FAIL_CFG" --teardown --lang en >/dev/null 2>&1
HOOK_POST_EXIT=$?
set -e
test "$HOOK_POST_EXIT" -eq 1
grep -Fq 'Setup hook postCommand (false) failed (exit 1).' "$MOCK_NOTIFY_LOG"
! grep -Fq 'SECRET_POST_HOOK_TOKEN' "$MOCK_NOTIFY_LOG"
! grep -Fq '/bin/false' "$MOCK_NOTIFY_LOG"

python3 -c 'import time; time.sleep(30)' &
SNAP_PID=$!
cat >"$TMP/snapshot-config.json" <<'EOF'
{"notify":false,"apps":[]}
EOF
SNAP_CLIENTS="[{\"address\":\"0x123abc\",\"pid\":$SNAP_PID,\"mapped\":true,\"class\":\"snapshot.App\",\"title\":\"Snapshot Window\",\"workspace\":{\"id\":7,\"name\":\"7\"}}]"
MOCK_CLIENTS="$SNAP_CLIENTS" "$GEN" --config "$TMP/snapshot-config.json" --snapshot-profile Captured >/dev/null
kill "$SNAP_PID" 2>/dev/null || true
wait "$SNAP_PID" 2>/dev/null || true
jq -e '.profiles[0].name == "Captured" and .profiles[0].apps[0].class == "snapshot.App" and .profiles[0].apps[0].workspace == 7 and (.profiles[0].apps[0].command | length > 0)' "$TMP/snapshot-config.json" >/dev/null
test "$(find "$TMP" -maxdepth 1 -name 'snapshot-config.json.bak.*' | wc -l)" -eq 1

DOCTOR_CFG="$SESSION_XDG/omarchy/workspace-launcher.json"
mkdir -p "$(dirname "$DOCTOR_CFG")"
cat >"$DOCTOR_CFG" <<'EOF'
{"notify":false,"apps":[{"name":"Doctor App","command":["/bin/true"],"class":"doctor.App","workspace":1}]}
EOF
printf 'old rules\n' >"$SESSION_XDG/hypr/workspace-launcher.lua"
printf 'return {}\n' >"$SESSION_XDG/hypr/hyprland.lua"
DOCTOR_BEFORE="$(XDG_CONFIG_HOME="$SESSION_XDG" "$GEN" --config "$DOCTOR_CFG" --doctor --json)"
jq -e '.checks[] | select(.name == "rules:file" and .status == "warning")' <<<"$DOCTOR_BEFORE" >/dev/null
DOCTOR_AFTER="$(XDG_CONFIG_HOME="$SESSION_XDG" "$LAUNCH" --config "$DOCTOR_CFG" --doctor --json --fix)"
jq -e '.ok == true and (.fixed | length == 2)' <<<"$DOCTOR_AFTER" >/dev/null
grep -Fq 'require("hypr.workspace-launcher")' "$SESSION_XDG/hypr/hyprland.lua"
test "$(find "$SESSION_XDG/hypr" -name 'workspace-launcher.lua.bak.*' | wc -l)" -eq 1
test "$(find "$SESSION_XDG/hypr" -name 'hyprland.lua.bak.*' | wc -l)" -eq 1

grep -Fq 'Socket {' "$ROOT/Service.qml"
grep -Fq '.socket2.sock' "$ROOT/Service.qml"
grep -Fq 'splitMarker: "\n"' "$ROOT/Service.qml"
grep -Fq 'notifyAction("switchProfile"' "$ROOT/Service.qml"
grep -Fq 'function togglePopup(): void' "$ROOT/Service.qml"
grep -Fq 'function doctor(): void' "$ROOT/Service.qml"
grep -Fq 'function launch(): void' "$ROOT/Service.qml"
grep -Fq 'function teardown(): void' "$ROOT/Service.qml"
grep -Fq 'function refreshStatus(): void' "$ROOT/Service.qml"
grep -Fq 'function subscribeActions(listener)' "$ROOT/ServiceLink.js"
grep -Fq 'function notifyAction(action, payload)' "$ROOT/ServiceLink.js"

echo "41) Test app icon status, focused-window capture, templates, reorder and Etapa 2 UI"
ICON_CFG="$TMP/icons.json"
cat >"$ICON_CFG" <<'EOF'
{"notify":false,"apps":[{"name":"Icon App","command":["/bin/true"],"class":"icon.App","workspace":1,"icon":"utilities-terminal"}]}
EOF
ICON_STATUS="$(MOCK_CLIENTS='[]' "$LAUNCH" --config "$ICON_CFG" --status)"
jq -e '.[0].icon == "utilities-terminal"' <<<"$ICON_STATUS" >/dev/null
cat >"$DESK_DATA_HOME/applications/icon-app.desktop" <<'EOF'
[Desktop Entry]
Type=Application
Name=Icon App
Exec=/bin/true
StartupWMClass=icon.App
Icon=accessories-calculator
EOF
cat >"$TMP/icon-discovery.json" <<'EOF'
{"notify":false,"apps":[{"name":"Icon App","command":["/bin/true"],"class":"icon.App","workspace":1}]}
EOF
ICON_DISCOVERY_STATUS="$(HOME="$DESK_HOME" XDG_DATA_HOME="$DESK_DATA_HOME" XDG_DATA_DIRS="$DESK_DATA_DIR" MOCK_CLIENTS='[]' "$LAUNCH" --config "$TMP/icon-discovery.json" --status)"
jq -e '.[0].icon == "accessories-calculator"' <<<"$ICON_DISCOVERY_STATUS" >/dev/null

ORDER_CFG="$TMP/order.json"
cat >"$ORDER_CFG" <<'EOF'
{"notify":false,"apps":[{"name":"First","command":["/bin/true"],"class":"first.App","workspace":1},{"name":"Second","command":["/bin/true"],"class":"second.App","workspace":2}]}
EOF
"$GEN" --config "$ORDER_CFG" --move-app 2 --direction up >/dev/null
jq -e '.apps[0].name == "Second" and .apps[1].name == "First"' "$ORDER_CFG" >/dev/null
test "$(find "$TMP" -maxdepth 1 -name 'order.json.bak.*' | wc -l)" -eq 1
"$GEN" --config "$ORDER_CFG" --merge-template minimal >/dev/null
jq -e '.apps | length == 4' "$ORDER_CFG" >/dev/null
test "$(find "$TMP" -maxdepth 1 -name 'order.json.bak.*' | wc -l)" -eq 2

python3 -c 'import time; time.sleep(30)' &
CAPTURE_PID=$!
CAPTURED="$(MOCK_CLIENTS="{\"address\":\"0x123abc\",\"pid\":$CAPTURE_PID,\"mapped\":true,\"class\":\"capture.App\",\"title\":\"Capture title\",\"workspace\":{\"id\":6,\"name\":\"6\"}}" "$GEN" --capture-window)"
kill "$CAPTURE_PID" 2>/dev/null || true
wait "$CAPTURE_PID" 2>/dev/null || true
jq -e '.class == "capture.App" and .workspace == 6 and .matchTitle == "Capture title" and (.command | length > 0)' <<<"$CAPTURED" >/dev/null

grep -Fq 'function activatePopupApp(app)' "$ROOT/BarWidget.qml"
grep -Fq 'Quickshell.iconPath(value, true)' "$ROOT/BarWidget.qml"
grep -Fq 'function startSnapshotProfile()' "$ROOT/Settings.qml"
grep -Fq 'function runDoctor(fix)' "$ROOT/Settings.qml"
grep -Fq 'settings.mergeTemplate' "$ROOT/Settings.qml"
grep -Fq 'settings.captureWindow' "$ROOT/Settings.qml"
grep -Fq 'statusText:' "$ROOT/BarWidget.qml"

FOCUS_CFG="$TMP/focus-app.json"
cat >"$FOCUS_CFG" <<'EOF'
{"notify":false,"apps":[{"name":"Focus App","command":["/bin/true"],"class":"focus.App","workspace":7}]}
EOF
: >"$MOCK_HYPRCTL_LOG"
MOCK_CLIENTS='[{"address":"0x123abc","class":"focus.App","mapped":true,"workspace":{"id":2,"name":"2"}},{"address":"not-an-address","class":"focus.App","mapped":true,"workspace":{"id":7,"name":"7"}}]' \
  "$LAUNCH" --config "$FOCUS_CFG" --app "Focus App" --focus --no-notify >/dev/null
grep -Fq -- 'dispatch hl.dsp.focus({ window = "address:0x123abc" })' "$MOCK_HYPRCTL_LOG"
! grep -Fq -- 'address:not-an-address' "$MOCK_HYPRCTL_LOG"
grep -Fq 'root.launcherCommand(["--app", String(app.name || ""), "--focus"])' "$ROOT/BarWidget.qml"

echo "42) Test layout snapshots/rules, portable profiles and AC power policy"
LAYOUT_CFG="$TMP/layout.json"
LAYOUT_CLIENT='[{"address":"0xabc123","pid":1,"mapped":true,"class":"layout.App","title":"Layout App","workspace":{"id":4,"name":"4"},"monitor":0,"floating":true,"size":[1280,800],"at":[120,80],"fullscreen":2}]'
LAYOUT_MONITORS='[{"id":0,"name":"eDP-1"},{"id":1,"name":"HDMI-A-1"}]'
python3 -c 'import time; time.sleep(30)' &
LAYOUT_PID=$!
LAYOUT_CLIENT="${LAYOUT_CLIENT/\"pid\":1/\"pid\":$LAYOUT_PID}"
MOCK_CLIENTS="$LAYOUT_CLIENT" MOCK_MONITORS="$LAYOUT_MONITORS" "$GEN" --config "$LAYOUT_CFG" --snapshot-profile Layout >/dev/null
kill "$LAYOUT_PID" 2>/dev/null || true
wait "$LAYOUT_PID" 2>/dev/null || true
jq -e '.profiles[0].apps[0] | .monitor == "eDP-1" and .floating == true and .size == [1280,800] and .move == [120,80] and .fullscreen == 2' "$LAYOUT_CFG" >/dev/null
LAYOUT_LUA="$("$GEN" --config "$LAYOUT_CFG" --preview)"
grep -Fq 'monitor = "eDP-1"' <<<"$LAYOUT_LUA"
grep -Fq 'float = true' <<<"$LAYOUT_LUA"
grep -Fq 'size = { 1280, 800 }' <<<"$LAYOUT_LUA"
grep -Fq 'move = { 120, 80 }' <<<"$LAYOUT_LUA"
grep -Fq 'fullscreen = true' <<<"$LAYOUT_LUA"
if command -v luac >/dev/null 2>&1; then printf '%s\n' "$LAYOUT_LUA" >"$TMP/layout.lua"; luac -p "$TMP/layout.lua"; fi

PORTABLE_CFG="$TMP/portable-source.json"
cat >"$PORTABLE_CFG" <<'EOF'
{"notify":false,"profiles":[{"name":"Portable","requireAC":true,"apps":[{"name":"Portable App","command":["/home/ltm/bin/portable-wrapper","--arg"],"class":"portable.App","workspace":3,"floating":true,"size":[900,700]}]}]}
EOF
PORTABLE_FILE="$TMP/portable-profile.json"
"$GEN" --config "$PORTABLE_CFG" --export-profile Portable --output "$PORTABLE_FILE" >/dev/null
jq -e '.format == "omarchy-workspace-launcher-profile" and .schemaVersion == 1 and .profile.apps[0].command[0] == "portable-wrapper" and .profile.requireAC == true' "$PORTABLE_FILE" >/dev/null
IMPORT_CFG="$TMP/portable-destination.json"
"$GEN" --config "$IMPORT_CFG" --import-profile "$PORTABLE_FILE" --profile-name Imported >/dev/null
jq -e '.profiles[0].name == "Imported" and .profiles[0].apps[0].command[0] == "portable-wrapper"' "$IMPORT_CFG" >/dev/null
if "$GEN" --config "$IMPORT_CFG" --import-profile "$PORTABLE_FILE" --profile-name Imported >/dev/null 2>&1; then exit 1; fi
"$GEN" --config "$IMPORT_CFG" --import-profile "$PORTABLE_FILE" --profile-name Imported --force >/dev/null
test "$(find "$TMP" -maxdepth 1 -name 'portable-destination.json.bak.*' | wc -l)" -eq 1

POWER_DIR="$TMP/power"
mkdir -p "$POWER_DIR/AC"
printf 'Mains\n' >"$POWER_DIR/AC/type"
printf '0\n' >"$POWER_DIR/AC/online"
POWER_CFG="$TMP/power-config.json"
cat >"$POWER_CFG" <<'EOF'
{"notify":false,"requireAC":true,"apps":[{"name":"Power App","command":["/bin/true"],"class":"power.App","workspace":1}]}
EOF
POWER_STATUS="$(OMARCHY_WL_POWER_SUPPLY_DIR="$POWER_DIR" MOCK_CLIENTS='[]' "$LAUNCH" --config "$POWER_CFG" --status)"
jq -e '.[0].onAC == false and .[0].requireAC == true and .[0].batteryBlocked == true' <<<"$POWER_STATUS" >/dev/null
set +e
OMARCHY_WL_POWER_SUPPLY_DIR="$POWER_DIR" "$LAUNCH" --config "$POWER_CFG" >/dev/null 2>&1
POWER_EXIT=$?
set -e
test "$POWER_EXIT" -eq 2
OMARCHY_WL_POWER_SUPPLY_DIR="$POWER_DIR" "$LAUNCH" --config "$POWER_CFG" --force-battery --dry-run | jq -e '.plan | length == 1' >/dev/null
OMARCHY_WL_POWER_SUPPLY_DIR="$POWER_DIR" "$LAUNCH" --config "$POWER_CFG" --force-battery --no-notify >/dev/null
printf '1\n' >"$POWER_DIR/AC/online"
POWER_STATUS="$(OMARCHY_WL_POWER_SUPPLY_DIR="$POWER_DIR" MOCK_CLIENTS='[]' "$LAUNCH" --config "$POWER_CFG" --status)"
jq -e '.[0].onAC == true and .[0].batteryBlocked == false' <<<"$POWER_STATUS" >/dev/null
grep -Fq 'root.batteryBlocked' "$ROOT/BarWidget.qml"
grep -Fq 'function exportSelectedProfile()' "$ROOT/Settings.qml"
grep -Fq 'function importPortableProfile()' "$ROOT/Settings.qml"
grep -Fq 'settings.requireAC' "$ROOT/Settings.qml"

echo "43) Test keyboard menu actions, native selector fallback and AUR metadata"
MENU_PLUGIN="$TMP/menu-plugin"
mkdir -p "$MENU_PLUGIN/bin"
MENU_ACTION_LOG="$TMP/menu-actions.log"
export MENU_ACTION_LOG
cat >"$MENU_PLUGIN/bin/launch-setup" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$MENU_ACTION_LOG"
if [[ " $* " == *" --status "* ]]; then
  printf '[{"name":"Menu App","status":"open","onAC":true,"batteryBlocked":false}]\n'
fi
EOF
cat >"$MENU_PLUGIN/bin/generate-hypr-rules" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$MENU_ACTION_LOG"
EOF
chmod +x "$MENU_PLUGIN/bin/launch-setup" "$MENU_PLUGIN/bin/generate-hypr-rules"
MENU_CONFIG="$XDG_CONFIG_HOME/omarchy/workspace-launcher.json"
cat >"$MENU_CONFIG" <<'EOF'
{"defaultProfile":"Work","profiles":[{"name":"Work","apps":[{"name":"Menu App","command":["/bin/true"],"class":"menu.App","workspace":1}]}]}
EOF
MENU_LIST="$("$ROOT/bin/workspace-launcher-menu" --plugin-dir "$MENU_PLUGIN" --list)"
jq -e '.activeProfile == "Work" and .profiles[0].open == 1 and any(.actions[]; .action == "profile:Work")' <<<"$MENU_LIST" >/dev/null
"$ROOT/bin/workspace-launcher-menu" --plugin-dir "$MENU_PLUGIN" --action profile:Work
grep -Fq -- '--switch-profile Work' "$MENU_ACTION_LOG"
set +e
"$ROOT/bin/workspace-launcher-menu" --plugin-dir "$MENU_PLUGIN" --action invalid >/dev/null 2>&1
MENU_BAD_EXIT=$?
set -e
test "$MENU_BAD_EXIT" -eq 2

MENU_BIND_CFG="$TMP/menu-bind.json"
cat >"$MENU_BIND_CFG" <<'EOF'
{"notify":false,"menuKeybind":"SUPER + SHIFT + M","apps":[{"name":"Menu App","command":["/bin/true"],"class":"menu.App","workspace":1}]}
EOF
MENU_BIND_LUA="$("$GEN" --config "$MENU_BIND_CFG" --menu-bind 'SUPER + ALT + M' --preview)"
grep -Fq 'o.bind("SUPER + ALT + M", "Workspace Launcher Menu"' <<<"$MENU_BIND_LUA"
grep -Fq 'bin/workspace-launcher-menu' <<<"$MENU_BIND_LUA"
grep -Fq -- '--config' <<<"$MENU_BIND_LUA"
bash -n "$ROOT/packaging/aur/PKGBUILD"
grep -Fq 'install -m 644 lib/*.py "${plugin_dir}/lib/"' "$ROOT/packaging/aur/PKGBUILD"
grep -Eq '^_commit=[0-9a-f]{40}$' "$ROOT/packaging/aur/PKGBUILD"
grep -Fq 'source=("${url}/archive/${_commit}.tar.gz")' "$ROOT/packaging/aur/PKGBUILD"
grep -Fq 'cd "${srcdir}/omarchy-workspace-launcher-${_commit}"' "$ROOT/packaging/aur/PKGBUILD"
grep -Eq "^sha256sums=\('[0-9a-f]{64}'\)$" "$ROOT/packaging/aur/PKGBUILD"
! grep -Fq 'SKIP' "$ROOT/packaging/aur/PKGBUILD"
! grep -Fq '#tag=' "$ROOT/packaging/aur/PKGBUILD"
PKG_COMMIT="$(sed -n 's/^_commit=//p' "$ROOT/packaging/aur/PKGBUILD")"
PKG_SUM="$(sed -n "s/^sha256sums=('\([0-9a-f]\{64\}\)')\$/\1/p" "$ROOT/packaging/aur/PKGBUILD")"
test -n "$PKG_COMMIT"
test -n "$PKG_SUM"
grep -Fq "pkgver = $(jq -r '.version' "$ROOT/manifest.json")" "$ROOT/packaging/aur/.SRCINFO"
grep -Fq "source = https://github.com/lucasthalesmaxi-hub/omarchy-workspace-launcher/archive/${PKG_COMMIT}.tar.gz" "$ROOT/packaging/aur/.SRCINFO"
grep -Fq "sha256sums = ${PKG_SUM}" "$ROOT/packaging/aur/.SRCINFO"
! grep -Fq 'SKIP' "$ROOT/packaging/aur/.SRCINFO"
! grep -Fq '#tag=' "$ROOT/packaging/aur/.SRCINFO"
grep -Fq 'omarchy plugin enable ltm.workspace-launcher' "$ROOT/packaging/aur/README.md"

echo "44) Test popup UI layout and i18n text-fit metrics"
python3 "$ROOT/tests/test_ui.py"

echo "45) Test live UI capture privacy guards"
python3 "$ROOT/tests/test_ui_capture.py"

echo "46) Test workspace preview facts, layout toggle and attribution"
WS_MOCK="$TMP/ws-mockbin"
WS_STATE="$TMP/ws-state"
WS_LAYOUTS="$WS_STATE/omarchy/workspace-layouts"
mkdir -p "$WS_MOCK" "$WS_STATE"
export WS_HYPR_LOG="$TMP/ws-hypr.log"
export WS_EVAL_LOG="$TMP/ws-eval.log"
export WS_SHELL_LOG="$TMP/ws-shell.log"
: >"$WS_HYPR_LOG"
: >"$WS_EVAL_LOG"
: >"$WS_SHELL_LOG"
cat >"$WS_MOCK/hyprctl" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$WS_HYPR_LOG"
if [ "${WS_GARBAGE:-0}" = "1" ]; then
  printf 'not json\n'
  exit 0
fi
if [ "$1" = "eval" ]; then
  printf '%s\n' "${2:-}" >>"$WS_EVAL_LOG"
  if [ "${WS_EVAL_FAIL:-0}" = "1" ]; then
    printf 'mock eval failure\n' >&2
    exit 1
  fi
  printf 'ok\n'
  exit 0
fi
emit_option() {
  case "$1" in
    general:layout) printf '{"option":"general:layout","str":"%s","set":true}\n' "${WS_OPT_LAYOUT:-dwindle}" ;;
    general:gaps_in) printf '{"option":"general:gaps_in","css":"%s","set":true}\n' "${WS_OPT_GAPS_IN:-5 5 5 5}" ;;
    general:gaps_out) printf '{"option":"general:gaps_out","css":"%s","set":true}\n' "${WS_OPT_GAPS_OUT:-10 10 10 10}" ;;
    general:border_size) printf '{"option":"general:border_size","int":%s,"set":true}\n' "${WS_OPT_BORDER:-2}" ;;
    decoration:rounding) printf '{"option":"decoration:rounding","int":%s,"set":true}\n' "${WS_OPT_ROUNDING:-0}" ;;
    master:mfact) printf '{"option":"master:mfact","float":%s,"set":true}\n' "${WS_OPT_MFACT:-0.55}" ;;
    scrolling:column_width) printf '{"option":"scrolling:column_width","float":%s,"set":true}\n' "${WS_OPT_COLW:-0.49}" ;;
    *) printf '{"option":"%s","str":"","set":false}\n' "$1" ;;
  esac
}
case "$*" in
  "monitors -j") printf '%s\n' "$WS_MONITORS_JSON" ;;
  "workspaces -j") printf '%s\n' "$WS_WORKSPACES_JSON" ;;
  "activeworkspace -j") printf '%s\n' "$WS_ACTIVE_JSON" ;;
  "clients -j") printf '%s\n' "$WS_CLIENTS_JSON" ;;
  "-j --batch "*)
    for opt in general:layout scrolling:column_width general:gaps_in general:gaps_out general:border_size decoration:rounding master:mfact; do
      emit_option "$opt"
    done
    ;;
  "getoption "*)
    emit_option "$2"
    ;;
  *) printf '[]\n' ;;
esac
EOF
cat >"$WS_MOCK/omarchy-shell" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$WS_SHELL_LOG"
exit 0
EOF
chmod +x "$WS_MOCK/hyprctl" "$WS_MOCK/omarchy-shell"
export PATH="$WS_MOCK:$PATH"
export XDG_STATE_HOME="$WS_STATE"
export WS_MONITORS_JSON='[{"name":"DP-1","width":2560,"height":1440,"scale":2.0,"reserved":[30,0,40,0],"focused":false},{"name":"eDP-1","width":1920,"height":1080,"scale":1.25,"reserved":[0,28,0,0],"focused":true}]'
export WS_WORKSPACES_JSON='[{"id":1,"tiledLayout":"dwindle","windows":2,"monitor":"eDP-1"},{"id":2,"tiledLayout":"dwindle","windows":1,"monitor":"eDP-1"},{"id":12,"tiledLayout":"scrolling","windows":0,"monitor":"eDP-1"},{"id":-99,"tiledLayout":"dwindle","windows":1,"monitor":""},{"id":true,"tiledLayout":"dwindle","windows":1,"monitor":""}]'
export WS_ACTIVE_JSON='{"id":2,"name":"2"}'
export WS_CLIENTS_JSON='[
  {"address":"0xaaa1","class":"kitty","initialClass":"kitty","title":"Terminal\nOne","workspace":{"id":1,"name":"1"},"floating":false,"fullscreen":0,"monitor":0,"mapped":true,"hidden":false},
  {"address":"0xaaa2","class":"firefox","initialClass":"Firefox","title":"<b>Docs</b>","workspace":{"id":1,"name":"1"},"floating":false,"fullscreen":0,"monitor":0,"mapped":false,"hidden":false},
  {"address":"0xaaa3","class":"pavucontrol","initialClass":"pavucontrol","title":"Volume","workspace":{"id":2,"name":"2"},"floating":true,"fullscreen":2,"monitor":0,"mapped":true,"hidden":false},
  {"address":"0xaaa4","class":"code","initialClass":"code","title":"main.py","workspace":{"id":12,"name":"12"},"floating":false,"fullscreen":0,"monitor":0,"mapped":true,"hidden":false},
  {"address":"0xaaa5","class":"special","initialClass":"special","title":"Special","workspace":{"id":-99,"name":"special:scratch"},"floating":false,"fullscreen":0,"monitor":0,"mapped":true,"hidden":false},
  {"address":"not-an-address","class":"badaddr","initialClass":"badaddr","title":"Bad Address","workspace":{"id":1,"name":"1"},"floating":false},
  "garbage-entry",
  {"class":42,"title":123,"workspace":"oops","floating":"yes","fullscreen":99,"monitor":999},
  {"address":"0xAAA8","class":"Zed","initialClass":"zed","title":"Editor","workspace":{"id":1,"name":"1"},"floating":false,"fullscreen":0,"monitor":0,"mapped":true,"hidden":false}
]'
export WS_OPT_LAYOUT=dwindle
export WS_OPT_GAPS_IN='7 5 5 5'
export WS_OPT_GAPS_OUT='12 12 12 12'
export WS_OPT_BORDER=3
export WS_OPT_ROUNDING=8
export WS_OPT_MFACT=0.62
export WS_OPT_COLW=0.55

WS_FACTS="$("$LAUNCH" --workspace-facts)"
jq -e '
  .available == true
  and .layout == "dwindle"
  and .defaultMode == "dwindle"
  and .gapsIn == 7 and .gapsOut == 12 and .borderSize == 3 and .rounding == 8
  and .mfact == 0.62 and .columnWidth == 0.55
  and .activeWorkspace == 2
  and .monitor == {"name":"eDP-1","width":1920,"height":1080,"scale":1.25,"reserved":[0,28,0,0],"focused":true}
  and (.workspaces | keys | length) == 11
  and (.workspaces | has("12") and has("3") and (has("-99") | not))
  and .workspaces["1"] == {"mode":"dwindle","saved":"","layout":"dwindle","windows":2,"exists":true,"monitor":"eDP-1"}
  and .workspaces["12"].exists == true
  and .workspaces["12"].windows == 0
  and .workspaces["3"].exists == false
  and (.clients | length) == 8
  and ([.clients[] | select(.address == "0xaaa1")][0] | .class == "kitty" and .initialClass == "kitty" and .title == "Terminal One" and .workspace == 1 and .workspaceName == "1" and .floating == false and .mapped == true)
  and ([.clients[] | select(.address == "0xaaa2")][0] | .title == "<b>Docs</b>" and .initialClass == "Firefox" and .mapped == false)
  and ([.clients[] | select(.address == "0xaaa3")][0] | .workspace == 2 and .floating == true and .fullscreen == 2)
  and ([.clients[] | select(.address == "0xaaa4")][0] | .workspace == 12 and .workspaceName == "12")
  and ([.clients[] | select(.address == "0xaaa5")][0] | .workspace == -1 and .workspaceName == "special:scratch")
  and ([.clients[] | select(.class == "badaddr")][0] | .address == "")
  and ([.clients[] | select(.class == "" and .title == "")][0] | .address == "" and .workspace == -1 and .fullscreen == 3 and .monitor == 99 and .floating == false and .mapped == true)
' <<<"$WS_FACTS" >/dev/null
grep -Fq -- '-j --batch' "$WS_HYPR_LOG"
grep -Fq 'monitors -j' "$WS_HYPR_LOG"
grep -Fq 'workspaces -j' "$WS_HYPR_LOG"
grep -Fq 'activeworkspace -j' "$WS_HYPR_LOG"
grep -Fq 'clients -j' "$WS_HYPR_LOG"
test ! -e "$WS_STATE/omarchy-workspace-launcher"

mkdir -p "$WS_LAYOUTS"
printf 'return { default = "floating" }\n' >"$WS_LAYOUTS/default.lua"
printf 'o.workspace_mode({ workspace = "1", mode = "scrolling" })\n' >"$WS_LAYOUTS/1.lua"
printf 'return { tiled = "dwindle" }\n' >"$WS_LAYOUTS/2.lua"
WS_FACTS_SAVED="$("$LAUNCH" --workspace-facts)"
jq -e '
  .defaultMode == "floating"
  and .workspaces["1"].mode == "scrolling" and .workspaces["1"].saved == "scrolling"
  and .workspaces["2"].mode == "floating" and .workspaces["2"].saved == ""
  and .workspaces["12"].mode == "floating"
  and .workspaces["3"].mode == "floating"
' <<<"$WS_FACTS_SAVED" >/dev/null
rm "$WS_LAYOUTS/default.lua"
WS_FACTS_LEGACY="$("$LAUNCH" --workspace-facts)"
jq -e '
  .defaultMode == "dwindle"
  and .workspaces["1"].mode == "scrolling" and .workspaces["1"].saved == "scrolling"
  and .workspaces["2"].mode == "dwindle" and .workspaces["2"].saved == ""
  and .workspaces["12"].mode == "scrolling"
  and .workspaces["3"].mode == "dwindle"
' <<<"$WS_FACTS_LEGACY" >/dev/null

rm -rf "$WS_STATE/omarchy"
WS_CLAMP_FACTS="$(WS_OPT_LAYOUT='../evil' WS_OPT_GAPS_IN='-4 5' WS_OPT_GAPS_OUT='abc 1' WS_OPT_BORDER=null WS_OPT_ROUNDING=999 WS_OPT_MFACT=5 WS_OPT_COLW=0.01 WS_ACTIVE_JSON='{"id":-5}' WS_MONITORS_JSON='[{"name":"DP-1","width":"bad","height":100,"scale":0,"reserved":[99999,-5,"x",7],"focused":false}]' WS_WORKSPACES_JSON='[]' WS_CLIENTS_JSON='[]' "$LAUNCH" --workspace-facts)"
jq -e '
  .available == true
  and .layout == "dwindle" and .defaultMode == "dwindle"
  and .gapsIn == 0 and .gapsOut == 10 and .borderSize == 2 and .rounding == 64
  and .mfact == 0.9 and .columnWidth == 0.1
  and .activeWorkspace == 0
  and .monitor == {"name":"DP-1","width":1920,"height":200,"scale":0.25,"reserved":[4096,0,0,7],"focused":false}
  and (.workspaces | keys | length) == 10
  and .clients == []
' <<<"$WS_CLAMP_FACTS" >/dev/null
WS_GARBAGE_FACTS="$(WS_GARBAGE=1 "$LAUNCH" --workspace-facts)"
jq -e '
  .available == false and .layout == "dwindle" and .defaultMode == "dwindle"
  and .gapsIn == 5 and .gapsOut == 10 and .borderSize == 2 and .rounding == 0
  and .mfact == 0.55 and .columnWidth == 0.49 and .activeWorkspace == 0
  and .monitor == {"name":"","width":1920,"height":1080,"scale":1,"reserved":[0,0,0,0],"focused":false}
  and (.workspaces | keys | length) == 10 and .workspaces["1"].mode == "dwindle"
  and .clients == []
' <<<"$WS_GARBAGE_FACTS" >/dev/null
LONG_TITLE="$(printf 'x%.0s' $(seq 1 230))"
WS_LONG_FACTS="$(jq -cn --arg long "$LONG_TITLE" '[{"address":"0xbbb1","class":"long.app","title":$long,"workspace":{"id":1}},{"class":"missing","workspace":{"id":3},"monitor":-7,"fullscreen":-3,"floating":true}]' | { read -r LONG_CLIENTS; WS_CLIENTS_JSON="$LONG_CLIENTS" "$LAUNCH" --workspace-facts; })"
jq -e --arg long "$(printf 'x%.0s' $(seq 1 200))" '
  (.clients | length) == 2
  and .clients[0].title == $long and (.clients[0].title | length) == 200
  and .clients[1].class == "missing" and .clients[1].workspace == 3
  and .clients[1].monitor == -1 and .clients[1].fullscreen == 0 and .clients[1].floating == true
' <<<"$WS_LONG_FACTS" >/dev/null

rm -rf "$WS_STATE/omarchy"
: >"$WS_EVAL_LOG"
: >"$WS_SHELL_LOG"
WS_SET_OUT="$("$LAUNCH" --set-workspace-layout 3 floating)"
jq -e '.workspace == 3 and .mode == "floating" and .changed == true and .saved == true and .defaultMode == "dwindle"' <<<"$WS_SET_OUT" >/dev/null
test -f "$WS_LAYOUTS/3.lua"
test "$(cat "$WS_LAYOUTS/3.lua")" = 'o.workspace_mode({ workspace = "3", mode = "floating" })'
test "$(stat -c '%a' "$WS_LAYOUTS/3.lua")" = '644'
test "$(cat "$WS_EVAL_LOG")" = 'o.workspace_mode({ workspace = "3", mode = "floating" })'
grep -Fq -- '-q omarchy.workspaces refresh' "$WS_SHELL_LOG"
grep -Fq -- '-q omarchy.dock refresh' "$WS_SHELL_LOG"
test "$(wc -l <"$WS_SHELL_LOG")" -eq 2
WS_SET_FACTS="$("$LAUNCH" --workspace-facts)"
jq -e '.workspaces["3"].mode == "floating" and .workspaces["3"].saved == "floating"' <<<"$WS_SET_FACTS" >/dev/null
test ! -e "$WS_STATE/omarchy-workspace-launcher"

: >"$WS_EVAL_LOG"
: >"$WS_SHELL_LOG"
WS_NOOP_OUT="$("$LAUNCH" --set-workspace-layout 3 floating)"
jq -e '.workspace == 3 and .mode == "floating" and .changed == false and .saved == true and .defaultMode == "dwindle"' <<<"$WS_NOOP_OUT" >/dev/null
test ! -s "$WS_EVAL_LOG"
test ! -s "$WS_SHELL_LOG"

printf 'KEEP\n' >"$TMP/ws-link-target.lua"
rm "$WS_LAYOUTS/3.lua"
ln -s "$TMP/ws-link-target.lua" "$WS_LAYOUTS/3.lua"
: >"$WS_EVAL_LOG"
: >"$WS_SHELL_LOG"
WS_SYMLINK_OUT="$("$LAUNCH" --set-workspace-layout 3 scrolling)"
jq -e '.changed == true and .saved == true and .mode == "scrolling"' <<<"$WS_SYMLINK_OUT" >/dev/null
test ! -L "$WS_LAYOUTS/3.lua"
test "$(cat "$WS_LAYOUTS/3.lua")" = 'o.workspace_mode({ workspace = "3", mode = "scrolling" })'
test "$(cat "$TMP/ws-link-target.lua")" = 'KEEP'
grep -Fq -- '-q omarchy.workspaces refresh' "$WS_SHELL_LOG"

: >"$WS_EVAL_LOG"
: >"$WS_SHELL_LOG"
WS_DEFAULT_OUT="$("$LAUNCH" --set-workspace-layout 3 dwindle)"
jq -e '.workspace == 3 and .mode == "dwindle" and .changed == true and .saved == false and .defaultMode == "dwindle"' <<<"$WS_DEFAULT_OUT" >/dev/null
test ! -e "$WS_LAYOUTS/3.lua"
grep -Fq 'o.workspace_mode({ workspace = "3", mode = "dwindle" })' "$WS_EVAL_LOG"
grep -Fq -- '-q omarchy.dock refresh' "$WS_SHELL_LOG"

printf 'o.workspace_mode({ workspace = "3", mode = "scrolling" })\n' >"$TMP/ws-link-target.lua"
ln -s "$TMP/ws-link-target.lua" "$WS_LAYOUTS/3.lua"
: >"$WS_EVAL_LOG"
: >"$WS_SHELL_LOG"
WS_SYMLINK_RM="$("$LAUNCH" --set-workspace-layout 3 dwindle)"
jq -e '.changed == true and .saved == false' <<<"$WS_SYMLINK_RM" >/dev/null
test ! -e "$WS_LAYOUTS/3.lua"
test ! -L "$WS_LAYOUTS/3.lua"
grep -Fq 'o.workspace_mode({ workspace = "3", mode = "scrolling" })' "$TMP/ws-link-target.lua"

printf 'return { default = "floating" }\n' >"$WS_LAYOUTS/default.lua"
: >"$WS_EVAL_LOG"
: >"$WS_SHELL_LOG"
WS_DEFAULT_NOOP="$("$LAUNCH" --set-workspace-layout 4 floating)"
jq -e '.workspace == 4 and .mode == "floating" and .changed == false and .saved == false and .defaultMode == "floating"' <<<"$WS_DEFAULT_NOOP" >/dev/null
test ! -s "$WS_EVAL_LOG"
WS_DEFAULT_SET="$("$LAUNCH" --set-workspace-layout 4 dwindle)"
jq -e '.changed == true and .saved == true and .defaultMode == "floating"' <<<"$WS_DEFAULT_SET" >/dev/null
test -f "$WS_LAYOUTS/4.lua"
test "$(cat "$WS_LAYOUTS/4.lua")" = 'o.workspace_mode({ workspace = "4", mode = "dwindle" })'
WS_DEFAULT_BACK="$("$LAUNCH" --set-workspace-layout 4 floating)"
jq -e '.changed == true and .saved == false and .defaultMode == "floating"' <<<"$WS_DEFAULT_BACK" >/dev/null
test ! -e "$WS_LAYOUTS/4.lua"
rm "$WS_LAYOUTS/default.lua"

: >"$WS_EVAL_LOG"
: >"$WS_SHELL_LOG"
set +e
WS_FAIL_OUT="$(WS_EVAL_FAIL=1 "$LAUNCH" --set-workspace-layout 5 scrolling 2>"$TMP/ws-fail.err")"
WS_FAIL_EXIT=$?
set -e
test "$WS_FAIL_EXIT" -eq 1
jq -e '.error == "apply_failed" and .workspace == 5 and .mode == "scrolling" and (.detail | length) > 0' <<<"$WS_FAIL_OUT" >/dev/null
test ! -e "$WS_LAYOUTS/5.lua"
test ! -s "$WS_SHELL_LOG"
printf 'o.workspace_mode({ workspace = "5", mode = "floating" })\n' >"$WS_LAYOUTS/5.lua"
: >"$WS_SHELL_LOG"
set +e
WS_FAIL_KEEP="$(WS_EVAL_FAIL=1 "$LAUNCH" --set-workspace-layout 5 scrolling)"
WS_FAIL_KEEP_EXIT=$?
set -e
test "$WS_FAIL_KEEP_EXIT" -eq 1
jq -e '.error == "apply_failed"' <<<"$WS_FAIL_KEEP" >/dev/null
test "$(cat "$WS_LAYOUTS/5.lua")" = 'o.workspace_mode({ workspace = "5", mode = "floating" })'
test ! -s "$WS_SHELL_LOG"

NO_HYPR_DIR="$TMP/ws-nohyp-bin"
mkdir -p "$NO_HYPR_DIR"
ln -s "$(command -v python3)" "$NO_HYPR_DIR/python3"
set +e
WS_NOHYPR_FACTS="$(PATH="$NO_HYPR_DIR" "$LAUNCH" --workspace-facts)"
WS_NOHYPR_FACTS_EXIT=$?
WS_NOHYPR_OUT="$(PATH="$NO_HYPR_DIR" "$LAUNCH" --set-workspace-layout 6 floating)"
WS_NOHYPR_EXIT=$?
set -e
test "$WS_NOHYPR_FACTS_EXIT" -eq 0
jq -e '.available == false and .clients == []' <<<"$WS_NOHYPR_FACTS" >/dev/null
test "$WS_NOHYPR_EXIT" -eq 1
jq -e '.error == "hyprctl_unavailable"' <<<"$WS_NOHYPR_OUT" >/dev/null
test ! -e "$WS_LAYOUTS/6.lua"

rm -rf "$WS_LAYOUTS"
OUTSIDE_DIR="$TMP/ws-outside"
mkdir -p "$OUTSIDE_DIR"
ln -s "$OUTSIDE_DIR" "$WS_LAYOUTS"
: >"$WS_EVAL_LOG"
: >"$WS_SHELL_LOG"
set +e
WS_SYMDIR_OUT="$("$LAUNCH" --set-workspace-layout 7 floating)"
WS_SYMDIR_EXIT=$?
set -e
test "$WS_SYMDIR_EXIT" -eq 1
jq -e '.error == "state_dir"' <<<"$WS_SYMDIR_OUT" >/dev/null
test ! -s "$WS_EVAL_LOG"
test ! -s "$WS_SHELL_LOG"
test -z "$(ls -A "$OUTSIDE_DIR")"
rm "$WS_LAYOUTS"
printf 'not a dir\n' >"$WS_LAYOUTS"
set +e
WS_FILEDIR_OUT="$("$LAUNCH" --set-workspace-layout 7 floating)"
WS_FILEDIR_EXIT=$?
set -e
test "$WS_FILEDIR_EXIT" -eq 1
jq -e '.error == "state_dir"' <<<"$WS_FILEDIR_OUT" >/dev/null
rm "$WS_LAYOUTS"

: >"$WS_EVAL_LOG"
: >"$WS_SHELL_LOG"
for BAD_WS in 0 01 10000 abc -1; do
  set +e
  BAD_WS_OUT="$("$LAUNCH" --set-workspace-layout "$BAD_WS" floating)"
  BAD_WS_EXIT=$?
  set -e
  test "$BAD_WS_EXIT" -eq 2
  jq -e '.error == "invalid_workspace"' <<<"$BAD_WS_OUT" >/dev/null
done
for BAD_MODE in master back next Dwindle ""; do
  set +e
  BAD_MODE_OUT="$("$LAUNCH" --set-workspace-layout 1 "$BAD_MODE")"
  BAD_MODE_EXIT=$?
  set -e
  test "$BAD_MODE_EXIT" -eq 2
  jq -e '.error == "invalid_mode"' <<<"$BAD_MODE_OUT" >/dev/null
done
test ! -s "$WS_EVAL_LOG"
test ! -s "$WS_SHELL_LOG"
test ! -e "$WS_STATE/omarchy-workspace-launcher"

test -f "$ROOT/WorkspacePreview.qml"
grep -Fq 'Adapted from WorkspacePreview.qml in yesheytenzin/auto-workspace (MIT)' "$ROOT/WorkspacePreview.qml"
grep -Fq 'Copyright (c) 2026 tenzin' "$ROOT/WorkspacePreview.qml"
grep -Fq 'Text.PlainText' "$ROOT/WorkspacePreview.qml"
grep -Fq 'dwindleLeaves' "$ROOT/WorkspacePreview.qml"
grep -Fq 'masterLeaves' "$ROOT/WorkspacePreview.qml"
grep -Fq 'mfactValue' "$ROOT/WorkspacePreview.qml"
grep -Fq 'columnWidthValue' "$ROOT/WorkspacePreview.qml"
grep -Fq 'floatingRects' "$ROOT/WorkspacePreview.qml"
grep -Fq 'WorkspacePreview {' "$ROOT/Settings.qml"
grep -Fq 'property var workspaceFacts' "$ROOT/Settings.qml"
grep -Fq 'function refreshWorkspaceFacts()' "$ROOT/Settings.qml"
grep -Fq 'function setWorkspaceLayout(mode)' "$ROOT/Settings.qml"
grep -Fq '"--workspace-facts"' "$ROOT/Settings.qml"
grep -Fq '"--set-workspace-layout"' "$ROOT/Settings.qml"
grep -Fq 'running: root.opened' "$ROOT/Settings.qml"
grep -Fq 'id: workspaceFactsTimer' "$ROOT/Settings.qml"
grep -Fq 'selectedWorkspaceWindows' "$ROOT/Settings.qml"
grep -Fq 'liveWindowIcon' "$ROOT/Settings.qml"
grep -Fq 'yesheytenzin/auto-workspace' "$ROOT/README.md"
grep -Fq 'WorkspacePreview.qml' "$ROOT/README.md"
grep -Fq -- '--workspace-facts' "$ROOT/README.md"
grep -Fq -- '--set-workspace-layout' "$ROOT/README.md"
grep -Fq '46 shell/Python test blocks' "$ROOT/README.md"
grep -Fq 'WorkspacePreview.qml' "$ROOT/CHANGELOG.md"
grep -Fq 'yesheytenzin/auto-workspace' "$ROOT/CHANGELOG.md"
grep -Fq 'WorkspacePreview.qml' "$ROOT/.github/workflows/validate.yml"
grep -Fq 'WorkspacePreview.qml' "$ROOT/packaging/aur/PKGBUILD"
grep -Fq 'yesheytenzin/auto-workspace' "$ROOT/THIRD_PARTY_NOTICES.md"
grep -Fq 'Copyright (c) 2026 tenzin' "$ROOT/THIRD_PARTY_NOTICES.md"
grep -Fq 'MIT License' "$ROOT/THIRD_PARTY_NOTICES.md"
grep -Fq 'THIRD_PARTY_NOTICES.md' "$ROOT/LICENSE"
python3 - "$ROOT" <<'PY'
import json, re, sys
from pathlib import Path
root = Path(sys.argv[1])
locales = {p.stem: json.loads(p.read_text(encoding="utf-8")) for p in (root / "i18n").glob("*.json")}
en = locales["en"]
for code, data in locales.items():
    assert set(data) == set(en), f"{code}: key set differs"
    for key, value in data.items():
        assert re.findall(r"%\d+", value) == re.findall(r"%\d+", en[key]), f"{code}: placeholders differ for {key}"
for filename in ("Settings.qml", "WorkspacePreview.qml"):
    text = (root / filename).read_text(encoding="utf-8")
    keys = set(re.findall(r'strings\.t\("([^"]+)"\)', text))
    missing = sorted(k for k in keys if k not in en)
    assert not missing, f"{filename}: missing i18n keys {missing}"
    workspace_keys = [k for k in keys if k.startswith("settings.workspace")]
    assert workspace_keys, f"{filename}: expected workspace i18n keys"
    assert text.count("Text {") == text.count("textFormat: Text.PlainText"), f"{filename}: Text without PlainText"
PY

echo "All tests passed."
