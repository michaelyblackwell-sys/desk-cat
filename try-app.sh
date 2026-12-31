#!/bin/bash
# Opens the zipped app the way a person would, and looks at what it does. usage: bash try-app.sh <zip> <folder for pictures>
zip="$1"; pics="$2"; mkdir -p "$pics"; bad=0; kept="$HOME/Library/Application Support/Desk Cat/cats.json"
ok() { if [ "$2" = 0 ]; then echo "ok    $1"; else echo "FAIL  $1"; bad=1; fi; }
windows() { swift "$(dirname "$0")/windows.swift"; }
home="$(mktemp -d)"; ditto -x -k "$zip" "$home"; app="$home/Desk Cat/Desk Cat.app"
[ -d "$app" ]; ok "the zip unpacks to an app" $?
codesign --verify --strict "$app"; ok "its signature is whole after unpacking" $?
lipo -archs "$app/Contents/MacOS/DeskCat"
sw_vers -productVersion; uname -m
rm -rf "/Applications/Desk Cat.app"; ditto "$app" "/Applications/Desk Cat.app"; app="/Applications/Desk Cat.app"
mkdir -p "$HOME/Desktop/One" "$HOME/Desktop/Two"
open "$app"; sleep 8
pgrep -x DeskCat >/dev/null; ok "it opens and stays open" $?
echo "windows, first time:"; windows
screencapture -x "$pics/1-first-time.png"; ls -l "$pics"
[ -s "$kept" ]; ok "it keeps the cat in its file" $?
grep -q 'desk-cat-out' "$kept"; ok "the page got as far as letting the cat out" $?
pkill -x DeskCat; sleep 2; pgrep -x DeskCat >/dev/null && ok "it quits" 1 || ok "it quits" 0
# again, with two saved made-up cats out together and finding switched on
python3 - "$kept" <<'P'
import json,sys,time
f=sys.argv[1]; d=json.load(open(f)); s=json.loads(d['desk-cat']); mk=lambda i,c,n:{'id':i,'code':c,'name':n,'raised':False,'words':{},'habits':[],'at':1}
s['cats']=[mk('ca','CAT-1B2M-25M8-5H04-P5','One'),s['loose'] or s['cats'][0]]; s['cats'][1]['name']='Two'; s['cur']='ca'; s['loose']=None; s['opt'].update(mate=s['cats'][1]['id'],wins=True,stay=False,energy='restless',size=1.4)
d['desk-cat']=json.dumps(s); json.dump(d,open(f,'w'))
P
open -a TextEdit; sleep 3; open "$app"; sleep 6
echo "windows, two cats:"; windows; screencapture -x "$pics/2-two-cats.png"; sleep 6; screencapture -x "$pics/3-a-little-later.png"; echo "windows, a little later:"; windows
pgrep -x DeskCat >/dev/null; ok "it opens again with two cats and stays open" $?
python3 -c "
import json,sys; s=json.loads(json.load(open(sys.argv[1]))['desk-cat']); print('kept:',[c['name'] for c in s['cats']],'bonds',len(s['bonds'])); sys.exit(len(s['cats'])!=2)" "$kept"; ok "both cats are kept" $?
open "$app"; sleep 3; screencapture -x "$pics/4-opened-again.png"; echo "windows, opened again:"; windows   # opening it a second time shows the panel
# the rest by hand, so to speak: press Allow, use the menus, watch the cat walk
n=5; shot() { screencapture -x "$pics/$n-$1.png"; n=$((n + 1)); }
pick() { osascript -e "tell application \"System Events\" to tell process \"DeskCat\" to click menu item \"$1\" of menu 1 of menu bar item \"Cat\" of menu bar 1" >/dev/null 2>"$pics/../said.txt"; r=$?; ok "menu: $1" $r; [ $r = 0 ] || cat "$pics/../said.txt"; }
osascript -e 'tell application "System Events" to tell process "UserNotificationCenter" to click button "Allow" of window 1' 2>&1 | tail -1; sleep 2
osascript -e 'tell application "System Events" to key code 53' ; sleep 2; shot closed
echo "in front after closing the panel: $(osascript -e 'tell application "System Events" to name of first process whose frontmost is true')"
osascript -e 'tell application "TextEdit" to activate' ; sleep 1
pick "Do the box trick"; for k in 1 2 3 4 5 6 7; do sleep 1.3; shot trick; done
sleep 6
pkill -x DeskCat; sleep 1
python3 - "$kept" <<'P'
import json,sys
f=sys.argv[1]; d=json.load(open(f)); s=json.loads(d['desk-cat']); s['opt'].update(mate='',box=False,size=1.0); d['desk-cat']=json.dumps(s); json.dump(d,open(f,'w'))
P
open "$app"; sleep 4
for k in $(seq 1 10); do sleep 1.2; screencapture -x "$pics/walk-$(printf %02d $k).png"; done; echo "windows, one cat:"; windows
# does it get up on a folder or a window? watch its small window for up to two and a half minutes, and take a picture when it sits high up away from the edges
up=1; for k in $(seq 1 75); do
  read -r wx wy ww wh <<< "$(windows | tr -d ' ;' | awk -F= '/X=/{x=$2} /Y=/{y=$2} /Width/{w=$2} /Height/{h=$2} END{print x, y, w, h}')"
  if [ -n "${wy:-}" ] && [ $((wy + wh)) -lt 640 ] && [ "$wx" -gt 20 ] && [ $((wx + ww)) -lt 1020 ]; then echo "up at x $wx, bottom $((wy + wh))"; screencapture -x "$pics/up-$(printf %02d $k).png"; up=0; [ $((seen = ${seen:-0} + 1)) -ge 6 ] && break; fi; sleep 2
done; ok "it gets up on a folder or a window it found" $up
pick "Make a copycat"; sleep 20; shot copycat
osascript -e 'tell application "System Events" to tell appearance preferences to set dark mode to true'; sleep 3; shot dark; open "$app"; sleep 2; shot dark-panel
ls "$HOME/Library/Logs/DiagnosticReports" 2>/dev/null | grep -i deskcat && ok "no crash report" 1 || ok "no crash report" 0
log show --last 3m --style compact --predicate 'process == "DeskCat" AND messageType >= 16' 2>/dev/null | tail -15
osascript -e 'tell application "Desk Cat" to quit'; sleep 2; pgrep -x DeskCat >/dev/null && ok "Quit works" 1 || ok "Quit works" 0
echo "Gatekeeper: $(spctl --status 2>&1)"; spctl -a -vv "$app" 2>&1 | tail -3
rm -rf "/Applications/Desk Cat.app"; ditto "$home/Desk Cat/Desk Cat.app" "/Applications/Desk Cat.app"; xattr -w com.apple.quarantine "0083;$(printf %x "$(date +%s)");Safari;" "/Applications/Desk Cat.app"
open "/Applications/Desk Cat.app" & sleep 5; screencapture -x "$pics/downloaded.png"; windows | grep -q layer && echo "a downloaded copy opened here by itself" || echo "a downloaded copy was stopped, as expected"
kill %1 2>/dev/null
exit $bad
