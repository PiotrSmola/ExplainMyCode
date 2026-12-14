# ExplainMyCode • plan produktu

Wklej adres dowolnego publicznego repozytorium na github.com. Wybierz kilka plików i spróbuj wyjaśnić kod, zanim odsłonisz jego treść.

Pierwszy cel to pięć pytań z nieznanego publicznego repozytorium, bez konta, tokenu, serwera i wykonywania pobranego kodu.

**Decyzje.** ExplainMyCode przyjmuje link do dowolnego publicznego repo na github.com. Pobiera wybrane pliki anonimowo przez publiczny REST. Bez logowania, tokenów, listy dopuszczonych repo, ograniczenia do Darta, importu ZIP i wykonywania pobranego kodu. Przy limicie nauka z lokalnych kart. Pytania powstają lokalnie z tekstu i opcjonalnie składni.

**Punkt startowy.** Wbudowany przykład w Pythonie ukrywa jedną linię. Po odsłonięciu widać prawdziwy warunek. Dalsza implementacja zastąpi przykład plikami pobranymi z podanego linku.

**Budżet** — 0 zł dodatkowych usług dla programisty i użytkownika. Android, Flutter, PL/EN, brak płatnego zaplecza. Nazwa robocza, dostępność prawna do weryfikacji.

## Jak wygląda jedna sesja

Użytkownik kopiuje adres w przeglądarce GitHuba i wkleja go na telefonie. Nie musi być właścicielem repozytorium ani wybierać języka programowania.

### 01   Dodaj projekt

Pole „Wklej link z GitHuba”, przycisk „Wczytaj” i historia lokalna. Schowek czytaj na żądanie. Przyjmij np. https://github.com/pallets/flask, końcowy ukośnik i .git. Pokaż właściciela, nazwę projektu i domyślną gałąź.

### 02   Wybierz zakres

Wyświetl strukturę katalogów oraz typy plików. Proponuj krótką sesję lub wybór katalogu. Dla dużego repozytorium wczytuj wybraną gałąź drzewa plików. Jeżeli widać tylko dokumentację, zaoferuj ćwiczenia z jej treści.

### 03   Odpowiedz

Karta zawiera ścieżkę, numery linii, fragment kodu i jedno pytanie. Przycisk otwiera kontekst pliku. Zastanów się, wpisz notatkę lub odpowiedz na głos. „Pokaż źródło” odsłania brakujący tekst i odsyła do dokładnej wersji na GitHubie.

### 04   Oceń się

Po odsłonięciu wybierz „Powtórz”, „Trudne”, „Umiem” lub „Łatwe”. Podsumowanie wskazuje pliki, do których warto wrócić. Pokaż osobno liczbę ćwiczeń i samoocenę. Unikaj fikcyjnego wyniku kompetencji.

### 05   Wróć offline

Widoki Projekty, Nauka, Powtórki i Postęp. Bez sieci korzystaj z odłożonych kart oraz zapisanego kontekstu. Odświeżanie tylko na żądanie. Usunięcie projektu obejmuje lokalne pliki i nagrania.

### Wygląd

Czytelny tekst o stałej szerokości znaków, zawijanie na żądanie, regulacja rozmiaru, tryb poziomy. Ukryty tekst nie może być dostępny dla czytnika ekranu przed odsłonięciem. Kolor uzupełnij podpisami.

## Import bez logowania

Jedno pole obsługuje publiczne repozytoria GitHub.com. Brak plików źródłowych, brak uprawnień i limit zapytań dają różne wyniki.

### Adres i metadane

Z adresu wydobądź właściciela i nazwę. Buduj żądania wyłącznie do api.github.com. Pobierz /repos/{owner}/{repo}, potwierdź widoczność publiczną, zapamiętaj numeryczne ID. Nie używaj tokenu, OAuth, prywatnego serwera ani klucza w APK.

### Jedna wersja

Pobierz najnowszy commit domyślnej gałęzi przez /commits?per_page=1. Zapisz SHA commitu i SHA drzewa. Wszystkie pliki sesji mają należeć do tej samej wersji, nawet gdy w międzyczasie przesunie się gałąź.

### Pliki na żądanie

Pobierz /git/trees/{tree_sha}?recursive=1. Jeśli wynik ma truncated=true lub przekracza budżet pamięci, odczytuj pojedyncze katalogi bez parametru recursive. Pobieraj tekst tylko wybranych plików przez /git/blobs/{sha}.

