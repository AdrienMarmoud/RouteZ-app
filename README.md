# RouteZ

Appli iPhone (iOS 17 ou plus) pour Kawasaki Z900 2020-2024. Projet personnel, sans lien avec Kawasaki.

## Construire sans Mac

1. Crée un dépôt GitHub **privé** et envoie-y tout le dossier, `.github` compris.
2. Onglet **Actions** : la construction démarre seule. À la fin, télécharge l'artefact `RouteZ` et dézippe-le pour obtenir `RouteZ.ipa`.
3. Sur le PC Windows, installe l'IPA avec Sideloadly ou AltStore et ton identifiant Apple.
4. Sur l'iPhone : active le mode développeur, puis approuve ton certificat dans Réglages > Général > VPN et gestion de l'appareil.

Avec un compte Apple gratuit, la signature expire au bout de 7 jours : réinstalle par-dessus, sans supprimer l'appli, pour garder les données.

## Modèle 3D et logo

`Outils/moto.py` et `Outils/z900.py` fabriquent la moto (`Resources/moto.json` et `moto.bin`), sans dépendance.
`bash Outils/rendu.sh textures` dessine les textures avec Edge, et `bash Outils/rendu.sh vue.png 1200x800 "az=-25&el=10&d=3"` fait un aperçu.

Lancer le workflow à la main (ou mettre `[apercu]` dans le message d'envoi) ajoute des captures du simulateur sur la branche `apercu`.

## Avec un Mac

`brew install xcodegen && xcodegen generate`, puis ouvre `RouteZ.xcodeproj` et choisis ton équipe de signature.

## Bluetooth

`Bike.swift` liste, lit et écoute, sans envoyer de commande. `Capture.swift` (écran « Scanner la moto ») montre toutes les trames reçues et guide une capture à l'arrêt : des repères datés
(contact, 1re, ralenti, 3 000 tr/min) et les valeurs lues au tableau de bord sont écrits dans le journal, pour retrouver ensuite quel octet porte quoi.

Deux protocoles Rideology existent :

- **Z900 2025 et après (BLE5)** : décodé, voir https://github.com/Darthbob/kawa-nav/blob/HEAD/docs/PROTOCOL.md (GPL-3.0 : s'en servir comme documentation, sans copier de code).
- **Z900 2020-2024** : seuls les services et caractéristiques sont connus (même page, « Meters before BLE5 »). Le sens des trames n'est publié nulle part à notre connaissance.

Il faut confirmer le protocole par des captures avant d'ajouter la moindre écriture.
