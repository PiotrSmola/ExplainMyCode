# ExplainMyCode • stan prac

- Etap **E03** zakończony (gałąź `feat/E03-offline-library`, issue #4). Działa biblioteka w Drift: projekty, migawki, wpisy drzewa, źródła, pliki do nauki, przypinanie, usuwanie pliku i całego projektu z potwierdzeniem, lista projektów offline.
- Kontrole: `bash tool/check.sh` – analiza bez uwag, 46 testów, w tym przepływ: link → wybór → zapis → restart bez sieci → podgląd pliku → usunięcie projektu.
- Testy widżetów z bazą: `test/helpers/test_app.dart` (baza w pamięci, zamykanie przez `tester.runAsync`, inaczej test wisi).
- Niezweryfikowane: telefon, rozmiar bazy przy dużych plikach.
- Następny krok **E04** (#5): `TextAdapter`, fragmenty 4–30 linii (nawiasy, wcięcia, nagłówki, bloki konfiguracji), karty: odtwórz linię, co robi fragment, warunek, znajdź w pliku, sekcja dokumentacji.

Zakres stały: 0 zł, Android, prywatne dane lokalne. ExplainMyCode przyjmuje link do dowolnego publicznego repo na github.com. Pobiera wybrane pliki anonimowo przez publiczny REST. Bez logowania, tokenów, listy dopuszczonych repo, ograniczenia do Darta, importu ZIP i wykonywania pobranego kodu. Przy limicie nauka z lokalnych kart. Pytania powstają lokalnie z tekstu i opcjonalnie składni. Źródło ustaleń: PLAN.md. Technika: REALIZACJA.md. Polecenia: WARSZTAT.md.

## Po każdym etapie zastąp stan powyżej

Zapisz w maksymalnie 15 wierszach: zadanie i gałąź, co działa, wykonane kontrole, niezweryfikowane elementy, decyzje, blokady, następne ID i pierwsze konkretne polecenie lub test. Nie przechowuj danych prywatnych. Historię odtwarzaj z Git.
