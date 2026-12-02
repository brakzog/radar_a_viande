# Mise en place Codemagic

## 1. Dépôt Git
Pousser le dossier `radar_a_viande` tel quel sur GitHub/GitLab/Bitbucket (privé conseillé).
Les dossiers `android/` et `ios/` sont volontairement absents (`.gitignore`) : Codemagic les génère à chaque build.
Dans Codemagic : Add application > choisir le dépôt > « Flutter App » > configuration par `codemagic.yaml`.

## 2. Android (APK à installer directement)
Créer une clé de signature une fois, et la garder précieusement (sans elle, impossible de mettre à jour l'appli installée) :
```bash
keytool -genkey -v -keystore radar.jks -keyalg RSA -keysize 2048 -validity 10000 -alias radar
```
Codemagic > Team settings > Code signing identities > Android keystores > Upload :
- fichier `radar.jks`, mot de passe du keystore, alias `radar`, mot de passe de la clé
- **Reference name : `radar_keystore`** (doit correspondre au yaml)

Lancer le workflow « Radar à viande Android (APK) » : l'APK est dans les artefacts du build.
Sur le téléphone : autoriser l'installation depuis la source (navigateur / Fichiers), installer.

Identifiant Android : `fr.rosati.radar_a_viande`.

## 3. iOS (TestFlight)
Prérequis : compte Apple Developer Program payant (TestFlight et Codemagic l'exigent).

1. App Store Connect > Utilisateurs et accès > Intégrations > clés API : créer une clé (rôle App Manager),
   télécharger le `.p8`, noter Issuer ID et Key ID.
2. Codemagic > Team settings > Integrations > Developer Portal > Manage keys > ajouter la clé,
   **nom : `radar_asc`** (doit correspondre au yaml).
3. Apple Developer > Identifiers : créer l'App ID **`fr.rosati.radarAViande`**
   (c'est l'identifiant que génère `flutter create --org fr.rosati --project-name radar_a_viande`).
4. App Store Connect > Apps > « + » : créer l'app avec ce bundle ID, nom « Radar à viande ».
5. Codemagic > Team settings > Code signing identities :
   - iOS certificates : générer ou importer un certificat **Apple Distribution**
   - iOS provisioning profiles : récupérer depuis le portail un profil **App Store** pour `fr.rosati.radarAViande`
6. Lancer le workflow « Radar à viande iOS (TestFlight) ». Le build part dans TestFlight
   (10 à 30 min de traitement côté Apple), puis s'installe via l'app TestFlight sur l'iPhone.
   Pour un usage perso, ajoute-toi en testeur interne : pas de validation Apple nécessaire.

## Numéros de version
`1.0.<numéro du build Codemagic>` sur les deux plateformes (`$PROJECT_BUILD_NUMBER`), toujours croissant.
