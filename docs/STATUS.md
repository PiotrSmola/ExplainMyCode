# ExplainMyCode • stan prac

- Etap **E13** (przegląd końcowy i druga beta) zakończony: PR #35 (dokumentacja, zrzuty, wersja), #36 (workflow Release) i link do wydania. Etapy E11–E13 to PR #26 i kolejne. Wersja 0.1.0-beta.2+3.
- Działa: telefon pionowo i poziomo, składak (ekran zewnętrzny, płasko, półotwarty z podziałem na zgięciu), tablet; motyw jasny, ciemny i systemowy; poprawki z dwóch przeklikań wersji na Linuksa i z przeglądów kodu (PLAN.md, E11–E13).
- Kontrole: `tool/check.sh` (analiza i formatowanie bez uwag, 352 testy; 8 testów zrzutów działa tylko z `SCREENSHOTS=1`), build release; GitHub Actions robi to samo dla każdego PR i pushu do main.
- Wydanie [v0.1.0-beta.2](https://github.com/PiotrSmola/ExplainMyCode/releases/tag/v0.1.0-beta.2) opublikowane przez workflow Release z taga właściciela na commicie 8135bf8: APK pobrany z publicznego linku, suma SHA-256 `01b6ac959f8b2b50908af6730c781b898623fc7f5a156b3ac7d4b5fe55c19185` zgodna, podpis v2 tymczasowym kluczem debug (certyfikat `928032bc…20dc`), versionCode 3, minSdk 24. Bezpośredni link na górze README. Wcześniejsze APK testowe (klucz `4cb824ec…8c89`) wymagają odinstalowania.
- Blokada: ta sesja nie może tworzyć tagów i wydań ani usuwać gałęzi na GitHubie (HTTP 403); wydania tworzy właściciel tagiem.
- Niezweryfikowane: fizyczny telefon, Fold i tablet (układy tylko w testach i zrzutach), nagrywanie i odsłuch, systemowy wybór pliku, TalkBack, przewidywany gest Wstecz, zabicie procesu przez system, aktualizacja z zachowaniem danych, prawdziwe API GitHuba (przeklikanie używało lokalnej atrapy z publicznych repozytoriów), film demonstracyjny.
- Decyzje: wydanie publikuje workflow Release po wypchnięciu taga przez właściciela; na jego życzenie bez sekretów `KEYSTORE_*` APK jest podpisany kluczem debug runnera (inny przy każdym wydaniu, więc kolejne wydanie wymaga odinstalowania poprzedniego), z sekretami stałym kluczem. Rozmiary liczone w KiB/MiB z etykietą KB/MB; ETagi pamiętane tylko do zamknięcia aplikacji (opisane w README); licencję wybiera właściciel.
- Następny krok: właściciel sprawdza wydanie na telefonie. Kolejne wydanie: podnieść wersję w pubspec.yaml i `docs/release-notes.md` przez PR, potem tag właściciela (WARSZTAT §6) i zmiana linku w README. Opcjonalnie sekrety `KEYSTORE_*`, aby wydania aktualizowały się bez utraty danych.

Zakres stały: 0 zł, Android, prywatne dane lokalne. ExplainMyCode przyjmuje link do dowolnego publicznego repo na github.com. Pobiera wybrane pliki anonimowo przez publiczny REST. Bez logowania, tokenów, listy dopuszczonych repo, ograniczenia do Darta, importu ZIP i wykonywania pobranego kodu. Przy limicie nauka z lokalnych kart. Pytania powstają lokalnie z tekstu i opcjonalnie składni. Źródło ustaleń: PLAN.md. Technika: REALIZACJA.md. Polecenia: WARSZTAT.md.

## Po każdym etapie zastąp stan powyżej

Zapisz w maksymalnie 15 wierszach: zadanie i gałąź, co działa, wykonane kontrole, niezweryfikowane elementy, decyzje, blokady, następne ID i pierwsze konkretne polecenie lub test. Nie przechowuj danych prywatnych. Historię odtwarzaj z Git.
