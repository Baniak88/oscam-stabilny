#!/bin/sh
# Tune OSCam for several CCcam lines: ask two lines in parallel, switch quickly
# from a stalled line and reconnect hung CCcam connections sooner.
#
# Usage (as root):  sh tune-multiline.sh [config_dir]
#                   sh tune-multiline.sh --restore BACKUP.tar.gz
# Only the keys listed below are changed; everything else stays as it was.
# A backup of the config directory is made before any change.
set -eu

fail() { echo "BLAD: $*" >&2; exit 1; }
[ "$(id -u)" = 0 ] || fail "Uruchom jako root"

if [ "${1:-}" = "--restore" ]; then
    [ -f "${2:-}" ] || fail "Podaj plik kopii: --restore /root/oscam-stability-backup/....tar.gz"
    tar -xzf "$2" -C / || fail "Przywracanie nie powiodlo sie"
    echo "Przywrocono konfiguracje z $2. Zrestartuj softcam: /etc/init.d/softcam restart"
    exit 0
fi

# [global] in oscam.conf
#  lb_mode=1            fastest line first (by measured ECM time)
#  lb_nbest_readers=2   every ECM goes to the 2 best lines at once; first answer wins
#  fallbacktimeout=1500 ask the remaining lines after 1.5 s without an answer
#  clienttimeout=5000   give up an ECM after 5 s
GLOBAL_KEYS="lb_mode=1;lb_nbest_readers=2;fallbacktimeout=1500;clienttimeout=5000"
# every [reader] with protocol = cccam in oscam.server
#  ccckeepalive=1       keep the connection open between channel changes
#  cccreconnect=4000    reconnect a line that has not answered an ECM for 4 s
#  reconnecttimeout=30  retry a dropped line every 30 s
READER_KEYS="ccckeepalive=1;cccreconnect=4000;reconnecttimeout=30"

find_dir() {
    if [ -n "${1:-}" ]; then echo "$1"; return; fi
    if [ -f /etc/oscam-stability.configdir ]; then
        IFS= read -r d < /etc/oscam-stability.configdir || true
        [ -n "${d:-}" ] && { echo "$d"; return; }
    fi
    for d in /etc/tuxbox/config /etc/tuxbox/config/oscam* /etc/oscam /var/tuxbox/config; do
        [ -f "$d/oscam.conf" ] && [ -f "$d/oscam.server" ] && { echo "$d"; return; }
    done
}
dir=$(find_dir "${1:-}")
[ -n "$dir" ] || fail "Nie znaleziono oscam.conf. Podaj katalog: sh tune-multiline.sh /sciezka"
[ -f "$dir/oscam.conf" ] || fail "Brak $dir/oscam.conf"
[ -f "$dir/oscam.server" ] || fail "Brak $dir/oscam.server"
echo "Katalog konfiguracji: $dir"

# set_keys MODE FILE KEYS > OUT
# MODE global: section [global]; MODE cccam: [reader] sections with protocol = cccam
set_keys() {
    awk -v mode="$1" -v keys="$3" '
    function trim(s) { gsub(/^[ \t\r]+|[ \t\r]+$/, "", s); return s }
    function flush(   i) {
        if (!target[blk]) return
        for (i = 1; i <= n; i++) if (!(blk SUBSEP k[i] in seen)) print k[i] " = " v[i]
    }
    function blanks() { while (nb > 0) { print ""; nb-- } }
    BEGIN {
        n = split(keys, kv, ";")
        for (i = 1; i <= n; i++) { split(kv[i], p, "="); k[i] = p[1]; v[i] = p[2]; idx[p[1]] = i }
    }
    NR == FNR {
        line = trim($0)
        if (line ~ /^\[/) { b++; name[b] = tolower(line) }
        else if (b && line !~ /^#/ && index(line, "=")) {
            key = tolower(trim(substr(line, 1, index(line, "=") - 1)))
            val = tolower(trim(substr(line, index(line, "=") + 1)))
            if (key == "protocol" && val == "cccam") cc[b] = 1
        }
        next
    }
    FNR == 1 {
        for (i = 1; i <= b; i++) {
            if (mode == "global" && name[i] == "[global]") { target[i] = 1; found = 1 }
            if (mode == "cccam" && name[i] == "[reader]" && cc[i]) { target[i] = 1; found = 1 }
        }
    }
    {
        line = trim($0)
        if (line ~ /^\[/) { flush(); blanks(); blk++; print; next }
        if (target[blk] && line == "") { nb++; next }
        blanks()
        if (target[blk] && line !~ /^#/ && index(line, "=")) {
            key = tolower(trim(substr(line, 1, index(line, "=") - 1)))
            if (key in idx) {
                if (!(blk SUBSEP key in seen)) print key " = " v[idx[key]]
                seen[blk, key] = 1
                next
            }
        }
        print
    }
    END {
        flush(); blanks()
        if (mode == "global" && !found) {
            print ""; print "[global]"
            for (i = 1; i <= n; i++) print k[i] " = " v[i]
        }
        if (mode == "cccam" && !found) print "UWAGA: brak readerow CCcam w oscam.server" > "/dev/stderr"
    }' "$2" "$2"
}

tmp=$(mktemp -d /tmp/oscam-tune.XXXXXX)
trap 'rm -rf "$tmp"' EXIT HUP INT TERM
set_keys global "$dir/oscam.conf" "$GLOBAL_KEYS" > "$tmp/oscam.conf" || fail "Blad przetwarzania oscam.conf"
set_keys cccam "$dir/oscam.server" "$READER_KEYS" > "$tmp/oscam.server" || fail "Blad przetwarzania oscam.server"
[ -s "$tmp/oscam.conf" ] && [ -s "$tmp/oscam.server" ] || fail "Pusty wynik, nic nie zmieniono"

changed=0
for f in oscam.conf oscam.server; do
    if ! cmp -s "$dir/$f" "$tmp/$f"; then
        changed=1
        echo "--- zmiany w $f ---"
        diff -u "$dir/$f" "$tmp/$f" || true
    fi
done
[ "$changed" = 1 ] || { echo "Konfiguracja jest juz ustawiona. Nic nie zmieniono."; exit 0; }

backup=/root/oscam-stability-backup
mkdir -p "$backup"
chmod 700 "$backup"
archive="$backup/config-before-tune-$(date +%Y%m%d-%H%M%S).tar.gz"
abs=$(cd "$dir" && pwd -P)
tar -czf "$archive" -C / "${abs#/}" || fail "Kopia konfiguracji nie powiodla sie"
chmod 600 "$archive"

for f in oscam.conf oscam.server; do
    cat "$tmp/$f" > "$dir/$f" || fail "Zapis $dir/$f nie powiodl sie (kopia: $archive)"
done
echo "Zapisano. Kopia: $archive"
echo "Cofniecie: sh $0 --restore $archive"
echo "Zrestartuj softcam, aby zmiany zadzialaly: /etc/init.d/softcam restart"
