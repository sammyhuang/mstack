#!/bin/bash
# the dashboard collectors (offline: fake tmux) and the page's render tests
. "$(dirname "$0")/lib.sh"; C=$T_ROOT/collector; S=$T_TMP/state
mkdir -p "$S/queues" "$T_TMP/cw/web"; cp "$C"/collect.py "$T_TMP/cw/"; cp "$C"/web/* "$T_TMP/cw/web/"
printf 'steerer-1|host-a|steerer|s\nbuilder-a|host-a|builder|b\nbuilder-b|host-a|builder|b2\nbuilder-c|host-z|builder|unreachable host\n' > "$S/roster.txt"
printf '❯ \n  ⏵⏵ bypass permissions on\n' > "$FAKE/pane.builder-a"; printf '✻ Working… (3m 2s · ↓ 1k tokens)\nprivate screen line\n  esc to interrupt\n' > "$FAKE/pane.builder-b"
printf 'the private queue text\nsecond\n' > "$S/queues/builder-a.q"; date +%s > "$S/idlesince.builder-a"; touch "$S/heartbeat"
cfg() { printf '{"local_host":"host-a","roster":"%s/roster.txt","state_dir":"%s","queue_dir":"%s/queues","remote":{},"model_hints":{"steerer-1":"a model"},"web":{"sections":["alerts","sessions"]},"show_detail":%s,"show_queue_head":%s}' "$S" "$S" "$S" "$1" "$2" > "$T_TMP/cw/config.json"; }
run() { MS_COLLECTOR_CONFIG="$T_TMP/cw/config.json" MS_STATE_DIR="$S" python3 "$T_TMP/cw/collect.py" --once >/dev/null 2>&1; echo $?; }
q() { python3 -c "import json,sys; d=json.load(open('$T_TMP/cw/web/status.json')); $1"; }
cfg false false; rc "collector runs" 0 "$(run)"; run >/dev/null
eq "sessions listed in roster order" "steerer-1,builder-a,builder-b,builder-c" "$(q "print(','.join(s['name'] for s in d['sessions']))")"
eq "the steerer row is not classified" "steering" "$(q "print(d['sessions'][0]['state'])")"
eq "an idle pane" "idle" "$(q "print([s for s in d['sessions'] if s['name']=='builder-a'][0]['state'])")"
eq "a working pane" "working" "$(q "print([s for s in d['sessions'] if s['name']=='builder-b'][0]['state'])")"
eq "a host that cannot be reached shows unknown, never a guess" "unknown" "$(q "print([s for s in d['sessions'] if s['name']=='builder-c'][0]['state'])")"
eq "screen text is hidden by default" "" "$(q "print([s for s in d['sessions'] if s['name']=='builder-b'][0]['detail'])")"
eq "queue text is hidden by default" "" "$(q "print([s for s in d['sessions'] if s['name']=='builder-a'][0]['queue_head'])")"
eq "queue depth is still shown" 2 "$(q "print([s for s in d['sessions'] if s['name']=='builder-a'][0]['queue_depth'])")"
case "$(q "print(' '.join(a['text'] for a in d['alerts']))")" in *"feeder"*) pass;; *) fail "a missing feeder must raise an alert";; esac
cfg true true; run >/dev/null
eq "screen text shows when asked for" "private screen line" "$(q "print([s for s in d['sessions'] if s['name']=='builder-b'][0]['detail'])")"
eq "queue text shows when asked for" "the private queue text" "$(q "print([s for s in d['sessions'] if s['name']=='builder-a'][0]['queue_head'])")"
mkdir -p "$S/lock.feeder"; echo $$ > "$S/lock.feeder/pid"; run >/dev/null
case "$(q "print(' '.join(a['text'] for a in d['alerts']))")" in *"feeder"*) fail "a live feeder must not raise an alert";; *) pass;; esac
touch -t 202001010000 "$S/heartbeat"; run >/dev/null; case "$(q "print(' '.join(a['text'] for a in d['alerts']))")" in *heartbeat*) pass;; *) fail "an old heartbeat must raise an alert";; esac
# the page's own tests
if command -v node >/dev/null 2>&1; then out=$(cd "$C" && node --test test/render.test.js 2>&1); n=$(echo "$out" | grep -E "^ℹ pass" | awk '{print $3}'); f=$(echo "$out" | grep -E "^ℹ fail" | awk '{print $3}')
  [ "${f:-1}" = 0 ] && [ "${n:-0}" -gt 0 ] && pass || fail "render tests: pass=$n fail=$f"; else echo "note: node not found, page tests skipped"; pass; fi
finish collector
