#!/bin/sh
# Inside each terminal's virtual screen: a small window manager first (without one, MT5's dialogs and menus draw black
# and windows can't be focused), then MT5 itself.
# 29 Dec 2026: the screen stays while MT5 updates itself. MT5 closes, its updater puts the new build in and starts it again; when this
# script ended with MT5, xvfb-run closed the screen and cut the updater off half way (530415083 took four starts to get build 6410 in).
openbox >/dev/null 2>&1 &
"$@"; rc=$?
name=
for a in "$@"; do case "$a" in *terminal64.exe) name=$(printf %s "$a" | tr '\\' / | sed 's#/terminal64.exe$##; s#.*/##');; esac; done
[ -n "$name" ] || exit $rc
updater() { pgrep -u "$(id -u)" -f "liveupdate.terminal64.exe.*C:.ST.$name[ \"]" >/dev/null; }
mt5() { pgrep -u "$(id -u)" -f "^C:.ST.$name.terminal64.exe" >/dev/null; }
updater || { sleep 1; updater; } || exit $rc          # MT5 simply stopped: the agent starts it again
quiet=0                                               # the updater, then the MT5 it starts; both gone for 10 s: done (a hung updater: the agent ends it)
while [ $quiet -lt 5 ]; do if updater || mt5; then quiet=0; else quiet=$((quiet+1)); fi; sleep 2; done
exit $rc
