# ExplainMyCode • stan prac

- Etap **E06** zakończony (gałąź `feat/E06-structure`, issue #7). Działa mapa folderów zapisanej wersji i graf zależności jednego pliku (importy, importujący, cykle), dodawanie niepobranego pliku z mapy, akcja „Zależności” w podglądzie pliku. Przykład offline ma teraz `lib/main.dart` z importem.
- Kontrole: analiza bez uwag, 92 testy (parsery importów w 10+ językach, rozwiązywanie ścieżek, mapa folderów, przepływ mapa → plik → graf → sąsiad). Zrzuty sprawdzone lokalnie.
- Decyzja: bez `analyzer` (rozmiar, zgodność z drift_dev, brak pomiaru na telefonie); tryb tekstowy i heurystyki zostają.
- Niezweryfikowane: telefon, duże monorepo z wieloma pubspec.yaml.
- Następny krok **E07** (#8): odświeżenie projektu do najnowszego commita, porównanie zapisanych tekstów lokalnie, karty „co się zmieniło”, zachowanie harmonogramu niezmienionych kart.

Zakres stały: 0 zł, Android, prywatne dane lokalne. ExplainMyCode przyjmuje link do dowolnego publicznego repo na github.com. Pobiera wybrane pliki anonimowo przez publiczny REST. Bez logowania, tokenów, listy dopuszczonych repo, ograniczenia do Darta, importu ZIP i wykonywania pobranego kodu. Przy limicie nauka z lokalnych kart. Pytania powstają lokalnie z tekstu i opcjonalnie składni. Źródło ustaleń: PLAN.md. Technika: REALIZACJA.md. Polecenia: WARSZTAT.md.

## Po każdym etapie zastąp stan powyżej

Zapisz w maksymalnie 15 wierszach: zadanie i gałąź, co działa, wykonane kontrole, niezweryfikowane elementy, decyzje, blokady, następne ID i pierwsze konkretne polecenie lub test. Nie przechowuj danych prywatnych. Historię odtwarzaj z Git.
