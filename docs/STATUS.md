# ExplainMyCode • stan prac

- Etap **E07** zakończony (gałąź `feat/E07-changes`, issue #8). Działa sprawdzanie nowszej wersji (pobiera tylko zmienione pliki do nauki), stan częściowy przy limicie, porównanie dwóch zapisanych wersji offline, widok różnic pliku, karty „Co się zmieniło” z pytaniem o test.
- Kontrole: analiza bez uwag, 104 testy (diff, karty zmian, aktualizacja: bez zmian / zmiana / limit i ponowienie / usunięty plik, przepływ UI menu → komunikat → porównanie → diff).
- Niezweryfikowane: telefon, aktualizacja dużego repo z obciętym drzewem na żywym API.
- Następny krok **E08** (#9): tryb rozmowy próbnej z nagraniem odpowiedzi (natywny MediaRecorder przez MethodChannel, RECORD_AUDIO po dotknięciu, max 90 s, odsłuch, kasowanie).

Zakres stały: 0 zł, Android, prywatne dane lokalne. ExplainMyCode przyjmuje link do dowolnego publicznego repo na github.com. Pobiera wybrane pliki anonimowo przez publiczny REST. Bez logowania, tokenów, listy dopuszczonych repo, ograniczenia do Darta, importu ZIP i wykonywania pobranego kodu. Przy limicie nauka z lokalnych kart. Pytania powstają lokalnie z tekstu i opcjonalnie składni. Źródło ustaleń: PLAN.md. Technika: REALIZACJA.md. Polecenia: WARSZTAT.md.

## Po każdym etapie zastąp stan powyżej

Zapisz w maksymalnie 15 wierszach: zadanie i gałąź, co działa, wykonane kontrole, niezweryfikowane elementy, decyzje, blokady, następne ID i pierwsze konkretne polecenie lub test. Nie przechowuj danych prywatnych. Historię odtwarzaj z Git.
