#!/bin/sh
# OSCam Stability ARMv7 static preview for Enigma2 / OpenATV (Zgemma H7, H11 and
# other ARMv7 receivers). Installs or upgrades side by side with the existing OSCam.
# Does not switch the selected softcam and does not change OSCam configuration.
# On upgrade, OSCam Stability is started again only if it was running before.
set -eu

tag=h11s-armv7-preview-2
base=https://github.com/Baniak88/oscam-stabilny/releases/download/$tag
pkg=oscam-stability_1.3.0_armv7-static-preview.ipk
service=/etc/init.d/softcam.oscam-stability
binary=/usr/lib/oscam-stability/oscam-arm
dest=/tmp/oscam-stability-preview
fail() { echo "BLAD: $*" >&2; exit 1; }

[ "$(id -u)" = 0 ] || fail "Uruchom jako root"
arch=$(uname -m)
case "$arch" in armv7*) ;; *) fail "Wymagany procesor ARMv7 (wykryto: $arch)" ;; esac
model=$(cat /proc/stb/info/model 2>/dev/null || echo nieznany)
echo "Dekoder: $model, CPU: $arch"
for tool in opkg sha256sum wget tar; do
    command -v "$tool" >/dev/null 2>&1 || fail "Brak programu $tool"
done
[ -d /etc/tuxbox/config ] || fail "Brak katalogu /etc/tuxbox/config"

was_running=0
if [ -x "$service" ]; then
    echo "Znaleziono zainstalowany OSCam Stability: aktualizacja."
    if "$service" status >/dev/null 2>&1; then
        was_running=1
    fi
fi

rm -rf "$dest"
mkdir -p "$dest"
echo "Pobieranie paczki $tag..."
wget -T 30 -O "$dest/$pkg" "$base/$pkg" || fail "Nie udalo sie pobrac paczki"
wget -T 30 -O "$dest/$pkg.sha256" "$base/$pkg.sha256" || fail "Nie udalo sie pobrac sumy SHA256"
(cd "$dest" && sha256sum -c "$pkg.sha256") || fail "Suma SHA256 sie nie zgadza"

backup=/root/oscam-stability-backup
mkdir -p "$backup"
chmod 700 "$backup"
archive="$backup/config-$(date +%Y%m%d-%H%M%S).tar.gz"
tar -czf "$archive" -C /etc tuxbox/config || fail "Kopia konfiguracji nie powiodla sie"
chmod 600 "$archive"
echo "Kopia konfiguracji: $archive"

echo "Instalacja paczki (bez opcji --force)..."
opkg install "$dest/$pkg" || fail "opkg install nie powiodl sie. Obecny OSCam nie zostal usuniety."

echo "Sprawdzanie binarki (bez uruchamiania CAM)..."
if "$binary" -V > "$dest/version.txt" 2>&1; then
    grep -E '^(Version|Compiler|DVB API support|Web interface support):' "$dest/version.txt" || cat "$dest/version.txt"
else
    cat "$dest/version.txt"
    fail "Binarka nie uruchamia sie na tym dekoderze. Nie uruchamiaj OSCam Stability."
fi

if [ "$was_running" = 1 ]; then
    echo "Ponowne uruchamianie OSCam Stability (dzialal przed aktualizacja)..."
    "$service" start || fail "Nie udalo sie uruchomic OSCam Stability po aktualizacji"
    echo "Gotowe. OSCam Stability dziala na nowej wersji."
else
    echo "Gotowe. OSCam Stability zainstalowany, ale NIE uruchomiony ani nie wybrany."
    echo "Wybierz go w Menu > Softcam albo uruchom: $service start"
    echo "Nie uruchamiaj dwoch OSCam jednoczesnie."
fi
