#!/bin/bash
# Lancé par GitHub Actions : ouvre l'appli dans le simulateur et photographie chaque écran.
set -ex
APP=$1; OUT=$2; ID=fr.adrien.routez; mkdir -p "$OUT"
DEV=$(xcrun simctl list devices available | grep -E 'iPhone 1[5-7] \(' | head -1 | grep -oE '[0-9A-F-]{36}')
xcrun simctl boot "$DEV"; xcrun simctl bootstatus "$DEV" -b
xcrun simctl install "$DEV" "$APP"
xcrun simctl privacy "$DEV" grant location "$ID"
xcrun simctl location "$DEV" set 45.76,4.85
xcrun simctl launch "$DEV" $ID -apercu YES; sleep 4; xcrun simctl terminate "$DEV" $ID
python3 Outils/demo.py "$(xcrun simctl get_app_container "$DEV" $ID data)/Documents"
shot() { xcrun simctl io "$DEV" screenshot --type=jpeg "$OUT/$1.jpg"; }
go() { n=$1; w=$2; shift 2; xcrun simctl launch --terminate-running-process "$DEV" $ID -apercu YES "$@"; sleep "$w"; shot "$n"; }
xcrun simctl launch "$DEV" $ID -apercu YES
for i in 1 2 3 4 5 6 7 8; do shot intro-$i; done
go rouler 14 -sansIntro YES -onglet 0
go sorties 5 -sansIntro YES -onglet 1
go entretien 5 -sansIntro YES -onglet 2
go essence 6 -sansIntro YES -onglet 3
go moto 14 -sansIntro YES -onglet 4
go garage 16 -sansIntro YES -onglet 4 -garage YES
go eclate 16 -sansIntro YES -onglet 4 -garage YES -scene eclate
go roule 16 -sansIntro YES -onglet 4 -garage YES -scene roule
ls ~/Library/Logs/DiagnosticReports/ | grep -i routez && cp ~/Library/Logs/DiagnosticReports/RouteZ* "$OUT/" || true
