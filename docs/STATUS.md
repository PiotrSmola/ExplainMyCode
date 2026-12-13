# ExplainMyCode • stan prac

- Etap **E04** zakończony (gałąź `feat/E04-card-engine`, issue #5). Działa generator kart z dowolnego tekstu: fragmenty z nawiasów, wcięć, nagłówków i sekcji konfiguracji, 5 rodzajów kart, synchronizacja po imporcie, przeglądarka kart, ręczny zakres linii, zmiana języka pliku, link do wersji na GitHubie.
- Kontrole: analiza bez uwag, 70 testów (fragmenty dla Dart/Python/JS/Markdown/YAML/.gitignore/tekst, stabilne ID, zachowanie harmonogramu po przesunięciu, archiwizacja zmienionych kart, ukryty tekst nieobecny w drzewie i semantyce).
- Naprawiono: `fnv64` zwracał ujemny zapis szesnastkowy dla połowy wartości (natywny int ze znakiem).
- Niezweryfikowane: telefon, jakość kart na dużych, nietypowych plikach.
- Następny krok **E05** (#6): sesja z kolejką (zaległe, potem nowe, do 5), oceny w transakcji, harmonogram 10 min / jutro / 3-7-14-30 dni, wznowienie po restarcie, zakładki Projekty / Nauka / Postęp, ustawienia, przykład offline.

Zakres stały: 0 zł, Android, prywatne dane lokalne. ExplainMyCode przyjmuje link do dowolnego publicznego repo na github.com. Pobiera wybrane pliki anonimowo przez publiczny REST. Bez logowania, tokenów, listy dopuszczonych repo, ograniczenia do Darta, importu ZIP i wykonywania pobranego kodu. Przy limicie nauka z lokalnych kart. Pytania powstają lokalnie z tekstu i opcjonalnie składni. Źródło ustaleń: PLAN.md. Technika: REALIZACJA.md. Polecenia: WARSZTAT.md.

## Po każdym etapie zastąp stan powyżej

Zapisz w maksymalnie 15 wierszach: zadanie i gałąź, co działa, wykonane kontrole, niezweryfikowane elementy, decyzje, blokady, następne ID i pierwsze konkretne polecenie lub test. Nie przechowuj danych prywatnych. Historię odtwarzaj z Git.
