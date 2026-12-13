# OSCam Stability 1.3.0

Wersja dla OpenATV na ARMv7 i ARM64. Bazuje na OSCam ze Streamboard
(commit 7476c3278853149e9beb6bba08f115763830ea0c). Licencja w [COPYING](COPYING).

## Zmiany

- Widoczny pasek przewijania na desktopie i stopka poniżej rozwijanych paneli.
- Jasny, kompaktowy widok Status i spójna tabela pełnego statusu, także na telefonie.
- Status pokazuje problemy na górze, filtruje po nazwie i umożliwia wstrzymanie odświeżania.
- Panel pokazuje czas ostatniej próbki i odczytu, stan połączenia, ECM i limity aktywnej konfiguracji.
- Po błędzie WebIF zachowuje poprzedni odczyt i wydłuża odstęp między próbami do 60 sekund.
- Status korzysta z aktualizacji danych zamiast automatycznego przeładowania całej strony.
- W standardowym trybie CCcam (bez extended mode) okresowa kontrola sprawdza także
  oczekiwanie na odpowiedź, nawet przy włączonym keepalive. Używa istniejącego progu
  `cccreconnect` (domyślnie 12000 ms) i istniejącej procedury ponownego połączenia.
  Kontrola jest okresowa, więc próg nie jest gwarantowanym momentem ponownego połączenia.
- Zerowy albo nieprawidłowo krótki `clienttimeout` wraca do domyślnych 5000 ms.
  Prawidłowe wartości zachowują dotychczasowe działanie.

## Instalacja i testy

Pakiet IPK korzysta z dotychczasowego katalogu konfiguracji. Instalacja aktualizacji
może zatrzymać proces na czas wymiany binarki. Po aktualizacji uruchom ponownie
`oscam-stability` w menu Softcam. Instrukcja kompilacji jest w
[openatv-package/BUILD.txt](openatv-package/BUILD.txt).

Kompilacje ARMv7 i ARM64 sprawdzono w QEMU. Panel sprawdzono w Chromium przy
320, 390 i 1440 px. Reakcję na brak odpowiedzi CCcam sprawdzono w symulacji.
Test odbioru na fizycznym dekoderze wymaga porównania przed i po aktualizacji.

## Instalacja przez terminal OpenATV

Po opublikowaniu skompilowanego pakietu w **GitHub Releases**, z nazwą
`oscam-stability_1.3.0_all.ipk` i plikiem kontrolnym
`oscam-stability_1.3.0_all.ipk.sha256`, wykonaj jako root:

```sh
wget -O /tmp/oscam-install.sh https://raw.githubusercontent.com/Baniak88/oscam-stabilny/main/install.sh && sh /tmp/oscam-install.sh
```

Instalator wymaga OpenATV z `opkg`, narzędzia `sha256sum` oraz
`wget` lub `curl`. Sprawdza sumę SHA256 pakietu przed instalacją,
wykonuje kopię katalogu `/etc/tuxbox/config` w `/tmp`, a następnie
wywołuje `opkg install`. **Kopia w /tmp nie jest trwała po restarcie**, więc
przenieś ją na USB lub inny trwały nośnik. Skrypt nie instaluje pakietu,
jeżeli odpowiedni plik Release nie jest dostępny. Wersja skryptu jest
przypięta do pakietu 1.3.0. Pakiet zawiera binarki ARMv7 i ARM64,
a wybór właściwej obsługuje usługa uruchomieniowa.

Aby utworzyć sumę kontrolną po kompilacji:

```sh
sha256sum oscam-stability_1.3.0_all.ipk > oscam-stability_1.3.0_all.ipk.sha256
```

## Kilka linii CCcam: szybkie i stabilne ustawienia

Domyślnie OSCam wysyła każdy ECM tylko do jednej linii (`lb_nbest_readers = 1`).
Gdy ta linia się zatnie, czeka `fallbacktimeout` (2500 ms), a zawieszone połączenie
CCcam zrywa dopiero po `cccreconnect` (12000 ms). Skrypt
[enigma2/tune-multiline.sh](enigma2/tune-multiline.sh) ustawia:

| Plik | Klucz | Wartość | Efekt |
|---|---|---|---|
| oscam.conf `[global]` | `lb_mode` | 1 | najpierw najszybsza linia |
| | `lb_nbest_readers` | 2 | ECM idzie do 2 linii naraz, wygrywa szybsza |
| | `fallbacktimeout` | 1500 | pozostałe linie pytane po 1,5 s |
| | `clienttimeout` | 5000 | limit czasu ECM |
| oscam.server, readery `cccam` | `ccckeepalive` | 1 | połączenie utrzymywane między zmianami kanałów |
| | `cccreconnect` | 4000 | ponowne połączenie linii, która nie odpowiada 4 s |
| | `reconnecttimeout` | 30 | ponowna próba zerwanej linii co 30 s |

Pozostałe ustawienia nie są zmieniane. Przed zapisem skrypt pokazuje różnice i robi
kopię katalogu konfiguracji w `/root/oscam-stability-backup/`. Cofnięcie:
`sh tune-multiline.sh --restore <plik kopii>`. Dwie linie naraz podwajają liczbę
zapytań ECM wysyłanych do dostawców.
