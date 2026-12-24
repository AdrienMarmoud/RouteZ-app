# RouteZ

Appli iPhone (iOS 17 ou plus) pour Kawasaki Z900 2020-2024. Projet personnel, sans lien avec Kawasaki.

## Construire sans Mac

1. Crée un dépôt GitHub **privé** et envoie-y tout le dossier, `.github` compris.
2. Onglet **Actions** : la construction démarre seule. À la fin, télécharge l'artefact `RouteZ` et dézippe-le pour obtenir `RouteZ.ipa`.
3. Sur le PC Windows, installe l'IPA avec Sideloadly ou AltStore et ton identifiant Apple.
4. Sur l'iPhone : active le mode développeur, puis approuve ton certificat dans Réglages > Général > VPN et gestion de l'appareil.

Avec un compte Apple gratuit, la signature expire au bout de 7 jours : réinstalle par-dessus, sans supprimer l'appli, pour garder les données.

## Avec un Mac

`brew install xcodegen && xcodegen generate`, puis ouvre `RouteZ.xcodeproj` et choisis ton équipe de signature.

## Bluetooth

`Bike.swift` liste, lit et écoute, sans envoyer de commande. Un protocole Rideology a été décodé pour la Z500 :
https://github.com/Zen3515/homeassistant-kawasaki-rideology-ble
Celui de la Z900 2021 peut être différent. Il faut le confirmer par des captures avant d'ajouter la moindre écriture.
