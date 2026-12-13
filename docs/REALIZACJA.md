# ExplainMyCode • instrukcja realizacji

Główny scenariusz to wklejenie adresu dowolnego publicznego repozytorium z github.com i rozpoczęcie nauki. Nie wprowadzaj kont, tokenów, listy dopuszczonych projektów, zależności od konkretnego właściciela, ręcznego importu ZIP ani płatnego modelu. Żaden parser specjalistyczny nie może być warunkiem otwarcia repozytorium.

## E01 • od schowka do wyboru projektu

1. Uruchom `bash tool/check.sh`. Odnajdź `lib/domain/recall.dart`. Funkcja maskuje linię o indeksie liczonym od zera. W interfejsie numeracja linii zaczyna się od jedynki. Przenieś demonstrację do „Wypróbuj na przykładzie”, gdy gotowy będzie pierwszy ekran projektu.
2. W `lib/features/projects/domain/repo_ref.dart` utwórz niemodyfikowalny `RepoRef(owner, repo)`. Użyj Uri i sprawdzaj host dokładnie. Akceptuj `https://github.com/wlasciciel/nazwa`, końcowy ukośnik, `.git`, fragment i parametry linku udostępniania, opcjonalnie `github.com/wlasciciel/nazwa`. Odrzuć dane użytkownika w URL, obce hosty, nietypowe porty, znaki kontrolne i segmenty ucieczki. Ścieżki twórz z osobno kodowanych segmentów.
3. Dla linków do podstron repozytorium typu `/tree/…` albo `/blob/…` zaproponuj otwarcie repozytorium od początku i wyraźnie zaznacz domyślną gałąź. Nie zgaduj, gdzie w ścieżce kończy się nazwa gałęzi zawierająca ukośniki. Profil osoby i link do prywatnej instancji Enterprise nie są linkiem do publicznego repo na github.com.
4. Przycisk „Wklej” odczytuje schowek tylko na dotknięcie. Poprawny URL otwiera kartę metadanych. Wstrzyknij `RepoSource` z metodami `metadata, head, tree, blob, commit`. Najpierw testy na fikcyjnych odpowiedziach HTTP. Repozytoria z tabeli prób wolno użyć wyłącznie jako przykłady, bez warunków typu „jeżeli właściciel == …”.
5. Testy — publiczny projekt organizacji, użytkownika, różne wielkości liter, kropki i myślniki w nazwie, ukośnik, .git, pusty URL, adres profilu, dodatkowy host, link z gałęzią, dane logowania w URL. Nie loguj treści schowka.

## E02 • minimalny klient publicznego GitHub REST

Użyj `dart:io HttpClient` na Androidzie. W głównym manifeście dodaj `android.permission.INTERNET`. W debugu dostęp może działać bez tego wpisu, zweryfikuj APK release. Wszystkie żądania są tylko do odczytu przez HTTPS. Wysyłaj identyfikujący User-Agent i Accept: application/vnd.github+json. Wybierz wspieraną wersję API po sprawdzeniu dokumentacji i pokryj ją testami. Nie dołączaj Authorization ani ciasteczek. Buduj żądania samodzielnie do stałego hosta api.github.com.

| Kolejność | Żądanie GET względem https://api.github.com | Dane i decyzja |
|---|---|---|
| 1 | `/repos/{owner}/{repo}` | Identyfikator liczbowy, pełna nazwa, domyślna gałąź, stan publiczny, licencja. Pokaż zarchiwizowanie i fork. |
| 2 | `/repos/{owner}/{repo}/commits?per_page=1` | Z pierwszego wpisu pobierz sha i commit.tree.sha. Dla pustej tablicy lub 409 obsłuż brak pierwszego commitu. |
| 3 | `/repos/{owner}/{repo}/git/trees/{treeSha}?recursive=1` | Zapisz ścieżkę, typ, tryb, SHA i rozmiar. Nie utożsamiaj SHA drzewa z SHA commitu. |
| 4 | `/repos/{owner}/{repo}/git/blobs/{blobSha}` | Pobierz zawartość tylko wybranego obiektu. W JSON sprawdź encoding, dekoduj Base64 po usunięciu białych znaków. Zachowaj dokładną wersję. |
| 5 | `/repos/{owner}/{repo}/commits/{commitSha}` | Dodatkowe dane do ćwiczenia z różnic dostępne dopiero na żądanie. |

