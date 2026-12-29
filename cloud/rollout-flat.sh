#!/usr/bin/env bash
# A server-built EA on the cloud MT5s, only where the account is proven flat (29 Dec 2026, EA 9.27).
#
#   bash cloud/rollout-flat.sh check <login>...            is it flat? (reads MT5's own log, changes nothing)
#   bash cloud/rollout-flat.sh go <build.ex5> <login>...   each flat account: trial copy + restart (cloud/rollout-ea.sh one, which refuses while
#                                                          the market is open), then waits for 9.27+'s "saved settings kept" and a fresh gvariables.dat
#   bash cloud/rollout-flat.sh standard <build.ex5>        once all are done: the build new accounts get; the old one kept as .prev, trial copies
#                                                          of this same build removed. Restarts nothing
#
# Flat = MT5's last "terminal synchronized" line says 0 positions, 0 orders and no Trades line came after it. Anything else is SKIPPED.
# About 110 s an account. After it: ea_settings.settings->>'copy_role' must equal ea_copy_wish.role on every account.
set -uo pipefail
cd "$(dirname "$0")/.."
HOST=${ST_SRC:-81.0.249.218}; KEY=${ST_KEY:-$HOME/.ssh/st_cloud}
srv() { ssh -i "$KEY" -o BatchMode=yes -o ConnectTimeout=15 "root@$HOST" "$@"; }
flat() {
  local r
  r=$(srv "d=\$(ls -d /home/st/members/*/drive_c/ST/$1)/logs; for f in \$(ls \$d/20*.log | sort | tail -12); do iconv -f utf-16le -t utf-8 \$f | tr -d '\r'; done | awk -F'\t' '/terminal synchronized with/{s=\$5;t=0} \$4==\"Trades\" && \$5 !~ /^use MetaTrader VPS Hosting Service/{t++} END{print t+0\" trade lines since: \"s}'")
  echo "$1: $r"
  case "$r" in "0 trade lines since:"*": 0 positions, 0 orders,"*) return 0;; *) return 1;; esac
}
OP=${1:?check | go | standard}; shift
case "$OP" in
check) for lg in "$@"; do if flat "$lg"; then echo "$lg FLAT"; else echo "$lg NOT PROVEN FLAT"; fi; done;;
go)
  B=${1:?build}; shift
  for lg in "$@"; do
    flat "$lg" || { echo "$lg SKIPPED: not proven flat"; continue; }
    T0=$(srv 'date +%s')
    out=$(bash cloud/rollout-ea.sh one "$lg" "$B" 2>&1); echo "$out" | grep -E "running Signed|did not report|market is open|no build"
    echo "$out" | grep -q "running Signed" || { echo "$lg FAILED: stopped here"; exit 6; }
    ok=""
    for i in $(seq 1 12); do
      sleep 10
      ok=$(srv "a=\$(ls -d /home/st/members/*/drive_c/ST/$lg); m=\$(stat -c %Y \$a/Bases/gvariables.dat); l=\$(ls \$a/MQL5/logs/20*.log | sort | tail -1); [ \$m -ge $((T0+50)) ] && iconv -f utf-16le -t utf-8 \$l | tr -d '\r' | grep 'saved settings kept' | tail -1")
      [ -n "$ok" ] && break
    done
    [ -n "$ok" ] && echo "$lg DONE: $ok" || { echo "$lg: signed in, but no 'saved settings kept' within 2 minutes: stopped here"; exit 7; }
  done;;
standard)
  B=${1:?build}
  srv "set -e; cd /opt/st/ea; test -f builds/$B; cmp -s builds/$B MinimalistManager.ex5 && { echo already standard; exit 0; }; cp MinimalistManager.ex5 MinimalistManager.ex5.prev; cp builds/$B MinimalistManager.ex5; for c in canary/*.ex5; do [ -f \"\$c\" ] && cmp -s \"\$c\" builds/$B && rm -f \"\$c\"; done; echo standard: $B; ls canary";;
*) echo "check <login>... | go <build> <login>... | standard <build>"; exit 1;;
esac
