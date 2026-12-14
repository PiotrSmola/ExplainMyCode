# ExplainMyCode • stan prac

- Etap **E10** prawie zakończony (issue #11 otwarte, PR #22). Gotowe: ręczna ocena kart (29/30 sensownych), poprawki generatora, testy wielu repozytoriów i ponownego otwarcia bazy, własna ikona, README, notatki wydania, wersja 0.1.0-beta.1+2.
- APK `explain-my-code-v0.1.0-beta.1.apk` zbudowany przez `tool/package.sh` z commita 95df785 na main: podpis v2 zgodny z kluczem, versionCode 2, minSdk 24, SHA-256 `dfe5a37df2805745ca48952f880e7eb2bf4597f0ba76ab84783985ef3b79fcde`. Podpisany tymczasowym kluczem testowym (certyfikat `4cb824ec…8c89`), bo stały klucz zostaje u właściciela; przekazany właścicielowi bezpośrednio do próby na telefonie.
- Blokada: ta sesja nie może tworzyć tagów ani wydań na GitHubie (HTTP 403), dlatego README nadal mówi, że APK nie jest opublikowany.
- Kontrole: analiza bez uwag, 135 testów (w tym dostępność), build release.
- Niezweryfikowane: telefon (instalacja, nagrywanie, systemowy wybór pliku, aktualizacja z zachowaniem danych), film demonstracyjny.
- Następny krok (właściciel): zbudować tę samą wersję własnym kluczem (`tool/package.sh`, WARSZTAT §6) na commicie 95df785, opublikować pre-release `v0.1.0-beta.1`, sprawdzić pobranie i sumę, dodać bezpośredni link na górze README, zamknąć #11.

Zakres stały: 0 zł, Android, prywatne dane lokalne. ExplainMyCode przyjmuje link do dowolnego publicznego repo na github.com. Pobiera wybrane pliki anonimowo przez publiczny REST. Bez logowania, tokenów, listy dopuszczonych repo, ograniczenia do Darta, importu ZIP i wykonywania pobranego kodu. Przy limicie nauka z lokalnych kart. Pytania powstają lokalnie z tekstu i opcjonalnie składni. Źródło ustaleń: PLAN.md. Technika: REALIZACJA.md. Polecenia: WARSZTAT.md.

## Po każdym etapie zastąp stan powyżej

Zapisz w maksymalnie 15 wierszach: zadanie i gałąź, co działa, wykonane kontrole, niezweryfikowane elementy, decyzje, blokady, następne ID i pierwsze konkretne polecenie lub test. Nie przechowuj danych prywatnych. Historię odtwarzaj z Git.
