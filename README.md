# Radar à viande

Appli Flutter (Android + iOS) qui surveille le prix de la côte de bœuf et envoie une notification
quand elle est en promo, ou sous un seuil en €/kg que tu choisis.

## Build via Codemagic
Voir `CODEMAGIC.md` : `codemagic.yaml` génère les dossiers natifs, les configure et produit l'APK Android et l'IPA iOS (TestFlight).

## Installation en local (optionnel)

Prérequis : Flutter 3.44 ou plus récent (`flutter --version`, sinon `flutter upgrade`),
Android SDK plateforme 37 (Android Studio > SDK Manager), Xcode pour iOS.

```bash
cd radar_a_viande
flutter create --org fr.rosati --project-name radar_a_viande --platforms android,ios .
python3 tool/configure_platforms.py
flutter pub get
flutter run            # Android ou iPhone branché
```

`flutter create .` génère les dossiers `android/` et `ios/` sans toucher à `lib/` ni `pubspec.yaml`.
Le script ajoute ensuite :
- Android : permissions (Internet, localisation, notifications), nom « Radar à viande », compileSdk 37 et desugaring
  (exigés par flutter_local_notifications 23).
- iOS : nom affiché, texte de la permission de localisation, modes de fond `fetch` + `processing`,
  identifiant de tâche `fr.rosati.radaraviande.check`, `AppDelegate.swift` adapté, iOS 14 minimum (workmanager).

Si `ios/Podfile` n'existait pas encore au moment du script (il est parfois créé au premier build iOS),
relance `python3 tool/configure_platforms.py` après ce premier build.

iOS sur ton iPhone : ouvrir `ios/Runner.xcworkspace` dans Xcode, choisir ton équipe dans
Signing & Capabilities (un compte Apple gratuit suffit, l'appli expire alors au bout de 7 jours).

## Sources (testées le 02/12/2026)

| Source | Données | Statut |
|---|---|---|
| Lidl | API JSON de lidl.fr : offres en magasin (tous les Lidl de France), prix barré, % remise, €/kg | intégrée |
| Système U | page de recherche coursesu.com du magasin choisi : prix, type de promo, €/kg | intégrée |
| Open Prices | prix relevés par la communauté autour de toi | intégrée, quasi vide pour l'instant |
| Leclerc, Intermarché, Carrefour | protections anti-robot (DataDome, Cloudflare) | non intégrées |
| Auchan | recherche inexploitable hors navigateur | non intégrée |

Magasins U : détectés automatiquement dans le rayon (OpenStreetMap pour la liste des Super U / Hyper U / U Express,
puis vérification que la page drive coursesu.com existe ; résultat gardé 7 jours). Un magasin manquant peut être
ajouté à la main (fin de l'URL de sa page drive, ex. `drive-hyperu-lesarcs`).

## Tâche de fond
- Android : WorkManager, à l'intervalle choisi (6 h par défaut).
- iOS : c'est le système qui décide quand lancer la tâche (souvent quelques fois par jour au mieux,
  moins si l'appli est peu ouverte). « Vérifier maintenant » reste le moyen fiable sur iPhone.
- La tâche de fond n'utilise pas le GPS : elle reprend la dernière position prise appli ouverte (Open Prices seulement).

## Limites
Lidl et Système U n'ont pas d'API officielle : ce sont les appels de leurs sites, à usage personnel
(une requête toutes les quelques heures). Un changement de site peut casser une source ; les autres continuent
et l'erreur s'affiche sous « Vérifier maintenant ». Un « HTTP 403 » signifie une protection anti-robot.

## Structure
```
lib/main.dart              écran principal
lib/checker.dart           vérification, notifications, tâche de fond
lib/settings.dart          réglages (shared_preferences)
lib/web_client.dart        HTTP + cookies (dart:io)
lib/sources/lidl.dart      lib/sources/systeme_u.dart      lib/sources/open_prices.dart
tool/configure_platforms.py
platform_files/ios/AppDelegate.swift
```