### Budżet startowy

Typowy pierwszy import to 3 zapytania o projekt, commit i drzewo plus maksymalnie 3 pliki na początek. Z jednego pliku może powstać wiele pytań. Drzewo podzielone na katalogi kosztuje dodatkowe żądania. Informuj o limicie przed pobraniem.

### Gdy GitHub odmawia

Dla anonimowego REST standardowy limit to 60 zapytań na godzinę na adres IP. Respektuj nagłówki limitu i Retry-After. Wspólne Wi-Fi może wyczerpać pulę. Przejdź do kart w pamięci, pokaż godzinę ponowienia. Żadnego ekranu logowania.

### Dowolne repozytorium

Wersja podstawowa działa na tekście bez instalowania parsera dla każdego języka. Jeśli projekt jest pusty albo zawiera jedynie pliki binarne, pokaż odpowiedni komunikat i wybór kolejnego adresu. Nie twórz pytań bez źródła.

## Skąd biorą się pytania

Pytania powstają na urządzeniu z tekstu i struktury plików. W aplikacji nie ma generatywnego modelu ani opłaty za każdą kartę.

### Poziom wspólny dla języków

Wytnij logiczny fragment tekstu, zachowaj ścieżkę i zakres linii. Ukryj istotną linię, poproś o opis wejścia i skutków lub odnalezienie miejsca w pliku. Dla Markdown wybieraj sekcje, dla konfiguracji klucze i wartości. Użytkownik może zaznaczyć zakres sam.

### Poziom składni

Gdzie dostępny jest parser, identyfikuj funkcje i klasy w drzewie składni. Pierwsze rozszerzenie to Dart. Python, JS, TS, Java i Kotlin mają od początku tryb tekstowy. Każdy przyszły parser musi mieć testy i zgodną licencję.

### Przykład z Pip & Plot

Pytanie do completeTask — co stanie się po drugim zatwierdzeniu zadania? Odsłoń warunek oraz test. Zwróć uwagę na wczesny powrót i wspólną transakcję dla zadania oraz wpisu w dzienniku.

### Przykład z ShedNote

Pytanie do isOverdueOn — czy termin przypadający dziś oznacza zaległość? Otwórz też isBeforeDay. Odpowiedź wymaga wcześniejszego dnia, aktywnej pożyczki i istniejącego terminu.

### Jak unikać pozornej wiedzy

Pytanie o wynik można zadawać do zweryfikowanego przykładu z testem lub jako otwarte ćwiczenie. Nie uruchamiaj kodu z internetu. Dla odpowiedzi opisowych pokazuj oryginalny fragment i listę kwestii do sprawdzenia. Ocena należy do użytkownika.

### Powtórki

Prosty harmonogram działa lokalnie. Powtórz wraca po 10 minutach, Trudne jutro, Umiem kolejno po 3, 7, 14 i 30 dniach, Łatwe przeskakuje jeden stopień. Zmiana treści uruchamia nową wersję karty.

## Co naprawdę sprawdzono

Podczas przygotowania planu sprawdzono publiczny odczyt przez API listy plików i treści próbki dla pięciu projektów. Nie są one zaszyte w aplikacji.

### Python i JavaScript

pallets/flask — 236 zwykłych plików, odczyt src/flask/app.py. facebook/react — 7324 zwykłe pliki, odczyt packages/react/index.development.js. To test dostępu do różnych rozmiarów i języków. Liczby będą się zmieniać.

### Repozytorium bez głównego języka

github/gitignore — 322 zwykłe pliki, odczyt Python.gitignore. Nadaje się do sprawdzenia, czy aplikacja potrafi ćwiczyć na pliku konfiguracyjnym. Nie nazywaj reguły ignorowania funkcją.

### Dwa projekty Flutter

Lokalny eksperyment parsowania na komputerze objął 53 pliki Dart z Pip & Plot i 116 z ShedNote. Filtr zwrócił odpowiednio 179 i 194 kandydatów. Nie każda metoda daje wartościowe pytanie. Wynik wymaga sprawdzenia w wydaniu Android.

### Prawa do treści