**Budżet.** Typowy początek to do 6 zapytań w podstawowym scenariuszu, a nie żądanie na każdą kartę. Pobieraj kolejno, używaj cache po SHA i łącz tożsame żądania oczekujące. Współdzieloną pulę na IP może zużywać inne urządzenie. Standard anonimowego REST to 60 zapytań/h/IP, ale decydują nagłówki konkretnej odpowiedzi. Nie wymuszaj odświeżenia po otwarciu widoku. Wysyłaj If-None-Match tam, gdzie jest ETag, bez zakładania, że anonimowe 304 są darmowe.

- Limit rekurencyjnego drzewa według dokumentacji GitHuba to 100 tys. elementów lub 7 MB. Zatrzymaj pobieranie po przekroczeniu własnego limitu, nawet bez Content-Length. Przy `truncated=true` lub zbyt dużej odpowiedzi otwórz katalog główny bez parametru recursive. Dla każdego wybranego poddrzewa dołącz poprawny prefiks katalogu. Nie przedstawiaj wyniku częściowego jako pełnego.
- Początkowa polityka aplikacji: 8 MiB odpowiedzi dla drzewa po dekompresji, 256 KiB na plik źródłowy, ograniczenie liczby od razu ładowanych obiektów do 3 i cache do 50 MiB. To nastawy do zmiany po profilowaniu. Ładuj duże drzewa poza wątkiem UI, limituj też pamięć po zdekodowaniu JSON. Oznacz większy plik i umożliw wybór mniejszego. Nie pobieraj całego monorepo.
- Przyjmuj zwykłe pliki 100644 i 100755 jako tekst do czytania. Nie uruchamiaj ich. Pomiń dowiązania, submoduły, wskaźniki Git LFS, binaria, pliki z tajnymi danymi, pliki zbudowane i zminimalizowane. Filtry katalogów vendor, dist, node_modules, build, generated i testów są jawne. Pozwól ręcznie wybrać użyteczny plik tekstowy. Nie próbuj instalować zależności projektu.
- 301/302 po przeniesieniu obsługuj tylko dla zaufanego API po sprawdzeniu schematu i hosta. Stosuj krótki limit przekierowań. 404 opisuj jako „Nie znaleziono publicznego repozytorium”. Odróżnij 403 bez wyczerpania puli, 429, błąd połączenia, 5xx i anulowanie. Gdy API wskazuje limit, respektuj `Retry-After` lub `X-RateLimit-Reset`. Bez automatycznej pętli odpytywania. Nie próbuj obchodzić limitów. Zaoferuj powrót do zapisanych kart.
- Brak sieci nie usuwa bibliotek. Nadaj żądaniu numer generacji, aby spóźniona odpowiedź nie nadpisała nowego wyboru. Nie wykonuj pobrań w build. Wymuś czas oczekiwania na połączenie oraz całość i zamykaj klienta po zakończeniu.
- Próba na danych prawdziwych jest ręczna. Testy automatyczne mają korzystać z własnych małych danych lokalnych i nie zużywać limitu GitHuba.

## E03 • biblioteka i trwałość

Użyj zależności bazowych z WARSZTAT.md. Proponowany podział katalogów to projects, source, study, review, changes, graph, recordings i settings, każdy z własnym domain, data i ui w miarę potrzeb.

| Tabela | Pola istotne w pierwszej migracji |
|---|---|
| repositories | repoId, fullName, defaultBranch, licenseSpdx, activeCommit, updatedAtUtc |
| snapshots | (repoId, commitSha), treeSha, fetchedAtUtc, completeScope |
| entries | (repoId, commitSha, path), typ, rozmiar, blobSha |
| sources | (repoId, blobSha), tekst, kodowanie, data, ostatni dostęp |
| cards | cardId, repoId, commitSha, path, startLine, endLine, kind, fragmentHash, generatorVersion |
| reviews | reviewId, cardId, grade, atUtc, dueUtc, step, sessionId |
| sessions | sessionId, repoId, commitSha, queue, currentIndex, status |
| notes / recordings | id, cardId, własna treść lub ścieżka względna, duration, createdAt |

