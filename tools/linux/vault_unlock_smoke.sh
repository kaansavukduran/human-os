#!/usr/bin/env bash
# F006 runtime smoke: drive the real Linux release binary through the vault
# gate with the keyboard (xdotool, inside xvfb-run). A wrong passphrase must
# be refused; the right one, typed without clicking the field again, must
# open the vault; the vault file must not change (S007/S008, D-064: except
# that an older line 1 gains the key-slot MAC and its passphrase slot is
# wrapped again, every other byte kept), must
# still be an encrypted envelope and the data folder may hold only it, its
# empty single-instance lock file (S002, D-056) and its sealed display
# preferences (D-027, D-063); neither passphrase may appear in the output
# or in any of these files. S009: the app is then
# started a second time and unlocked with the right passphrase; that unlock
# must write nothing (line 1, now version 2 with its MAC, byte for byte,
# and the whole file), so a needless rewrite of an already bound line 1
# fails here even though the migration check above would accept it. The
# app reports these steps as redacted events on stdout ("[hhos] vault_…",
# master §37).
# Usage: vault_unlock_smoke.sh <label> <out-dir> <home> <passphrase> -- <command...>
set -u
LABEL=$1; OUT=$2; HOMEDIR=$3; PASS=$4; shift 5
WRONG='not the passphrase'
mkdir -p "$OUT"
LOG="$OUT/$LABEL.log"
DATA="$HOMEDIR/.local/share/human-health-os"
VAULT="$DATA/vault.hhosvault"
if [ ! -f "$VAULT" ]; then echo "# result: FAIL no vault at <home>/.local/share/human-health-os"; exit 1; fi
before=$(sha256sum "$VAULT" | cut -d' ' -f1)
body_before=$(tail -n +2 "$VAULT" | sha256sum | cut -d' ' -f1)
head_before=$(head -n 1 "$VAULT")
# S008 (D-064): the only change an unlock may make to line 1. Exits 0 when
# the new line 1 is the old one (version 1, or version 2 of S007) with the
# version set to 2, a new 32-byte MAC, and the passphrase slot's nonce and
# wrapped key replaced (12 and 48 bytes, both new; key cost and salt kept);
# the recovery slot, the slot order and every other field byte for byte.
migrated_line1() {
  python3 -I - "$1" "$2" <<'PY'
import base64, json, sys
before, after = sys.argv[1], sys.argv[2]
def dumps(o):
    return json.dumps(o, separators=(',', ':'), ensure_ascii=False)
def b64(s, n):
    try:
        return isinstance(s, str) and len(base64.b64decode(s, validate=True)) == n
    except Exception:
        return False
try:
    b, a = json.loads(before), json.loads(after)
    # The old line 1 must be exactly what is rebuilt from it here.
    assert dumps(b) == before and b['envelope_version'] in (1, 2)
    assert [k['kind'] for k in b['keys']] == ['passphrase', 'recovery']
    assert a['envelope_version'] == 2 and b64(a['mac'], 32)
    assert a['mac'] != b.get('mac')
    pb, pa = b['keys'][0], a['keys'][0]
    assert b64(pa['nonce'], 12) and b64(pa['wrapped'], 48)
    assert pa['nonce'] != pb['nonce'] and pa['wrapped'] != pb['wrapped']
    want = {k: v for k, v in b.items() if k != 'mac'}
    want['envelope_version'] = 2
    want['keys'] = [dict(pb, nonce=pa['nonce'], wrapped=pa['wrapped']), b['keys'][1]]
    want['mac'] = a['mac']
    assert dumps(want) == after
except Exception:
    sys.exit(1)
PY
}
# S009: exits 0 when line 1 is envelope version 2 with a 32-byte MAC and
# the usual two slots (what the first unlock leaves).
mac_line1() {
  python3 -I - "$1" <<'PY'
import base64, json, sys
try:
    h = json.loads(sys.argv[1])
    assert h['format'] == 'hhos-vault-enc' and h['envelope_version'] == 2
    assert len(base64.b64decode(h['mac'], validate=True)) == 32
    assert [k['kind'] for k in h['keys']] == ['passphrase', 'recovery']
except Exception:
    sys.exit(1)
PY
}
# S009: exits 0 when $1 is a sealed display-preferences file of the vault
# whose id is in line 1 $2: exactly format, vault id, a 12-byte nonce and a
# sealed text (at least the 16-byte tag, not JSON only base64-encoded).
sealed_prefs() {
  python3 -I - "$1" "$2" <<'PY'
import base64, json, sys
try:
    with open(sys.argv[1], encoding='utf-8') as f:
        p = json.load(f)
    h = json.loads(sys.argv[2])
    assert sorted(p) == ['c', 'format', 'n', 'vault_id']
    assert p['format'] == 'hhos-display-preferences'
    assert p['vault_id'] == h['vault_id']
    assert len(base64.b64decode(p['n'], validate=True)) == 12
    c = base64.b64decode(p['c'], validate=True)
    assert len(c) >= 16
    # S009 review: plain JSON only base64-encoded is not sealed.
    try:
        json.loads(c.decode('utf-8'))
        plain = True
    except Exception:
        plain = False
    assert not plain
except Exception:
    sys.exit(1)
PY
}
{
  echo "# $LABEL $(date -u +%FT%TZ)"
  echo "# host: $(. /etc/os-release; echo "$PRETTY_NAME"), $(uname -m)"
  echo "# display: DISPLAY=${DISPLAY:-}"
  echo "# command: $*"
  echo "# vault sha256 before: $before"
} > "$LOG"
"$@" >> "$LOG" 2>&1 &
PID=$!
RC=0
sleep 8
shot() { import -window root "$OUT/$LABEL-$1.png" 2>>"$LOG" && echo "# screenshot: $LABEL-$1.png" >> "$LOG"; }
shot locked
# The passphrase field is the first field of the gate: focus it once.
xdotool mousemove 640 156 click 1; sleep 1
xdotool type --delay 40 "$WRONG"; xdotool key Return
sleep 6
shot wrong
grep -q '\[hhos\] vault_unlock_failed error=CryptoFailure(NOT_AUTHENTIC)' "$LOG" \
  && echo "# step: wrong passphrase refused" >> "$LOG" \
  || { echo "# step: FAIL no refusal event" >> "$LOG"; RC=1; }