Widoczność publiczna zapewnia dostęp, nie zastępuje licencji. Pokaż repozytorium, wersję, licencję i odnośnik. Ogranicz pamięć podręczną do osobistego użytku zgodnego z prawami użytkownika. Bez automatycznej publikacji kodu, zbioru fiszek lub części projektów.

### Prywatność

Przechowuj lokalnie wyłącznie potrzebny kontekst i historię. Nagranie na wyraźne żądanie. Usuwanie projektu czyści źródła, wyniki i pliki. Nigdy nie zapisuj nagrań, fragmentów kodu ani pełnych odpowiedzi API w logach.

### Koszt

Dane bezpośrednio z publicznego GitHub REST. Bez płatnych kluczy, przetwarzania w chmurze i zewnętrznego rozpoznawania mowy. Po wyczerpaniu limitu użytkownik może ćwiczyć z zapisanych kart.

## Wersja osobista

- [x] **E01 • Dowolny publiczny link**

  Parser adresu, formularz, interfejs klienta i testy na fikcyjnych odpowiedziach.

  **Odbiór.** Przyjmij adres innego właściciela, wariant .git i ukośnik. Odrzuć inny host i dane uwierzytelniające.

- [x] **E02 • Klient GitHuba**

  Połącz projekt, konkretny commit, drzewo i pobieranie wybranych plików. Dodaj ograniczenia rozmiaru i liczniki.

  **Odbiór.** Sprawdź małe i duże repozytorium, obcięte drzewo, pusty projekt, brak sieci oraz 404 i 429.

- [x] **E03 • Biblioteka offline**

  Zapisuj wybrane źródła w Drift. Powiąż pliki z projektem i wersją, dodaj usuwanie i anulowanie.

  **Odbiór.** Odłącz sieć. Otwórz pobrany plik. Przerwane odświeżenie ma zachować poprzednią poprawną wersję.

- [x] **E04 • Karty niezależne od języka**

  Generuj zakresy, maskowanie i pytania opisowe. Dodaj ręczny zakres i ćwiczenia z dokumentacji.

  **Odbiór.** Ten sam interfejs zadziała dla Dart, Python, JS, tekstu bez rozszerzenia i dokumentacji. Żadne źródło nie jest wykonywane.

- [x] **E05 • Pierwsza pełna sesja**

  Połącz wybór 5 kart, odkrycie fragmentu, samoocenę, terminy i podsumowanie.

  **Odbiór.** Wklej wcześniej nieznane publiczne repo. Przejdź sesję, uruchom aplikację ponownie, dokończ powtórki offline.

## Beta do portfolio

- [x] **E06 • Struktura kodu**

  Dodaj adapter AST dla Darta. Udostępnij mapę katalogów i osobny graf potwierdzonych importów.

  **Odbiór.** Pokaż krawędź wraz z linią importu. Cykle nie powodują zapętlenia. Bez parsera wracaj do tekstu.

- [x] **E07 • Co się zmieniło**

  Porównuj dwie wersje lokalnie. Dla wybranego commitu dodaj pytania z różnic, uwzględnij brak łatki.

  **Odbiór.** Niezmieniona karta zachowuje termin. Zmieniona wymaga ponownej nauki. Nie wyświetlaj niepełnej różnicy jako całej.

- [x] **E08 • Rozmowa próbna**

  Sesja na czas, notatka, opcjonalne nagranie, odsłuch oraz usunięcie próbki.

  **Odbiór.** Brak zgody na mikrofon pozwala ćwiczyć tekstowo. Zakończenie lub opuszczenie sesji wyłącza nagrywanie.

- [x] **E09 • Wygoda i prywatność**

  Dodaj filtry, przypinanie plików, postęp, kopię własnych notatek i dostępność.

  **Odbiór.** Sprawdź powiększenie, długie linie, czytnik ekranu, limit pamięci oraz eksport bez obcych źródeł i dźwięku.

- [ ] **E10 • Beta i portfolio**

  Przetestuj różne repozytoria. Nagraj minutę demonstracji na własnym przykładzie, opublikuj zweryfikowane APK.

  **Odbiór.** Aktualizacja zachowuje powtórki. Link w README i podpis są sprawdzone. Brak płatnych zależności oraz sekretów.

