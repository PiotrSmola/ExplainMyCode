# ExplainMyCode • stan prac

- Etap **E02** zakończony (gałąź `feat/E02-github-client`, issue #3). Działa: metadane → najnowszy commit gałęzi domyślnej → drzewo (pełne lub katalogami) → wybór do 3 plików z filtrami i propozycjami → pobranie i podgląd z numerami linii. Licznik pozostałych zapytań z nagłówków.
- Kontrole: `bash tool/check.sh` – analiza bez uwag, 39 testów. Klient testowany na fikcyjnym transporcie (nagłówki, 304, 404/403/429/409, przekierowania, obcięte drzewo, Base64, limity).
- Próba ręczna na prawdziwym API z kontenera: PiotrSmola/ExplainMyCode przeszło metadane, commit, drzewo i propozycje. Inne repozytoria blokuje proxy środowiska roboczego (403), więc pełną próbę na obcych repo trzeba zrobić na telefonie.
- Niezweryfikowane: telefon, rzeczywisty limit 60/h bez tokenu.
- Następny krok **E03** (#4): Drift (wersje z WARSZTAT.md), schemaVersion 1, zapis projektu, migawki, wpisów i źródeł, biblioteka offline, usuwanie projektu.

Zakres stały: 0 zł, Android, prywatne dane lokalne. ExplainMyCode przyjmuje link do dowolnego publicznego repo na github.com. Pobiera wybrane pliki anonimowo przez publiczny REST. Bez logowania, tokenów, listy dopuszczonych repo, ograniczenia do Darta, importu ZIP i wykonywania pobranego kodu. Przy limicie nauka z lokalnych kart. Pytania powstają lokalnie z tekstu i opcjonalnie składni. Źródło ustaleń: PLAN.md. Technika: REALIZACJA.md. Polecenia: WARSZTAT.md.

## Po każdym etapie zastąp stan powyżej

Zapisz w maksymalnie 15 wierszach: zadanie i gałąź, co działa, wykonane kontrole, niezweryfikowane elementy, decyzje, blokady, następne ID i pierwsze konkretne polecenie lub test. Nie przechowuj danych prywatnych. Historię odtwarzaj z Git.