- Dla nowej wersji najpierw przygotuj indeks w osobnej migawce. Przełącz aktywny wskaźnik po sukcesie. Powrót do starszej sesji nie może otworzyć innego kodu pod starym zakresem. Klucz deduplikacji treści i tożsamość wystąpienia to dwa różne pojęcia.
- Trzymaj oryginalną numerację. Dla kombinacji `owner/repo/blob/commitSha/ścieżka#Lx-Ly` zakoduj każdy segment ścieżki. Identyczność fragmentu kontroluj także po zmianie wersji. Unikaj powiązań tylko po numerze linii.
- Po odświeżeniu niezmieniony tekst zachowuje powtórki, zmieniony wymaga osobnej oceny. Gdy kilka miejsc ma ten sam fragment, pozwól wybrać zamiast automatycznie scalać historię. Archiwizuj zniknięte karty. Nie przechowuj danych, do których użytkownik utracił prawa, bez uzasadnienia.
- Po dojściu do limitu usuń najpierw nieprzypięte źródła poza bieżącą sesją według ostatniego użycia. Pokaż, które karty pozostaną dostępne offline. Zapewnij jednoznaczne „Usuń projekt i lokalne dane” z potwierdzeniem.

## E04 • uniwersalny silnik kart

1. `TextAdapter` przyjmuje tekst UTF-8 z opcjonalnym BOM i CRLF, nazwę pliku oraz lokalizację. Zachowuje oryginalne numery wierszy. Pomija treści binarne i pliki puste. Przy innym kodowaniu wyjaśnij ograniczenie. Język wykrywaj po nazwie i rozszerzeniu z możliwością zmiany.
2. Zbuduj fragmenty ze spójnych bloków 4–30 linii, pomijając puste, samą interpunkcję, licencje i importy bez treści. Nagłówki dokumentacji wyznaczają sekcje. Dla krótkich plików pozwól na własne zaznaczenie. Interfejs adaptera zwraca zakres, etykietę oraz rodzaj rozpoznania — tekst, heurystyka lub parser.
3. Ułóż karty typu „Odtwórz linię”, „Co robi ten fragment?”, „Który warunek zmienia zachowanie?”, „Znajdź w pliku” oraz pytania do nagłówków dokumentacji. W trybie ogólnym nie przypisuj pewnego znaczenia nierozpoznanej składni. Do ćwiczenia z brakującą linią wybieraj wiersz z treścią. Ukryty tekst usuń również z podglądu, schowka i drzewa Semantics.
4. Pokaż najpierw treść pytania i kontekst, po decyzji użytkownika autentyczny fragment oraz link do źródła. Gdy użytkownik przewiduje wynik lub intencję, aplikacja daje wskazówki do samooceny. Nigdy nie wykonuj pobranego kodu, poleceń, makr ani skryptów. Renderuj bez aktywnego HTML, zdalnych obrazów i kodu z README.
5. Użyj stabilnego ziarna w testach. Dedup po treści i typie zadania. Preferuj różne pliki i umiarkowaną długość. Jeśli masz dwie dobre karty, zaproponuj sesję dwóch lub wybór dodatkowego pliku zamiast pięciu powtórek tego samego fragmentu.

## E05 • nauka i powrót po przerwie

- Przepływ to wybór sesji → pytanie → odsłonięcie → samoocena → zapis w jednej transakcji → następna karta → podsumowanie. Przy podwójnym dotknięciu ta sama odpowiedź jest zapisywana raz. Osobno „Pomiń” i „Zgłoś słabą kartę”.
- Utrwal kolejkę i indeks po każdym kroku. Przenieś zegar do zależności. „Powtórz” ustawia indeks 0 i termin za 10 minut. „Trudne” wyznacza jutro i pozostawia bieżący poziom. „Umiem” bierze interwał z [3, 7, 14, 30] i przesuwa poziom o jeden. „Łatwe” wybiera kolejny interwał i przesuwa o dwa. Ogranicz indeks do 3. Dni licz kalendarzowo w lokalnej strefie, termin zapisuj jako UTC.
- Pokaż liczbę kart na dziś, czas sesji i samoocenę. Po odłączeniu sieci dokończ rozpoczętą sesję. E05 jest granicą pierwszej wersji przydatnej na co dzień.