- [x] **E11 • Duże ekrany i składaki**

  Dopasuj układ do okna: dolny lub boczny pasek nawigacji, treść o czytelnej szerokości, lista projektów i kart obok szczegółów na szerokim ekranie i przy zgięciu.

  **Odbiór.** Telefon pionowo i poziomo, zewnętrzny ekran Galaxy Z Fold, rozłożony Fold z zawiasem oraz tablet pionowo i poziomo działają w jasnym i ciemnym motywie bez przepełnień, a wszystkie akcje są osiągalne. Przy zawiasie lista i szczegóły dzielą się dokładnie na zgięciu. Tekst 200% na wąskim telefonie nie psuje układu, a telefon pionowo wygląda jak dotąd.

## Odbiór i prezentacja

### Próba generalna

Wklej nowy publiczny link. Wybierz konkretne pliki i wykonaj pięć ćwiczeń. Włącz tryb samolotowy po pobraniu próbek, zamknij aplikację po trzecim pytaniu i wróć bez ponownego pobierania.

### Weryfikacja jakości

Oceń ręcznie 30 kart z trzech różnych języków. Cel próbny — minimum 24 sensowne karty, zero błędnych odnośników do źródeł i zero odsłoniętych odpowiedzi przed wyborem użytkownika. Usuń banalne lub powtarzalne wycinki.

### Testy graniczne

Brak gałęzi, repo prywatne lub usunięte, katalog z tysiącami plików, limit 403/429, plik binarny i nieznany język. W każdym przypadku pokaż, co się stało, co zostało zapisane i co użytkownik może zrobić dalej.

### Minuta w portfolio

0–15 s — wklej link. 15–30 s — wybierz plik oraz kartę. 30–45 s — odpowiedz i odsłoń źródło. 45–60 s — zaplanuj powtórkę i uruchom ją bez internetu. Na publicznym filmie wykorzystaj kod własny albo dopuszczony do takiego użycia.

### Najbliższy krok

Po uruchomieniu startera zacznij E01. Nie uzależniaj pierwszej sesji od parsera Darta, nagrań ani grafu. E05 daje użyteczną aplikację do nauki. E06–E10 rozwijają ją do wersji portfolio.

## Dokumentacja źródłowa • przegląd 12.12.2026