# No click: the field must have its focus back after the wrong try.
xdotool type --delay 40 "$PASS"; xdotool key Return
sleep 8
shot unlocked
grep -q '\[hhos\] vault_unlocked' "$LOG" \
  && echo "# step: right passphrase opened the vault" >> "$LOG" \
  || { echo "# step: FAIL no unlock event" >> "$LOG"; RC=1; }
if kill -0 "$PID" 2>/dev/null; then echo "# liveness: alive" >> "$LOG"; else echo "# liveness: exited early" >> "$LOG"; RC=1; fi
kill "$PID" 2>/dev/null; wait "$PID" 2>/dev/null
after=$(sha256sum "$VAULT" | cut -d' ' -f1)
echo "# vault sha256 after: $after" >> "$LOG"
body_after=$(tail -n +2 "$VAULT" | sha256sum | cut -d' ' -f1)
if [ "$before" = "$after" ]; then echo "# vault file: unchanged" >> "$LOG"
# S007 review, S008: only the version, the MAC and the passphrase slot's
# nonce and wrapped key may differ on line 1 ([migrated_line1]); the
# recovery slot and every entry are kept byte for byte.
elif [ "$body_before" = "$body_after" ] \
  && migrated_line1 "$head_before" "$(head -n 1 "$VAULT")"; then
  echo "# vault file: line 1 gained the key-slot MAC and a rewrapped passphrase slot; recovery slot and entries unchanged" >> "$LOG"
