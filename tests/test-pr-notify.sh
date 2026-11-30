#!/usr/bin/env bash
# T13: /aether-wfl:pr step 6 posts the exact JSON to the webhook, skips cleanly when
# unconfigured, reports failures, and never prints the URL.
# Prints "ok T13 ..." / "not ok T13 ...".
HERE=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$HERE/.." && pwd)
SKILL="$REPO/plugin/skills/pr/SKILL.md"
rc=0
ok() { echo "ok $1 $2"; }
nok() { echo "not ok $1 $2"; rc=1; }

for t in jq curl python3; do
  command -v "$t" >/dev/null || { nok T13 "$t not found"; exit 1; }
done

W=$(mktemp -d "${TMPDIR:-/tmp}/prnotify.XXXXXX") || exit 1
LPID=
trap '[ -n "$LPID" ] && { kill "$LPID"; wait "$LPID"; } 2>/dev/null; rm -rf "$W"' EXIT
mkdir -p "$W/main" "$W/gd" "$W/home"
git -C "$W/main" init -q

# The block from "## 6. Notify", filled the way the skill fills it.
snip=$(sed -n '/^## 6\. Notify/,/^## 7\./p' "$SKILL" | sed -n '/^```sh$/,/^```$/p' | sed '1d;$d')
if [ -z "$snip" ]; then nok T13 "could not extract the notify block from SKILL.md"; exit 1; fi
snip=$(printf '%s' "$snip" | sed -e "s|<mr_url>|https://github.com/o/r/pull/7|g" \
  -e "s|<feat>|feat/x|g" -e "s|<target>|main|g" -e "s|<gd>|$W/gd|g")
printf '%s' "Fix \"quotes\" & \$(touch $W/pwned) 'x'" >"$W/gd/wfl-pr-title.txt"

# Listener: records each request body, answers with the status in $W/status.
cat >"$W/listen.py" <<'PY'
import http.server, sys
out, status_file, port_file = sys.argv[1:4]
class H(http.server.BaseHTTPRequestHandler):
    def do_POST(self):
        n = int(self.headers.get("Content-Length", 0))
        open(out + ".body", "wb").write(self.rfile.read(n))
        open(out + ".ctype", "w").write(self.headers.get("Content-Type", ""))
        open(out, "a").write("POST\n")
        self.send_response(int(open(status_file).read()))
        self.end_headers()
    def log_message(self, *a): pass
s = http.server.HTTPServer(("127.0.0.1", 0), H)
open(port_file, "w").write(str(s.server_address[1]))
s.serve_forever()
PY
echo 204 >"$W/status"
python3 -I "$W/listen.py" "$W/req" "$W/status" "$W/port" & LPID=$!
for _ in $(seq 50); do [ -s "$W/port" ] && break; sleep 0.1; done
URL="http://127.0.0.1:$(cat "$W/port")/hook"

run() { # $1 = shell; env passed by caller
  (cd "$W/main" && HOME="$W/home" "$1" -c "$snip" 2>&1)
}

# 1. Neither env var nor file: skip.
out=$(unset AETHER_PR_NOTIFY_WEBHOOK; run sh)
if [ "$out" = "Reviewer notification not configured" ] && [ ! -e "$W/req" ]; then
  ok T13 "unconfigured: skips with one line, no request"
else
  nok T13 "unconfigured: got '$out'"
fi

# 2. Env var set: exact JSON, 2xx, URL not printed.
for sh in sh zsh; do
  command -v "$sh" >/dev/null || continue
  rm -f "$W/req"
  out=$(AETHER_PR_NOTIFY_WEBHOOK="$URL" run "$sh")
  want=$(jq -cn --arg p main --arg t "$(cat "$W/gd/wfl-pr-title.txt")" \
    '{project: $p, mr_url: "https://github.com/o/r/pull/7", title: $t, source_branch: "feat/x", target_branch: "main"}')
  got=$(jq -c . "$W/req.body")
  ctype=$(cat "$W/req.ctype")
  if [ "$out" = "Reviewer notified" ] && [ "$got" = "$want" ] && [ "$ctype" = "application/json" ] &&
     [ "$(grep -c POST "$W/req")" -eq 1 ]; then
    ok T13 "$sh: env var: one POST, exact JSON body, 'Reviewer notified'"
  else
    nok T13 "$sh: env var: out='$out' ctype='$ctype' body='$got'"
  fi
  case $out in *127.0.0.1*) nok T13 "$sh: output contains the URL" ;; esac
done
[ -e "$W/pwned" ] && nok T13 "hostile title ran shell" || ok T13 "hostile title did not run shell"

# 3. File only (first line), non-2xx reported.
mkdir -p "$W/home/.config/aether-wfl"
printf '%s\nsecond line\n' "$URL" >"$W/home/.config/aether-wfl/pr-notify-webhook"
echo 500 >"$W/status"; rm -f "$W/req"
out=$(unset AETHER_PR_NOTIFY_WEBHOOK; run sh)
if [ "$out" = "Reviewer notification failed (HTTP 500)" ] && [ -s "$W/req" ]; then
  ok T13 "file: first line used; non-2xx reported as failure"
else
  nok T13 "file: got '$out'"
fi

# 4. Unreachable host: failure line, no URL, exit 0.
out=$(AETHER_PR_NOTIFY_WEBHOOK="http://127.0.0.1:9/hook" run sh); st=$?
if [ "$out" = "Reviewer notification failed (HTTP 000)" ] && [ "$st" -eq 0 ]; then
  ok T13 "unreachable: failure line only, exit 0"
else
  nok T13 "unreachable: got '$out' (exit $st)"
fi

exit "$rc"
