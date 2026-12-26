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
# Seulement l'onglet Rouler, si demandé.
[ "$DIRECT" = rouler ] && {
  go rouler 40 -sansIntro YES -onglet 0
  go rouler-direct 30 -sansIntro YES -onglet 0 -direct YES
  go rouler-route 30 -sansIntro YES -onglet 0 -enRoute YES
  exit 0
}
# Seulement le bilan de sortie, si demandé : avec la moto, puis une ancienne sortie sans elle.
[ "$DIRECT" = sortie ] && {
  go sorties 45 -sansIntro YES -onglet 1
  go sortie 40 -sansIntro YES -onglet 1 -sortie 0
  go sortie-bas 40 -sansIntro YES -onglet 1 -sortie 0 -bas YES
  go sortie-ancienne 40 -sansIntro YES -onglet 1 -sortie 1 -bas YES
  exit 0
}
# Seulement le tableau de bord de la moto, si demandé.
[ "$DIRECT" = accueil ] && {
  go reglages 60 -sansIntro YES -reglages YES
  go accueil 25 -sansIntro YES
  go accueil-direct 25 -sansIntro YES -direct YES -enRoute YES
  go accueil-ensuite 20 -sansIntro YES
  go garage 40 -sansIntro YES -garage YES
  exit 0
}
# Les écrans sans 3D d'abord : après la moto en 3D, le simulateur peut rester figé.
go direct-essence 40 -sansIntro YES -onglet 3 -direct YES
go direct-rouler 25 -sansIntro YES -onglet 0 -direct YES
# La moto ensuite : le simulateur est lent, et ce qui est pris est gardé même si la suite est coupée.
[ -n "$DIRECT" ] && { go essence 20 -sansIntro YES -onglet 3; go direct-entretien 20 -sansIntro YES -onglet 2 -direct YES; go rouler 30 -sansIntro YES -onglet 0; go rouler-route 30 -sansIntro YES -onglet 0 -enRoute YES; go direct 90 -sansIntro YES -onglet 4 -direct YES; go reglages 25 -sansIntro YES -reglages YES; exit 0; }
go moto 25 -sansIntro YES -onglet 4
sleep 20; shot moto-2
go direct 25 -sansIntro YES -onglet 4 -direct YES
go garage 40 -sansIntro YES -onglet 4 -garage YES
go eclate 25 -sansIntro YES -onglet 4 -garage YES -scene eclate
go gauche 25 -sansIntro YES -onglet 4 -garage YES -scene gauche
go roule 25 -sansIntro YES -onglet 4 -garage YES -scene roule
go rouler 25 -sansIntro YES -onglet 0
go sorties 12 -sansIntro YES -onglet 1
go entretien 12 -sansIntro YES -onglet 2
go essence 12 -sansIntro YES -onglet 3
go intro-1 3; shot intro-2; shot intro-3
ls ~/Library/Logs/DiagnosticReports/ | grep -i routez && cp ~/Library/Logs/DiagnosticReports/RouteZ* "$OUT/" || true
