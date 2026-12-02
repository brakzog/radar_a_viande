#!/usr/bin/env python3
"""
Applique la configuration Android/iOS de Radar a viande sur les dossiers generes par `flutter create`.
A lancer une fois, depuis la racine du projet :  python3 tool/configure_platforms.py
Le script est idempotent (relancable sans dupliquer).
"""
import plistlib
import re
import shutil
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
APP_NAME = "Radar à viande"
TASK_ID = "fr.rosati.radaraviande.check"  # identique a kTaskId dans lib/checker.dart


def fail(msg):
    sys.exit(f"ERREUR : {msg}\nAs-tu bien lance `flutter create` d'abord ? (voir README)")


# ----------------------------------------------------------------------------- Android
manifest = ROOT / "android/app/src/main/AndroidManifest.xml"
if not manifest.exists():
    fail(f"{manifest} introuvable")
m = manifest.read_text(encoding="utf-8")

perms = [
    "android.permission.INTERNET",
    "android.permission.ACCESS_COARSE_LOCATION",
    "android.permission.ACCESS_FINE_LOCATION",
    "android.permission.POST_NOTIFICATIONS",
]
missing = [p for p in perms if p not in m]
if missing:
    lines = "".join(f'    <uses-permission android:name="{p}" />\n' for p in missing)
    m = re.sub(r"(<manifest[^>]*>\n)", r"\1" + lines.replace("\\", "\\\\"), m, count=1)

m = re.sub(r'android:label="[^"]*"', f'android:label="{APP_NAME}"', m, count=1)

if '<data android:scheme="https"' not in m:
    queries = (
        "    <queries>\n"
        "        <intent>\n"
        "            <action android:name=\"android.intent.action.VIEW\" />\n"
        "            <data android:scheme=\"https\" />\n"
        "        </intent>\n"
        "    </queries>\n"
    )
    if "<queries>" in m:
        m = m.replace("<queries>\n", "<queries>\n" + "\n".join(queries.splitlines()[1:-1]) + "\n", 1)
    else:
        m = m.replace("</manifest>", queries + "</manifest>", 1)
manifest.write_text(m, encoding="utf-8")
print("OK  AndroidManifest.xml : permissions, nom, <queries>")

gradle = ROOT / "android/app/build.gradle.kts"
if not gradle.exists():
    fail(f"{gradle} introuvable (projet Groovy ? adapter a la main, cf. README)")
g = gradle.read_text(encoding="utf-8")
# flutter_local_notifications 23 : compileSdk >= 37 et desugaring
g = re.sub(r"compileSdk\s*=\s*[^\n]+", "compileSdk = 37", g, count=1)
if "isCoreLibraryDesugaringEnabled" not in g:
    g = re.sub(r"(compileOptions\s*\{\n)", r"\1        isCoreLibraryDesugaringEnabled = true\n", g, count=1)
if "desugar_jdk_libs" not in g:
    g += '\ndependencies {\n    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")\n}\n'
# Signature release : keystore Codemagic si present (CM_KEYSTORE_PATH...), sinon cle debug.
# Une cle stable est indispensable pour installer les mises a jour par-dessus l'ancienne version.
if 'create("release")' not in g:
    signing = '''    signingConfigs {
        create("release") {
            val ks = System.getenv("CM_KEYSTORE_PATH")
            if (ks != null) {
                storeFile = file(ks)
                storePassword = System.getenv("CM_KEYSTORE_PASSWORD")
                keyAlias = System.getenv("CM_KEY_ALIAS")
                keyPassword = System.getenv("CM_KEY_PASSWORD")
            }
        }
    }

'''
    g = re.sub(r"(\n    buildTypes \{)", "\n" + signing.rstrip("\n").replace("\\", "\\\\") + "\n\\1", g, count=1)
    g = g.replace(
        'signingConfig = signingConfigs.getByName("debug")',
        'signingConfig = signingConfigs.getByName(\n'
        '                if (System.getenv("CM_KEYSTORE_PATH") != null) "release" else "debug"\n'
        '            )',
        1,
    )
gradle.write_text(g, encoding="utf-8")
print("OK  build.gradle.kts : compileSdk 37, desugaring, signature release")

# ----------------------------------------------------------------------------- iOS
plist_path = ROOT / "ios/Runner/Info.plist"
if not plist_path.exists():
    fail(f"{plist_path} introuvable")
with plist_path.open("rb") as f:
    pl = plistlib.load(f)
pl["CFBundleDisplayName"] = APP_NAME
pl["NSLocationWhenInUseUsageDescription"] = (
    "Ta position sert à chercher les prix relevés dans les magasins autour de toi (Open Prices)."
)
modes = pl.setdefault("UIBackgroundModes", [])
for mode in ("fetch", "processing"):
    if mode not in modes:
        modes.append(mode)
ids = pl.setdefault("BGTaskSchedulerPermittedIdentifiers", [])
if TASK_ID not in ids:
    ids.append(TASK_ID)
with plist_path.open("wb") as f:
    plistlib.dump(pl, f)
print("OK  Info.plist : nom, localisation, taches de fond")

shutil.copy(ROOT / "platform_files/ios/AppDelegate.swift", ROOT / "ios/Runner/AppDelegate.swift")
print("OK  AppDelegate.swift remplace")

# workmanager : iOS 14 minimum (le template Flutter actuel cible deja 15.0 : on ne baisse jamais)
def _min14(match):
    v = match.group(1)
    return f"platform :ios, '{v if float(v.split('.')[0]) >= 14 else '14.0'}'"

podfile = ROOT / "ios/Podfile"
if podfile.exists():
    p = podfile.read_text(encoding="utf-8")
    p = re.sub(r"^#?\s*platform :ios, '([\d.]+)'", _min14, p, count=1, flags=re.M)
    podfile.write_text(p, encoding="utf-8")
pbx = ROOT / "ios/Runner.xcodeproj/project.pbxproj"
if pbx.exists():
    t = pbx.read_text(encoding="utf-8")
    t = re.sub(r"IPHONEOS_DEPLOYMENT_TARGET = 1[0-3]\.\d+;", "IPHONEOS_DEPLOYMENT_TARGET = 14.0;", t)
    pbx.write_text(t, encoding="utf-8")
print("OK  iOS 14.0 minimum")
print("\nTermine. Ensuite : flutter pub get && flutter run")