## E06 • analiza składni i graf

Interfejs `CodeAdapter` może zastąpić dobieranie zakresów metodą specyficzną dla języka. Najpierw przetestuj analizator Darta na docelowym Androidzie w trybie release. Przy tej bazie zależności punktem startowym jest `analyzer: 8.4.1`. Sprawdź wspólne rozwiązanie wersji z drift_dev, czas startu, pamięć i rozmiar pakietu. Jeśli parser się nie sprawdzi, zachowaj działający tryb tekstowy.

Próba wykonana na komputerze wykorzystała parseString z throwIfDiagnostics ustawionym na false. Dla każdego śledzonego pliku lib/*.dart z podkatalogami, poza .g.dart i .freezed.dart, odrzucono błędne wyniki. Odwiedzono funkcje najwyższego poziomu i metody z ciałem od 4 do 35 linii. Pominięto gettery, settery, operatory oraz nazwy main, build, createState, initState i dispose. Wersje analyzer 8.4.1 i 14.3.0 dały tę samą liczebność na obu próbkach. Liczby nie są wymaganiem dla innych projektów.

Mapę folderów generuj z drzewa Git. Krawędź importu ma źródło, cel, rodzaj i numer linii. Dla Darta obsłuż względne importy i lokalne package na podstawie nazwy z pubspec. Oznacz zewnętrzne i nierozwiązane zależności. Pokaż graf jednego pliku i sąsiadów z limitem węzłów i obsługą cykli. Nie przypisuj zależności między klasami na podstawie podobnej nazwy. Graf wywołań dopiero po wiarygodnym rozwiązaniu symboli.

## E07–E10 • rozszerzenia i odbiór

- E07. Porównuj zapisane teksty lokalnie po wyborze wersji. Przy odczycie commitu uwzględnij stronicowanie i brak patch dla części plików. Dla merge jawnie wybierz rodzica. Jeśli masz niepełny diff, pokaż stan częściowy. Użytkownik odpowiada na pytanie o zmianę zachowania i proponuje test.
- E08. Bezpłatne natywne Android MediaRecorder przez MethodChannel. Zapytaj o RECORD_AUDIO po dotknięciu przycisku. Nagrywaj tylko w aktywnym widoku, max 90 s na próbę. Zatrzymanie, odsłuch, kasowanie, obsługa braku pamięci i wyniku pustego. Nie korzystaj z transkrypcji sieciowej.
- E09. Eksportuj wyłącznie własne notatki, oceny i wskaźniki źródeł. Ostrzegaj przed treścią cytowaną w notatkach. Domyślnie pomiń pliki źródłowe, nagrania i całe treści kart. Umożliw pracę bez mikrofonu i Internetu po załadowaniu sesji.
- E10. Przetestuj różne języki, dokumentację, brak głównego języka, duży projekt, usuniętą gałąź, niepubliczne repo, błędy API i tryb samolotowy. Do prezentacji publicznej używaj własnych danych demonstracyjnych. Wykonaj WARSZTAT.md.

### Sprawdzone przypadki publicznego odczytu

| Repozytorium | Commit próby | Przykładowy blob | Zwykłe pliki |
|---|---|---|---:|
| pallets/flask | 49943b5a9 | src/flask/app.py | 236 |
| facebook/react | bd1b10d82 | packages/react/index.development.js | 7324 |
| github/gitignore | 2dd7806f9 | Python.gitignore | 322 |
| PiotrSmola/Pip-Plot | 4ac8fda1e | lib/main.dart | 261 |
| PiotrSmola/ShedNote | e52b76f46 | lib/main.dart | 223 |

Sprawdzono w czasie opracowywania instrukcji, poza aplikacją, bez dołączania poświadczeń w kliencie. Nie przypinaj tych repozytoriów do działania programu. Wyniki liczenia i nazwy plików mogą zmienić się z czasem.
