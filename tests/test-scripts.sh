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

ln -s /bin/sleep "$TMP/google-chrome-stable"
"$TMP/google-chrome-stable" 30 &
LONG_PID=$!
cleanup_long() { kill "$LONG_PID" 2>/dev/null || true; }
trap 'cleanup_long; rm -rf "$TMP"' EXIT
sleep 0.1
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

echo "13) Test i18n JSON validity, parity and unused-key removal"
for file in "$ROOT"/i18n/*.json; do
  jq -e . "$file" >/dev/null
done
diff -u <(jq -r 'keys[]' "$ROOT/i18n/en.json" | sort) <(jq -r 'keys[]' "$ROOT/i18n/pt-BR.json" | sort)
for file in "$ROOT"/i18n/*.json; do
  jq -e 'has("tooltip.default") | not' "$file" >/dev/null
  jq -e 'has("popup.hint") | not' "$file" >/dev/null
done
for key in $(grep -o 'strings\.t("[^"]*"' "$ROOT/BarWidget.qml" | sed 's/^strings\.t("//; s/"$//' | sort -u); do
  jq -e --arg key "$key" 'has($key)' "$ROOT/i18n/en.json" >/dev/null
  jq -e --arg key "$key" 'has($key)' "$ROOT/i18n/pt-BR.json" >/dev/null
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

echo "All tests passed."
