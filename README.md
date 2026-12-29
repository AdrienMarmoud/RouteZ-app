# RouteZ

Appli iPhone (iOS 17 ou plus) pour Kawasaki Z900 2020-2024. Projet personnel, sans lien avec Kawasaki.

## Construire sans Mac

1. Crée un dépôt GitHub **privé** et envoie-y tout le dossier, `.github` compris.
2. Onglet **Actions** : la construction démarre seule. À la fin, télécharge l'artefact `RouteZ` et dézippe-le pour obtenir `RouteZ.ipa`.
3. Sur le PC Windows, installe l'IPA avec Sideloadly ou AltStore et ton identifiant Apple.
4. Sur l'iPhone : active le mode développeur, puis approuve ton certificat dans Réglages > Général > VPN et gestion de l'appareil.

Avec un compte Apple gratuit, la signature expire au bout de 7 jours : réinstalle par-dessus, sans supprimer l'appli, pour garder les données.

## Images et logo

`Resources/moto-profil.png` et `moto-dos.png` montrent une moto dessinée. Les images de la vraie moto (`ma-moto-profil.png`, `ma-moto-dos.png`) sont privées : elles s'ajoutent à l'IPA après la compilation.
`bash Outils/rendu.sh sortie.png` dessine l'icône avec Edge.

Lancer le workflow à la main (ou mettre `[apercu]` dans le message d'envoi) ajoute des captures du simulateur sur la branche `apercu`.

## Avec un Mac

`brew install xcodegen && xcodegen generate`, puis ouvre `RouteZ.xcodeproj` et choisis ton équipe de signature.

## Bluetooth

`Bike.swift` liste, lit et écoute, et n'envoie que des demandes de lecture autorisées (voir plus bas). `Capture.swift` (écran « Scanner la moto ») montre toutes les trames reçues et guide une capture à l'arrêt : des repères datés
(contact, 1re, ralenti, 3 000 tr/min) et les valeurs lues au tableau de bord sont écrits dans le journal, pour retrouver ensuite quel octet porte quoi.

Deux protocoles Rideology existent :

- **Z900 2025 et après (BLE5)** : décodé, voir https://github.com/Darthbob/kawa-nav/blob/HEAD/docs/PROTOCOL.md (GPL-3.0 : s'en servir comme documentation, sans copier de code).
- **Z900 2020-2024 (type 1)** : relevé sur une Z900 2020 en enregistrant Rideology le 25/12/2026. Décodage dans `Infos.swift`.

La moto reste muette tant qu'on ne lui demande rien. Une demande fait 20 octets, `XX` puis des zéros, écrits avec réponse sur `40E288BD…`.
Les réponses arrivent sur `399AAFB7…` (S) et `160C5A35…` (L) : identifiant, longueur, contenu.

| Demande | Réponse | Contenu, positions comptées depuis 0 |
|---|---|---|
| `02` | L `01 11`, 5 fois par seconde | 2-3 régime, 4-5 vitesse du compteur (8192 pour 100 km/h), 18 rapport (0 au point mort). 6 à 17 toujours à zéro, même en roulant : ni gaz ni angle |
| `02` | S `03 0C`, chaque seconde | 2-3 conso du moment en dixièmes, `0FFF` à l'arrêt (à vérifier), 4-6 compteur, 8 température moteur + 40 (à vérifier), 11 batterie en dixièmes de volt |
| `01` | S `02 12` et `07 0C` | `02 12` : 2-4 compteur, 5-7 trip A et 8-10 trip B en dixièmes de km, 11-12 conso (à vérifier), 15-16 temps en minutes, 17-18 : barres d'essence dans les bits 4 à 2 de 17, autonomie en km dans les 10 bits du bas, 1023 si absente (à vérifier), 19 vitesse moyenne (à vérifier) |
| `01` | S `07 0C` | échéances du tableau de bord : 2 jour (5 bits du bas), 3 mois, 4 année, 5-7 km de la révision ; 8 à 10 date de la vidange, 11 km restants divisés par 50. 12-13 inconnus. Confirmé avec un écran de Rideology |
| `08` | S `04 05` | 6 batterie |
| `09` | S `06 09` | date et heure |
| `07` | S `08 0A` | référence du compteur |
| `06` | S `05 07` | sans doute des réglages |

Confirmés par rapport à Rideology : compteur, trips, temps. Vitesse et rapport confirmés sur une sortie : la vitesse suit le GPS (environ 5 % au-dessus), et les tours par km/h baissent à chaque rapport, de 1 à 6. Jauge confirmée réservoir plein seulement. Le régime suit les coups de gaz, et la tension passe de 12,3 à 14,6 V moteur tournant.

`Bike.swift` n'envoie que `02` et `01`, après un appui sur « Lire en direct » ou dès que la moto est prête si « Tout automatique » est activé, et `06` (lecture des réglages) après un appui sur un mode dans le scanner
(type `Demande`). Une moto appairée se relie à l'iPhone et ne s'annonce plus : `reachKnown` la demande à iOS par son identifiant. N'ajoute aucun autre message sans l'accord d'Adrien :
`05` règle l'heure, `13` envoie le nom du téléphone, et le rôle de `14` est inconnu.

`Capture.swift` (écran « Scanner la moto ») montre toutes les trames et guide une capture à l'arrêt. Pendant une sortie en direct, la vitesse et l'angle
estimés au GPS sont notés dans le journal, sans la position, pour comparer avec la moto.

## Essence

La jauge et la conso lues sur la moto sont gardées dans le carnet (`FuelReading`) jusqu'au plein suivant. Une barre vaut un sixième du réservoir de 17 L : c'est une hypothèse, d'où les fourchettes.
Le prix au litre est la moyenne nationale publiée par https://data.economie.gouv.fr, demandée au plus deux fois par jour, sans envoyer de position. Un prix saisi à la main la remplace.

## Automatisation

`Pilote.swift` est lancé par `Demarrage` (délégué de l'appli), même quand iOS réveille l'appli sans l'afficher : il relie moto, GPS et carnet.
iOS réveille l'appli grâce à la connexion Bluetooth en attente et à l'identifiant de restauration, sauf si elle a été fermée en la balayant.
Pour démarrer le GPS à ce moment-là, la position doit être sur « Toujours ».

- `Conduite.swift` décide, sans GPS ni Bluetooth, donc testable seul : départ à 8 km/h, pause à la coupure du contact, fin 5 minutes après.
  Si le Bluetooth lâche en roulant, la sortie continue au GPS. Une sortie démarrée à la main n'est jamais arrêtée toute seule.
- `Vigie` (même fichier) : essence à 1 barre ou 40 km, moins de 11,8 V moteur arrêté, moins de 13 V moteur tournant.
- `Ravitaillement` (`Plein.swift`) : plein détecté si la jauge gagne 2 barres, ou 1 barre et 50 km d'autonomie, entre deux contacts.
  Il est marqué estimé et ne compte pas dans la conso de plein à plein.
