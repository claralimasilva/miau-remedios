#!/usr/bin/env bash
set -euo pipefail
PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ANDROID_DIR="$PROJECT_DIR/android/app/src/main"
MANIFEST="$ANDROID_DIR/AndroidManifest.xml"
RES_DIR="$ANDROID_DIR/res"
APP_LABEL="Miau Remédios"
if [[ ! -f "$MANIFEST" ]]; then
  echo "ERRO: AndroidManifest.xml não encontrado. Execute: flutter create --platforms=android ."
  exit 1
fi
for density in mdpi hdpi xhdpi xxhdpi xxxhdpi; do
  mkdir -p "$RES_DIR/mipmap-$density"
  cp "$PROJECT_DIR/android-res/mipmap-$density/ic_launcher.png" "$RES_DIR/mipmap-$density/ic_launcher.png"
  cp "$PROJECT_DIR/android-res/mipmap-$density/ic_launcher_round.png" "$RES_DIR/mipmap-$density/ic_launcher_round.png"
  cp "$PROJECT_DIR/android-res/mipmap-$density/ic_launcher_foreground.png" "$RES_DIR/mipmap-$density/ic_launcher_foreground.png"
done
mkdir -p "$RES_DIR/mipmap-anydpi-v26" "$RES_DIR/drawable" "$RES_DIR/values" "$RES_DIR/raw"
cp "$PROJECT_DIR/android-res/mipmap-anydpi-v26/ic_launcher.xml" "$RES_DIR/mipmap-anydpi-v26/ic_launcher.xml"
cp "$PROJECT_DIR/android-res/mipmap-anydpi-v26/ic_launcher_round.xml" "$RES_DIR/mipmap-anydpi-v26/ic_launcher_round.xml"
# A camada da frente do ícone adaptativo agora é um PNG por densidade
# (gerado por scripts/gerar_imagens.py); remove o vetor antigo, se existir.
rm -f "$RES_DIR/drawable/ic_launcher_foreground.xml"
cp "$PROJECT_DIR/android-res/drawable/ic_stat_miau.xml" "$RES_DIR/drawable/ic_stat_miau.xml"
cp "$PROJECT_DIR/android-res/raw/miau_alerta.wav" "$RES_DIR/raw/miau_alerta.wav"
cp "$PROJECT_DIR/android-res/raw/miau_alarme.wav" "$RES_DIR/raw/miau_alarme.wav"
rm -f "$RES_DIR/raw/miau_alarme_com_miau.wav" # Gradle gera o recurso combinado.
cp "$PROJECT_DIR/android-res/raw/keep.xml" "$RES_DIR/raw/keep.xml"
cp "$PROJECT_DIR/android-res/values/ic_launcher_background.xml" "$RES_DIR/values/ic_launcher_background.xml"
python3 - "$MANIFEST" "$APP_LABEL" <<'PY'
from pathlib import Path
import re, sys, xml.sax.saxutils
path = Path(sys.argv[1]); label = xml.sax.saxutils.escape(sys.argv[2])
text = path.read_text(encoding='utf-8')
# Required Android runtime and exact-alarm permissions.
permissions = ['android.permission.POST_NOTIFICATIONS', 'android.permission.SCHEDULE_EXACT_ALARM', 'android.permission.RECEIVE_BOOT_COMPLETED', 'android.permission.VIBRATE', 'android.permission.USE_FULL_SCREEN_INTENT', 'android.permission.REQUEST_INSTALL_PACKAGES', 'android.permission.INTERNET']
for permission in permissions:
    tag = f'<uses-permission android:name="{permission}" />'
    if permission not in text:
        text = re.sub(r'(<manifest\b[^>]*>)', r'\1\n    ' + tag, text, count=1)
m = re.search(r'<application\b[^>]*>', text, flags=re.S)
if not m: raise SystemExit('Tag <application> não encontrada')
tag = m.group(0)
attrs = {'android:label': label, 'android:icon': '@mipmap/ic_launcher', 'android:roundIcon': '@mipmap/ic_launcher_round'}
for key, value in attrs.items():
    pat = rf'\b{re.escape(key)}\s*=\s*"[^"]*"'
    rep = f'{key}="{value}"'
    tag = re.sub(pat, rep, tag, count=1) if re.search(pat, tag) else tag[:-1] + f' {rep}>'
text = text[:m.start()] + tag + text[m.end():]

# Scheduled local notifications need both receivers. Without them, Android
# accepts the permissions but the AlarmManager broadcasts are not delivered
# to the Flutter local notifications plugin.
receivers = [
    '''    <receiver android:name=".AlarmReconcileReceiver" android:exported="false">
        <intent-filter>
            <action android:name="android.intent.action.BOOT_COMPLETED" />
            <action android:name="android.intent.action.MY_PACKAGE_REPLACED" />
            <action android:name="android.intent.action.TIME_SET" />
            <action android:name="android.intent.action.TIMEZONE_CHANGED" />
        </intent-filter>
    </receiver>''',
    '''    <receiver android:exported="false" android:name="com.dexterous.flutterlocalnotifications.ScheduledNotificationReceiver" />''',
    '''    <receiver android:exported="false" android:name="com.dexterous.flutterlocalnotifications.ScheduledNotificationBootReceiver">
        <intent-filter>
            <action android:name="android.intent.action.BOOT_COMPLETED" />
            <action android:name="android.intent.action.MY_PACKAGE_REPLACED" />
            <action android:name="android.intent.action.QUICKBOOT_POWERON" />
            <action android:name="com.htc.intent.action.QUICKBOOT_POWERON" />
        </intent-filter>
    </receiver>''',
]
for receiver in receivers:
    match = re.search(r'android:name="([^"]+)"', receiver)
    receiver_name = match.group(1)
    if f'android:name="{receiver_name}"' not in text:
        text = re.sub(r'</application>', receiver + '\n</application>', text, count=1)

path.write_text(text, encoding='utf-8')
PY
echo "Configuração aplicada: ícones, som Miau, permissões e receivers de alarmes locais, nome externo '${APP_LABEL}'."