- [Limity GitHuba](https://docs.github.com/en/rest/using-the-rest-api/rate-limits-for-the-rest-api)
- [Drzewa](https://docs.github.com/en/rest/git/trees#get-a-tree)
- [Pliki](https://docs.github.com/en/rest/git/blobs#get-a-blob)
- [Commity](https://docs.github.com/en/rest/commits/commits#get-a-commit)
- [Licencje](https://docs.github.com/en/repositories/managing-your-repositorys-settings-and-features/customizing-your-repository/licensing-a-repository)
- [Warunki](https://docs.github.com/en/site-policy/github-terms/github-terms-of-service)
- [Zalecenia API](https://docs.github.com/en/rest/using-the-rest-api/best-practices-for-using-the-rest-api)
- [Parser Dart](https://pub.dev/documentation/analyzer/latest/dart_analysis_utilities/parseString.html)
- [Licencja analizatora](https://pub.dev/packages/analyzer/license)
- [Nagrywanie na Androidzie](https://developer.android.com/media/platform/mediarecorder)

## Ustalenia z realizacji

- E01. Parser przyjmuje też `http://`, `www.github.com` i adres bez schematu, zawsze buduje żądania do api.github.com. Zarezerwowane ścieżki GitHuba (orgs, settings, topics…) są odrzucane jako „nie repozytorium”. Segmenty `.`/`..` są odrzucane przed parsowaniem Uri, bo Uri je po cichu rozwiązuje. Demonstracja startera jest dostępna jako „Wypróbuj na przykładzie”.
- E02. `GitHubRestSource` na `dart:io HttpClient` przez interfejs `HttpTransport`: tylko GET na https://api.github.com, nagłówki Accept, `X-GitHub-Api-Version: 2022-11-28`, User-Agent aplikacji, bez Authorization i ciasteczek. Łączenie identycznych żądań, ETag/If-None-Match dla metadanych i commitu, cache blobów po SHA w pamięci. Limity: 8 MiB drzewa po dekompresji, 100 tys. wpisów, 256 KiB na plik, 3 przekierowania wyłącznie w obrębie api.github.com. Drzewo > 256 KiB parsowane w osobnym izolacie. Obcięte lub za duże drzewo → przeglądanie pojedynczych katalogów z prefiksem. Pobieranie plików po kolei, limit/brak sieci zatrzymuje resztę, ale zachowuje już pobrane. Na start wybór do 3 plików, propozycje z różnych katalogów.
- E03. Drift 2.28.2, schemaVersion 1 zawiera od razu wszystkie tabele z REALIZACJA.md (także sesje, notatki, nagrania i preferencje), więc do pierwszego wydania nie ma migracji. `onUpgrade` rzuca wyjątek, dopóki nie powstanie pierwszy krok z testem zachowania danych. Pliki do nauki (`study_files`) są śledzone po ścieżce, treść (`sources`) po SHA blobu. Aktywna wersja zmienia się dopiero po zapisaniu tekstu; „Dodaj pliki” w istniejącym projekcie przegląda zapisaną wersję, a nie najnowszą, żeby sesja nie mieszała commitów. Limit cache usuwa najdawniej używane, nieprzypięte źródła poza bieżącą sesją.
- E04. Generator kart jest heurystyczny i niezależny od języka: dopasowanie nawiasów z pominięciem napisów i komentarzy, wcięcia (Python, YAML), nagłówki Markdown/rst, sekcje konfiguracji, a w ostateczności akapity. Odrzucane są bloki importów, same komentarze i nagłówki licencji. Rodzaje kart: odtwórz linię, co robi fragment (z podpowiedziami), warunek, znajdź w pliku (wybór z 4 miejsc, maks. 2 na plik), sekcja dokumentacji. ID karty = FNV-1a 64 z repo, ścieżki, rodzaju i treści fragmentu, więc przesunięty, niezmieniony kod zachowuje harmonogram, a zmieniony trafia do archiwum. Ukryty tekst nie istnieje w drzewie widżetów ani w semantyce przed odsłonięciem. Ręczny zakres 2–30 linii w podglądzie pliku. Link „Otwórz na GitHubie” idzie przez kanał natywny, który przyjmuje tylko https://github.com.
- E05. Sesja: najpierw zaległe powtórki (od najstarszej), potem nowe karty; pliki na zmianę, te same linie najwyżej raz, domyślnie 5 kart (3/5/10 w ustawieniach). Kolejka i indeks w tabeli `sessions` po każdym kroku; ocena, harmonogram i indeks w jednej transakcji, a powtórzone dotknięcie tej samej pozycji jest odrzucane. „Powtórz” wraca raz na koniec bieżącej sesji (poza planem; uznałem, że to pomaga zapamiętać). „Pomiń” nie zmienia terminu, „Zgłoś słabą kartę” usuwa ją z sesji (status flagged). Notatka: jedna własna na kartę. Nowa sesja porzuca niedokończoną. Główne zakładki: Projekty, Nauka, Postęp; ustawienia: motyw, język, rozmiar i zawijanie kodu, karty w sesji, limit danych offline (domyślnie 50 MB, egzekwowany po imporcie z pominięciem kart bieżącej sesji), licencje i opis źródła danych. Starter demo zastąpił wbudowany projekt offline z własnymi, syntetycznymi plikami (repoId −1, bez linku do GitHuba).
- E06. Bez pakietu `analyzer`: nie da się tu zmierzyć czasu i pamięci na telefonie, a zależność powiększa APK i musi zgadzać się z wersją używaną przez drift_dev. Zamiast tego heurystyczne rozpoznawanie importów dla Darta (względne, `package:` własnego pakietu z pubspec.yaml, `dart:`), JS/TS (rozszerzenia i index), Pythona (względne i absolutne), C/C++ (`#include`), Ruby, PHP, Rust (`mod`), Markdown (linki lokalne), a dla Go, JVM i C# tylko lista pakietów bez celu. Komentarze blokowe są pomijane, ścieżki nie wychodzą poza repo. Mapa folderów z zapisanego drzewa (liczba plików, rozmiar, języki, pliki do nauki), plik niepobrany można dodać do nauki z wyborem tej ścieżki. Graf jednego pliku: importy i pliki go importujące (szukane tylko w zapisanych plikach), limit 30 sąsiadów, cykle oznaczone. Odczyt tekstu nie powiadamia już strumieni (`last_access_utc` przez customUpdate), bo wywoływał pętlę przeliczeń.
- E07. „Sprawdź nowszą wersję” pobiera metadane i głowę gałęzi domyślnej, a potem tylko te pliki do nauki, których blob się zmienił (porównanie SHA z drzewa, bez API commitów, więc bez stronicowania i brakujących patchy). Aktywna wersja zmienia się dopiero, gdy wszystkie zmienione pliki są zapisane; inaczej stan częściowy i ponowienie później. Porównanie wersji działa lokalnie na zapisanych tekstach (wspólny prefiks/sufiks + LCS do 2,5 mln komórek, powyżej zastępstwo całości). Karty „Co się zmieniło” (maks. 3 na plik, 10 na aktualizację) trzymają poprzedni tekst w payloadzie, pytają o zmianę działania i pomysł na test; podpowiedzi z heurystyk (warunek, wartość, obsługa błędów, zwracana wartość, nowe wywołania). Plik usunięty w nowej wersji archiwizuje swoje karty.
- E08. Rozmowa próbna to sesja w trybie `interview` z kartami otwartymi (wyjaśnij, sekcja, zmiana, warunek). Nagrywanie przez własny kanał `explain_my_code/audio` w Kotlinie: MediaRecorder (AAC/M4A, mono, 64 kb/s), limit 90 s także natywnie, zapis tylko w prywatnym katalogu aplikacji (sprawdzana ścieżka), kontrola wolnego miejsca (5 MB), pusty wynik usuwany (< 0,7 s lub 0 B), zatrzymanie przy wyjściu z widoku i przy `onPause`. Uprawnienie RECORD_AUDIO pytane dopiero po dotknięciu „Nagraj odpowiedź”; odmowa nie blokuje odpowiedzi. Bez transkrypcji i wysyłania. Odsłuch przez MediaPlayer, kasowanie pojedyncze i wszystkich w ustawieniach, pliki usuwane razem z projektem.
- E09. Przeglądarka kart ma wyszukiwanie (ścieżka, nazwa, rodzaj; wiele słów naraz), filtry stanu (wszystkie, do powtórki, nowe, nauczone, zgłoszone) i rodzaju. Zgłoszoną kartę można przywrócić z listy lub podglądu: wraca z zachowanym postępem (do nauki, jeśli była oceniana, inaczej do nowych). Eksport w ustawieniach zapisuje własne notatki, oceny z historią i opcjonalnie odnośniki (repo, ścieżka, linie) do Markdown lub JSON przez systemowy wybór pliku (SAF, bez uprawnień do pamięci). Nigdy nie trafia tam pobrany kod, treść kart ani nagrania; notatki w Markdown są w cytatach, a ekran ostrzega o cytowanym kodzie. Import kopii celowo pominięty (brak potrzeby w becie). Przypinanie plików i limit pamięci istniały od E03/E05. Dostępność: test przechodzi główne ekrany z wytycznymi Fluttera (cele dotyku 48 dp, etykiety, kontrast) w motywie jasnym i ciemnym oraz z czcionką 200% na ekranie 320 dp; poprawiono przepełnienia. Kod ma jeden obszar zaznaczania zamiast pola na każdą linię, więc czytnik nie dostaje numerów linii, a zaznaczyć można kilka linii naraz.
- E10. Weryfikacja jakości: ręczna ocena 30 kart z trzech języków (Python, JavaScript, Go; cudzy kod dostępny lokalnie, użyty tylko do oceny, poza repozytorium). Przed poprawkami 20/26 sensownych, po poprawkach 29/30 na świeżej próbce, zero błędnych odnośników. Poprawki generatora (reguły w wersji 2): docstringi i komentarze blokowe nie są maskowane ani liczone do podpowiedzi (składnia komentarzy zależy od języka, glob `/*` w powłoce nie jest komentarzem), wielolinijkowa sygnatura w całości jest nagłówkiem (Python do 30 linii, parametry z destrukturyzacją w JS), `if/elif/else` i `try/catch/finally` tworzą jeden fragment, gdy się mieszczą, przypomnienie ukrywa całą wielolinijkową instrukcję, pomija elementy list i kontynuacje, a bez sensownej linii karta nie powstaje. Testy graniczne: kilka repozytoriów naraz (osobne karty i sesje, identyczny plik w dwóch repo, usunięcie projektu zostawia resztę), ponowne otwarcie pliku bazy jak po aktualizacji, unikalny identyfikator sesji przy powtórzonym czasie. Własna ikona: karta z ukrytą linią, adaptacyjna z warstwą monochromatyczną i PNG dla Androida 7. Wersja 0.1.0-beta.1+2. APK zbudowany i zweryfikowany przez `tool/package.sh` z tymczasowym kluczem testowym (stały klucz zostaje u właściciela) i przekazany do próby na telefonie. Tag i wydanie na GitHubie publikuje właściciel: sesja robocza nie ma do nich uprawnień.
- E11. Klasy okna jak w Material 3: kompaktowe (poniżej 600 dp), średnie (600–839 dp) i rozszerzone. Okno kompaktowe zostaje przy dolnym pasku i ekranach otwieranych jako osobne trasy, więc telefon pionowo wygląda jak dotąd. Szersze okna mają boczny pasek z etykietami (przewijany w niskim oknie), a zakładki zachowują stan przy zmianie układu. Treść ma czytelną szerokość: tekst do 720 dp, listy do 840 dp, kod do 1000 dp. Projekty i karty stoją obok szczegółów w oknie rozszerzonym (lista zajmuje 40% szerokości, od 320 do 440 dp) albo gdy okno dzieli zawias, element o niezerowej szerokości lub zgięcie półotwartego urządzenia (jak `FoldingFeature.isSeparating` w Androidzie), a po obu stronach zostaje co najmniej 280 dp. Płasko rozłożony Fold to zwykłe okno średnie, bez podziału; przy zgięciu podział wypada dokładnie na nim, więc obok bocznego paska lista ma na Foldzie 264 dp. Wybrany projekt trzyma provider: po zwężeniu okna wraca lista, usunięcie wybranego projektu czyści panel, a akcje z panelu otwierają się na pełnym ekranie. Oznaczenie i przywrócenie karty w podglądzie od razu zmieniają listę. Panel szczegółów ma własny `ScaffoldMessenger`. W szerszym oknie snack bary unoszą się, mają najwyżej 560 dp i mieszczą się w panelu, który je pokazuje; motyw ustawia tylko marginesy, bo szerokość w motywie kończyła się asercją podczas animacji przy zmianie okna. Okna dialogowe mają najwyżej 560 dp. Test macierzy przechodzi główne ekrany w 8 oknach (mały telefon, telefon pionowo i poziomo, zewnętrzny ekran Folda, Fold płasko i półotwarty, tablet pionowo i poziomo), każde w jasnym i ciemnym motywie; osobne testy zmieniają szerokość okna w trakcie pracy oraz dodają i usuwają projekt obok listy. Test tekstu 200% na ekranie 320 dp przechodzi bez zmian.
- E12. Poprawki po przeglądzie interfejsu. Wyjście z karty w trakcie nagrywania (ocena, pominięcie, zgłoszenie, koniec sesji, Wstecz) zatrzymuje mikrofon i zachowuje nagranie tak jak „Stop”; odrzucane jest tylko nagranie zbyt krótkie (< 0,7 s), a nagranie rozpoczęte już po wyjściu jest anulowane. Stan nagrania trzyma provider przypisany do pozycji w sesji, więc przewijanie długiej karty go nie przerywa, a czytnik ogłasza tylko początek, koniec i limit. Liczniki „do powtórki”, postęp i przeglądarka kart idą za `nowProvider`. Jedno dotknięcie otwiera jedną sesję (blokada na czas otwierania); przy niedokończonej sesji aplikacja pyta, czy ją kontynuować, zakończenie sesji wymaga potwierdzenia, a „Kolejna sesja” po rozmowie próbnej jest znów rozmową. Zgłoszenie karty można cofnąć. Tabulatory są rozwijane do wielokrotności 4 kolumn tylko na ekranie; skopiowane zaznaczenie zawiera to, co widać (spacje). Motyw i język z ustawień są czytane przed pierwszą klatką (`loadSettings`, najwyżej 1 s, potem wartości domyślne), a ekran startowy Androida trwa do tego czasu; `pumpTestApp` działa bez zmian. Dwa panele wymagają okna rozszerzonego o wysokości co najmniej 480 dp (zasada zawiasu bez zmian), więc telefon poziomo ma jeden panel z bocznym paskiem, a w niskim oknie filtry przeglądarki kart przewijają się w poziomie. „Wszystkie” obejmuje też karty zgłoszone. Pobieranie plików i sprawdzanie nowszej wersji można anulować przyciskiem i gestem Wstecz; pobieranie pokazuje postęp. W wyborze plików Wstecz cofa o jeden folder aż do folderu, w którym wybór się otworzył, a po zmianie wyboru pyta przed wyjściem; nowy folder otwiera się od góry, a listy plików dwóch ostatnich wersji są pamiętane, więc ponowny wybór nie czyta drzewa drugi raz. Komunikat o niezapisanym pliku podaje powód. Plik, którego tekst usunął limit danych offline, można pobrać ponownie z jego kafelka; plik odłożony przez aktualizację (wszystkie jego karty w archiwum) ma opis „w tej wersji nie nadaje się do nauki”. Usunięcie projektu ma przycisk w kolorze błędu i komunikat po fakcie.
- E13. Przegląd końcowy i druga beta. Przycisk „Zależności” w otwartym pliku używa nawigatora ekranu pliku, więc działa także po zniknięciu panelu projektu (obrót tabletu, rozłożenie składaka). Link do pliku zaznacza go w wyborze tylko wtedy, gdy plik nadaje się do nauki; inaczej zostają propozycje, a komunikat podaje powód albo mówi, że pliku nie ma już na gałęzi domyślnej. Każde zaznaczenie obok listy ma własny `ScaffoldMessenger` (klucz szczegółów), więc komunikat poprzedniego projektu lub karty nie zostaje nad następnym. Porównanie wersji z menu projektu kończy się domyślnie na wersji aktywnej, bo niedokończona aktualizacja zapisuje nowszą wersję bez przełączania. Synchronizacje kart jednego projektu idą jedna po drugiej, a karty są zapisywane tylko wtedy, gdy projekt istnieje, ma tę samą aktywną wersję i plik nadal jest do nauki (sprawdzane w transakcji zapisu). Aktualizacja, która nie znajduje zmienionego pliku (repozytorium najpewniej stało się prywatne lub zniknęło), przerywa pobieranie i zostaje częściowa, więc następne sprawdzenie próbuje ponownie; plik nie jest odkładany. Usuwanie nagrań kończy się mimo błędu pojedynczego pliku, a błąd jest zgłaszany tylko typem. Anulowanie i limit czasu zamykają połączenie od razu także wtedy, gdy treść odpowiedzi stoi po nagłówkach (własna subskrypcja treści). Słuchacze anulowania połączonych żądań są zdejmowane po zakończeniu żądania (`CancelToken.onCancel`). Po drugim przeklikaniu: przycisk Anuluj, który zastępuje Pobierz, przez 0,5 s ignoruje dotknięcia (podwójne stuknięcie nie anuluje pobierania); usunięcie projektu lub pliku i zmiana języka pliku zdejmują jego karty z niedokończonych sesji, a pusta sesja jest kończona; kafelki postępu mają etykiety w jednej linii (zmniejszane przy dużym tekście); tytuł „Dodaj publiczne repozytorium” jest nagłówkiem dla czytnika ekranu; przycisk rozmowy próbnej łamie się przed nawiasem. Polskie jednoliterowe słowa (a, i, o, u, w, z) mają po sobie twardą spację, pilnuje tego test pliku ARB. Zrzuty do README powstają w teście `test/screenshots` (`SCREENSHOTS=1`, wynik w `build/screenshots`), a GitHub Actions uruchamia `tool/check.sh` i budowę APK (klucz debug) dla każdego PR i pushu do main. Wydanie publikuje workflow Release po wypchnięciu taga zgodnego z wersją w pubspec.yaml: sprawdza wersję i podpis, dołącza APK z `.sha256`, a do notatek dopisuje odcisk certyfikatu. Bez sekretów `KEYSTORE_*` podpisuje tymczasowym kluczem debug (decyzja właściciela), z sekretami stałym kluczem. Wersja 0.1.0-beta.2+3.
- Praca na GitHubie: issue na etap (#2–#11), gałąź `feat/E0x-…`, PR ze squash merge po zielonym `tool/check.sh`.

## Dokumenty robocze

[Status](STATUS.md) · [Realizacja](REALIZACJA.md) · [Budowa i wydanie](WARSZTAT.md)
