#!/usr/bin/env bash
# F006 runtime smoke: drive the real Linux release binary through the vault
# gate with the keyboard (xdotool, inside xvfb-run). A wrong passphrase must
# be refused; the right one, typed without clicking the field again, must
# open the vault; the vault file must not change (S007/S008, D-064: except
# that an older line 1 gains the key-slot MAC and its passphrase slot is
# wrapped again, every other byte kept), must
# still be an encrypted envelope and must be the only file in the data
# folder; neither passphrase may appear in the output. The app reports these steps as redacted events
# on stdout ("[hhos] vault_…", master §37).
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
# Still an encrypted envelope (line 1 is its header), never plaintext.
if head -n 1 "$VAULT" | grep -Eq '^\{"format":"hhos-vault-enc","envelope_version":[12],'; then
  echo "# vault header: hhos-vault-enc v$(head -n 1 "$VAULT" | sed -E 's/.*"envelope_version":([0-9]+).*/\1/')" >> "$LOG"
else echo "# vault header: MISSING" >> "$LOG"; RC=1; fi
files=$(find "$DATA" -type f | sort)
echo "# files: $(echo "$files" | sed "s|^$HOMEDIR|<home>|" | tr '\n' ' ')" >> "$LOG"
if [ "$files" = "$VAULT" ]; then echo "# data folder: only the vault" >> "$LOG"
else echo "# data folder: EXTRA FILES" >> "$LOG"; RC=1; fi
# Fixed strings (-F): a passphrase is text, not a pattern.
for p in "$PASS" "$WRONG"; do
  if grep -q -F -- "$p" "$LOG"; then echo "# passphrase in output: YES" >> "$LOG"; RC=1
  else echo "# passphrase in output: no" >> "$LOG"; fi
done
echo "# result: $([ $RC = 0 ] && echo PASS || echo FAIL)" >> "$LOG"
cat "$LOG"
exit $RC