else echo "# vault file: CHANGED" >> "$LOG"; RC=1; fi
# S009: a second start and unlock of the vault the first one left. Its own
# log, so the events of the first run cannot answer for it; appended below.
LOG2="$OUT/$LABEL-second.log"
head_first=$(head -n 1 "$VAULT")
line1_first=$(head -n 1 "$VAULT" | sha256sum | cut -d' ' -f1)
if mac_line1 "$head_first"; then echo "# line 1 after the first unlock: version 2 with its MAC" >> "$LOG"
else echo "# line 1 after the first unlock: FAIL not version 2 with a MAC" >> "$LOG"; RC=1; fi
"$@" > "$LOG2" 2>&1 &
PID=$!
sleep 8
xdotool mousemove 640 156 click 1; sleep 1
xdotool type --delay 40 "$PASS"; xdotool key Return
sleep 8
shot second-unlocked
alive2=no; kill -0 "$PID" 2>/dev/null && alive2=yes
kill "$PID" 2>/dev/null; wait "$PID" 2>/dev/null
opened2=no; grep -q '\[hhos\] vault_unlocked' "$LOG2" && opened2=yes
{ echo "# second run output:"; cat "$LOG2"; } >> "$LOG"
rm -f "$LOG2"
if [ "$opened2" = yes ]; then echo "# step: second unlock opened the vault" >> "$LOG"
else echo "# step: FAIL no unlock event in the second run" >> "$LOG"; RC=1; fi
if [ "$alive2" = yes ]; then echo "# liveness (second run): alive" >> "$LOG"; else echo "# liveness (second run): exited early" >> "$LOG"; RC=1; fi
line1_second=$(head -n 1 "$VAULT" | sha256sum | cut -d' ' -f1)
second=$(sha256sum "$VAULT" | cut -d' ' -f1)
echo "# vault sha256 after the second unlock: $second" >> "$LOG"
if [ "$line1_first" = "$line1_second" ]; then echo "# line 1 at the second unlock: unchanged (no rewrite of a bound line 1)" >> "$LOG"
else echo "# line 1 at the second unlock: REWRITTEN" >> "$LOG"; RC=1; fi
if [ "$after" = "$second" ]; then echo "# vault file at the second unlock: unchanged" >> "$LOG"
else echo "# vault file at the second unlock: CHANGED" >> "$LOG"; RC=1; fi
# Still an encrypted envelope (line 1 is its header), never plaintext.
if head -n 1 "$VAULT" | grep -Eq '^\{"format":"hhos-vault-enc","envelope_version":[12],'; then
  echo "# vault header: hhos-vault-enc v$(head -n 1 "$VAULT" | sed -E 's/.*"envelope_version":([0-9]+).*/\1/')" >> "$LOG"
else echo "# vault header: MISSING" >> "$LOG"; RC=1; fi
# S009 review: every entry but folders (a symlink is no data file).
files=$(find "$DATA" -mindepth 1 ! -type d | sort)
echo "# files: $(echo "$files" | sed "s|^$HOMEDIR|<home>|" | tr '\n' ' ')" >> "$LOG"
LOCKF="$VAULT.open-lock"; PREFS="$VAULT.prefs"
extra=no
while IFS= read -r f; do
  case "$f" in
    "$VAULT") ;;
    "$LOCKF") [ -s "$f" ] && { echo "# lock file: NOT EMPTY" >> "$LOG"; extra=yes; } ;;
    "$PREFS") sealed_prefs "$f" "$(head -n 1 "$VAULT")" \
      || { echo "# preferences: NOT SEALED" >> "$LOG"; extra=yes; } ;;
    *) extra=yes ;;
  esac
done <<< "$files"
if [ "$extra" = no ]; then echo "# data folder: only the vault, its empty lock file and sealed preferences" >> "$LOG"
else echo "# data folder: EXTRA OR PLAIN FILES" >> "$LOG"; RC=1; fi
# Fixed strings (-F): a passphrase is text, not a pattern.
for p in "$PASS" "$WRONG"; do
  if grep -q -F -- "$p" "$LOG"; then echo "# passphrase in output: YES" >> "$LOG"; RC=1
  else echo "# passphrase in output: no" >> "$LOG"; fi
  if grep -rq -F -- "$p" "$DATA"; then echo "# passphrase in the data folder: YES" >> "$LOG"; RC=1
  else echo "# passphrase in the data folder: no" >> "$LOG"; fi
done
echo "# result: $([ $RC = 0 ] && echo PASS || echo FAIL)" >> "$LOG"
cat "$LOG"
exit $RC
