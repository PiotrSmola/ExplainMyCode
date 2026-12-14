# ExplainMyCode • stan prac

- Etap **E13** (przegląd końcowy i druga beta) zakończony: PR #35 (dokumentacja, zrzuty, wersja) i workflow Release z gałęzi `feat/release-workflow`. Etapy E11–E13 to PR #26 i kolejne. Wersja 0.1.0-beta.2+3.
- Działa: telefon pionowo i poziomo, składak (ekran zewnętrzny, płasko, półotwarty z podziałem na zgięciu), tablet; motyw jasny, ciemny i systemowy; poprawki z dwóch przeklikań wersji na Linuksa i z przeglądów kodu (PLAN.md, E11–E13).
- Kontrole: `tool/check.sh` (analiza i formatowanie bez uwag, 352 testy; 8 testów zrzutów działa tylko z `SCREENSHOTS=1`), build release; GitHub Actions robi to samo dla każdego PR i pushu do main.
- APK `explain-my-code-v0.1.0-beta.2.apk` zbudowany przez `tool/package.sh` z kodu, który po scaleniu #35 jest na main: podpis zgodny z kluczem, versionCode 3, SHA-256 `a90a72a091703eaef9d4a4439fd078ef1277e426f01798019eab32eb30186d28`. Podpisany tym samym tymczasowym kluczem testowym co beta.1 (certyfikat `4cb824ec…8c89`), więc instaluje się jako aktualizacja beta.1; przekazany właścicielowi do próby na telefonie.
- Blokada: ta sesja nie może tworzyć tagów i wydań ani usuwać gałęzi na GitHubie (HTTP 403), dlatego README nadal mówi, że APK nie jest opublikowany.
- Niezweryfikowane: fizyczny telefon, Fold i tablet (układy tylko w testach i zrzutach), nagrywanie i odsłuch, systemowy wybór pliku, TalkBack, przewidywany gest Wstecz, zabicie procesu przez system, aktualizacja z zachowaniem danych, prawdziwe API GitHuba (przeklikanie używało lokalnej atrapy z publicznych repozytoriów), film demonstracyjny.
- Decyzje: wydanie publikuje workflow Release po wypchnięciu taga przez właściciela; na jego życzenie bez sekretów `KEYSTORE_*` APK jest podpisany kluczem debug runnera (inny przy każdym wydaniu, więc kolejne wydanie wymaga odinstalowania poprzedniego), z sekretami stałym kluczem. Rozmiary liczone w KiB/MiB z etykietą KB/MB; ETagi pamiętane tylko do zamknięcia aplikacji (opisane w README); licencję wybiera właściciel.
- Następny krok (właściciel): `git pull`, `git tag -a v0.1.0-beta.2 -m "ExplainMyCode 0.1.0-beta.2" <commit na main z workflow Release>`, `git push origin v0.1.0-beta.2` (WARSZTAT §6); workflow zbuduje, sprawdzi i opublikuje APK z `.sha256`. Potem: pobrać plik z wydania, sprawdzić sumę i podpis, dodać bezpośredni link na górze README, zamknąć #11. APK z kluczem debug nie zainstaluje się na wersję testową: najpierw ją odinstalować.

Zakres stały: 0 zł, Android, prywatne dane lokalne. ExplainMyCode przyjmuje link do dowolnego publicznego repo na github.com. Pobiera wybrane pliki anonimowo przez publiczny REST. Bez logowania, tokenów, listy dopuszczonych repo, ograniczenia do Darta, importu ZIP i wykonywania pobranego kodu. Przy limicie nauka z lokalnych kart. Pytania powstają lokalnie z tekstu i opcjonalnie składni. Źródło ustaleń: PLAN.md. Technika: REALIZACJA.md. Polecenia: WARSZTAT.md.

## Po każdym etapie zastąp stan powyżej

Zapisz w maksymalnie 15 wierszach: zadanie i gałąź, co działa, wykonane kontrole, niezweryfikowane elementy, decyzje, blokady, następne ID i pierwsze konkretne polecenie lub test. Nie przechowuj danych prywatnych. Historię odtwarzaj z Git.
