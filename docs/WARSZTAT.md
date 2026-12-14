# ExplainMyCode • od pustego katalogu po aktualizowalne APK

Instrukcja dla osoby prowadzącej projekt. Podstawą repozytorium jest zawartość katalogu `projekt/` z paczki. Materiały organizacyjne spoza niego zostają u właściciela. Wykonuj zadania z PLAN.md według REALIZACJA.md. STATUS.md służy do wznowienia pracy. Ten dokument przejrzyj przy starcie, zmianie narzędzi i wydaniu.

## 1. Budżet 0 zł

- Docelowo prywatne użycie na Androidzie i opcjonalnie darmowy APK do portfolio. Bez płatnych usług, własnego hostingu, baz w chmurze, płatnej telemetrii, konta sklepowego, kart płatniczych, wersji próbnych ani automatycznego naliczania kosztów.
- Wszystkie kontrole, generowanie kodu, podpisywanie i budowanie są lokalne. Projekt można tworzyć w bezpłatnym edytorze z darmowym SDK. Zakładamy posiadany komputer, telefon i łącze. Praca nie wymaga płatnego asystenta. Korzystanie z zewnętrznych narzędzi programistycznych może zużywać ich własne limity.
- Wariant lokalny jest kompletny. Publiczne repozytorium i darmowe GitHub Releases są opcjonalne. Bez Actions w starterze. Jeżeli później włączysz CI, sprawdź warunki konta, standardowy bezpłatny runner dla publicznych projektów i brak płatnego magazynowania. Nie używaj większych maszyn, płatnego LFS ani płatnego hostingu. Kontrole może wykonywać `bash tool/check.sh` także przed PR.
- Do biblioteki lub zbioru danych zapisz: nazwa, wersja, oryginalny adres, licencja, wymagane noty, opłaty i data przeglądu. Sprawdzaj też zależności pośrednie. Niejasne prawo do użycia oznacza odłożenie danego materiału, inne prace wykonuj dalej. Przed rozpowszechnianiem sprawdź także nazwę roboczą i ikonę. Wbudowaną ikonę Fluttera zastąp własną.
- Nie podawaj publicznie kluczy, tokenów, haseł ani prywatnych danych. Używaj syntetycznych próbek do zrzutów i testów. W aplikacji zapewnij dostęp do wymaganych licencji przez showLicensePage oraz osobne noty o źródłach danych.

## 2. Środowisko, które zostało sprawdzone

Poniższe polecenia są dla powłoki Bash w Linuksie lub WSL z SDK zainstalowanym w tym samym systemie. Flutter 3.50.1, Dart 3.14.0 dostarczany z Flutterem, pełne JDK 21, Android SDK 36, Build Tools 36.0.0, NDK 28.2.13676358 i platform-tools. Starter ma minimalny Android API 24. Wersje Gradle i AGP bierz z plików projektu. Nie instaluj dodatkowego globalnego Gradle.

1. Zainstaluj Git, darmowy Flutter SDK i Android Studio lub Android Command-line Tools. Oficjalne instrukcje na końcu. W SDK Manager doinstaluj wymienione platformy i narzędzia. Konfiguracja SDK i akceptacja licencji przez właściciela są jednorazowe.
2. Ustaw `JAVA_HOME` na katalog z `bin/javac`, `ANDROID_HOME` na rzeczywisty SDK, a katalog bin Fluttera dodaj do PATH. Przykład dla zainstalowanych narzędzi, po dostosowaniu lokalizacji:

```bash
export JAVA_HOME=/usr/lib/jvm/java-21-openjdk-amd64
export ANDROID_HOME="$HOME/Android/Sdk"
export PATH="$HOME/flutter/bin:$JAVA_HOME/bin:$ANDROID_HOME/platform-tools:$ANDROID_HOME/build-tools/36.0.0:$PATH"
flutter --version
dart --version
java -version
javac -version
command -v adb apksigner aapt keytool sha256sum
flutter doctor -v
flutter devices
```

3. Gdy w środowisku roboczym katalog domowy jest tylko do odczytu, wskaż zapisowalny katalog na cache poza repozytorium. Użyj istniejącego SDK i cache, jeżeli są gotowe. Nie kopiuj katalogów konkretnych maszyn do projektu.

```bash
CACHE_BASE="$PWD/../.mobile-cache-explain_my_code"
mkdir -p "$CACHE_BASE"/{android,gradle,pub,config,cache}
export ANDROID_USER_HOME="$CACHE_BASE/android"
export GRADLE_USER_HOME="$CACHE_BASE/gradle"
export PUB_CACHE="$CACHE_BASE/pub"
export XDG_CONFIG_HOME="$CACHE_BASE/config"
export XDG_CACHE_HOME="$CACHE_BASE/cache"
```

4. Brak emulatora w chmurze nie blokuje testów widżetów ani budowy APK. Rzeczywiste zachowanie systemu, sprzętu, zużycie baterii oraz aktualizację sprawdź na telefonie przed deklaracją gotowości. W razie potrzeby darmowy emulator uruchom lokalnie.

## 3. Pierwsze uruchomienie

Pracuj w folderze z `pubspec.yaml`. Starter ma wygenerowany szkielet Androida, nazwy aplikacji, PL/EN, motyw systemowy, plik blokady wersji, jeden przykład i testy. Jego identyfikator to `pl.piotrsmola.explain_my_code`. Po pierwszym wydaniu nie zmieniaj identyfikatora.

```bash
bash tool/check.sh
flutter run
# Zakończ uruchomienie klawiszem q. Potem opcjonalny lokalny podgląd release.
flutter build apk --release --no-pub
```

Bez podłączonego urządzenia pomiń `flutter run`. Pierwsze pobranie zależności i budowa wymagają internetu. Gdy cache jest już pełny, można użyć `flutter pub get --offline --enforce-lockfile`. Podgląd bez zmiennych podpisu używa lokalnego klucza debug. Nie rozpowszechniaj go jako aktualizowalnej bety. Wynik leży w `build/app/outputs/flutter-apk/app-release.apk`.

**Gdy brakuje szkieletu** — odtwórz podstawę w nowym pustym katalogu. Nigdy nie uruchamiaj create z nadpisaniem w działającym projekcie.

```bash
flutter create --empty --org pl.piotrsmola --project-name explain_my_code --platforms=android explain_my_code
```

Sam szablon SDK nie zawiera dodatkowych plików z paczki. Przy dostępie do ZIP-a wystarczy skopiować zawartość `projekt/` wraz z plikami ukrytymi. Gradle wrapper i pliki lokalne odtwarza Flutter. Zależności i kod generowany mają powstawać ze źródeł.

## 4. Budowa kodu w małych krokach

| Miejsce | Zawartość |
|---|---|
| lib/main.dart, lib/app/ | Uruchomienie, MaterialApp, motyw, lokalizacja, nawigacja |
| lib/core/ | Baza, wersje, zegar, błędy, integracje wspólne |
| lib/features/<funkcja>/domain | Niezależne reguły i niezmienne modele w Darcie |
| data | Repozytorium, mapowanie bazy, źródła zewnętrzne |
| application | Operacje łączące kilka źródeł, providery |
| ui | Ekrany i widżety, bez SQL i operacji sieciowych w build |
| lib/l10n/ | app_pl.arb, app_en.arb i generowane Strings |
| test/ | Testy jednostkowe, widżetowe, migracji i małe sztuczne fixtures |
| android/app/src/main/ | Manifest i konieczne integracje Kotlin |
| docs/ | Plan, aktualny stan, instrukcje, źródła, zrzuty, notatki wydania |

Nie twórz pustych warstw. Przenieś demonstracyjny lib/domain do właściwej funkcji w pierwszym etapie, który jej potrzebuje. Interfejsy buduj na granicach urządzenia, zegara, danych i klienta HTTP. Długie operacje mają ładowanie, anulowanie, błąd z możliwością ponowienia i stan pusty.

**Wersje do wprowadzenia przy pierwszym zapisie w bazie.** Rozwiązanie zależności sprawdzone wspólnie dla wskazanego Fluttera. Dopisuj do istniejących sekcji pubspec, nie twórz drugich nagłówków. Wprowadzaj tylko potrzebne biblioteki. Przed wydaniem sprawdź aktualne poprawki i licencje.

```yaml
dependencies:
  flutter_riverpod: 2.6.1
  drift: 2.28.2
  sqlite3_flutter_libs: 0.5.42
  path_provider: 2.1.5
dev_dependencies:
  drift_dev: 2.28.3
  build_runner: 2.15.1
```

Po dodaniu biblioteki uruchom `flutter pub get` i przejrzyj zmiany w pubspec.lock. Twórz bazę przez NativeDatabase.createInBackground w katalogu wsparcia aplikacji, w testach w pamięci. Zbuduj schemaVersion 1 i jawną strategię migracji. Każda zmiana schematu wymaga testu zachowania rzeczywistych danych. Po zdefiniowaniu tabel uruchom `dart run build_runner build`.

`ProviderScope` otacza aplikację. Provider bazy zwalnia zasób przez `ref.onDispose`. Użyj `ref.watch` do odczytu danych UI i `ref.read` do akcji. Trwałe dane zapisuj podczas działania, nie dopiero w dispose. Po await sprawdzaj mounted. Dla źródła danych, do którego dostęp może zniknąć, implementuj obsługę odmowy i cofnięcia uprawnień.

## 5. Jeden etap pracy

1. Sprawdź bieżący branch, stan roboczy, ostatnie zmiany i aktywne zadanie. Gdy katalog jest czysty i aktualizujesz main, wykonaj `git pull --ff-only`. Nie kasuj cudzych zmian. Przy wznawianiu istniejącej gałęzi kontynuuj w niej.
2. Dopisz wymaganie do PLAN.md przed implementacją. Ustal 2–5 warunków odbioru. Przykładowa gałąź `feat/E01-first-flow`. Jedna logiczna zmiana na PR.
3. Napisz najmniejszy test zachowania. Zaimplementuj regułę, źródło danych i widok. Uruchom test dotyczący zmiany. Przed integracją sformatuj zmienione własne pliki i uruchom `bash tool/check.sh`. Skrypt pobiera przypięte zależności, generuje lokalizacje i opcjonalnie Drift, sprawdza format, analizę i testy.
4. Przejrzyj `git diff --check` i właściwy diff. Sprawdź scenariusz negatywny, utratę danych, cofnięcie, PL/EN, długi tekst, jasny i ciemny motyw oraz prywatność. Dla zmian wizualnych przygotuj zrzuty, również na małym ekranie i przy 200% tekstu. Widoki przygotowuj na sztucznych danych. Unikaj efektów utrudniających odczyt.
5. Uaktualnij STATUS.md i oznacz zakończony etap w PLAN.md. W Git umieszczaj źródła, testy, noty i lockfile. Nie dodawaj build, .dart_tool, prywatnych plików, kluczy ani wygenerowanych *.g.dart. Użyj jawnego wyboru plików. Sprawdź `git diff --cached --stat` i `git diff --cached --check`.
6. Opisz zmianę krótkim angielskim commitem. Jeżeli ustalono pracę na GitHubie, wypchnij gałąź i otwórz PR z zakresem, testami, ograniczeniami i zrzutami. Gdy kontrole przejdą i masz zgodę na integrację, scal PR. W razie braku GitHuba projekt działa z lokalnym Git. Bez force push i przepisywania opublikowanej historii.
7. README ma opisywać istniejące funkcje. Na początku umieść link do najnowszego faktycznie dostępnego APK i sumy po publikacji. Wcześniej pozostaw uczciwą informację o braku wydania. Nie używaj /releases/latest jako jedynego linku do wersji oznaczonej pre-release.

## 6. Klucz aktualizacji i wydanie 0 zł

Dla własnych podglądów wystarczy lokalne APK trybu release podpisane debug. Dla kolejnych instalacji u testerów używaj jednego stałego, samodzielnie wygenerowanego klucza na projekt. To usuwa ryzyko zmiany certyfikatu przy każdej nowej maszynie. Nie jest wymagany płatny certyfikat. Klucz testowej weryfikacji paczki nie jest dołączony. Własny klucz generuje właściciel lokalnie, poza repozytorium.

**Raz na projekt** na prywatnym komputerze z JDK 21. Ustaw silne hasło przy pytaniu keytool. Przechowuj plik i hasło w osobnych bezpiecznych kopiach. Jeżeli plik już istnieje, skorzystaj z dotychczasowego klucza.

```bash
umask 077
mkdir -p "$HOME/.android-keys"
export APP_KEYSTORE="$HOME/.android-keys/explain_my_code.p12"
if [ ! -e "$APP_KEYSTORE" ]; then
  keytool -genkeypair -storetype PKCS12 -keyalg RSA -keysize 3072 \
    -validity 10000 -alias beta -keystore "$APP_KEYSTORE"
fi
```

**Przed każdym wydaniem** zwiększ wersję w pubspec.yaml, np. `0.1.0-beta.1+2`, potem `0.1.0-beta.2+3`, potem `0.1.1-beta.1+4`. Zawsze zwiększaj liczbę po plusie. Numer 0.0.1+1 jest wyłącznie startowy. Sprawdź istniejące tagi i wersję ostatniego wydania. Uzupełnij `docs/release-notes.md`. Test aktualizacji wymaga tej samej tożsamości podpisu i tego samego applicationId. Wydanie buduje workflow Release (niżej); lokalna budowa własnym kluczem jest opcjonalna i służy do próby przed tagiem.

```bash
export APP_KEYSTORE="$HOME/.android-keys/explain_my_code.p12"
(
  read -r -s -p "Hasło lokalnego klucza: " APP_KEY_PASSWORD
  echo
  export APP_KEY_PASSWORD
  bash tool/package.sh
)
```

Skrypt nie publikuje. Kończy się błędem bez klucza i poprawnej numeracji beta. Sprawdza certyfikat wyjściowego APK względem keystore, nazwę wersji, versionCode i sumę SHA-256. Porównaj odcisk certyfikatu z poprzednim wydaniem. Dla testu najpierw zainstaluj poprzednią betę, wpisz przykładowe dane, potem użyj `adb install -r` z faktyczną ścieżką nowego APK. Nie odinstalowuj starej wersji automatycznie. Jeśli Android odrzuca podpis, wstrzymaj wydanie i sprawdź źródło klucza.

**Publikacja przez właściciela: tag uruchamia workflow Release.** Wersja w pubspec.yaml i `docs/release-notes.md` są już na main, a CI jest zielone. Tag musi wskazywać commit na main, który zawiera `.github/workflows/release.yml`, i odpowiadać wersji: `0.1.0-beta.2+3` wydaje tag `v0.1.0-beta.2`. Nie publikuj dema startowego.

```bash
git switch main
git pull --ff-only
git log -1 --oneline
git tag -a v0.1.0-beta.2 -m "ExplainMyCode 0.1.0-beta.2" HEAD
git push origin v0.1.0-beta.2
```

Workflow uruchamia `tool/check.sh`, buduje APK, sprawdza versionCode, versionName i podpis, a potem tworzy wydanie z APK, plikiem `.sha256` i notatkami z `docs/release-notes.md`, uzupełnionymi o odcisk certyfikatu. Postęp widać w zakładce Actions. Gdy tag nie zgadza się z wersją albo kontrola nie przejdzie, wydanie nie powstaje: popraw przyczynę na main, usuń tag (`git push origin :refs/tags/v0.1.0-beta.2`, potem `git tag -d v0.1.0-beta.2`) i utwórz go ponownie. Nie przesuwaj taga, który ma już opublikowane wydanie: wydaj kolejną wersję.

Podpis: bez sekretów APK jest podpisany tymczasowym kluczem debug runnera, innym przy każdym wydaniu, więc nową wersję da się zainstalować dopiero po odinstalowaniu poprzedniej, co usuwa dane. Aby kolejne wydania instalowały się jako aktualizacje, dodaj raz w Settings → Secrets and variables → Actions sekrety `KEYSTORE_BASE64` (wynik `base64 -w0 "$APP_KEYSTORE"`) i `KEYSTORE_PASSWORD`; jeśli alias klucza to nie `beta` albo klucz ma osobne hasło, także `KEY_ALIAS` i `KEY_PASSWORD`. Workflow sam wybierze klucz z sekretów i sprawdzi, że APK jest nim podpisany. Pierwsze wydanie z nowym kluczem także wymaga odinstalowania wersji z innym podpisem.

Po publikacji pobierz plik z wydania do świeżego katalogu i zweryfikuj sumę oraz podpis (`sha256sum --check`, `apksigner verify --print-certs`), a potem dodaj bezpośredni link na górze README.

## 7. Najczęstsze problemy

| Objaw | Co sprawdzić w pierwszej kolejności |
|---|---|
| JAVA_COMPILER, brak javac | Wskaż pełne JDK 21, potwierdź wersję przez flutter doctor -v. Sama Java Runtime nie wystarcza. |
| Read-only .android | ANDROID_USER_HOME i GRADLE_USER_HOME do zapisywalnego katalogu poza repo. |
| Brak strings.dart | flutter pub get oraz flutter gen-l10n. Sprawdź ARB i l10n.yaml. |
| Brak *.g.dart | Po dodaniu Drift uruchom dart run build_runner build. Nie zmieniaj ręcznie generatorów. |
| Konflikt analyzer i drift_dev | Odczytaj ograniczenia wersji. Bazowy drift_dev 2.28.3 wymaga analyzer poniżej 9. Nie stosuj losowego dependency_overrides. |
| Test widżetu czeka na zasób | Przygotuj dane przed pumpWidget, użyj małego fixture synchronicznego w teście lub tester.runAsync dla I/O. |
| Test nie kończy animacji | Zamiast nieograniczonego czekania użyj pump z czasem i sprawdź konkretny stan. |
| Zmiana natywna nie działa | Pełny restart i nowy build. Sprawdź manifest wydania i nazwy kanałów. |
| Brak SDK lub odcięte repo paczek | Sprawdź PATH, dostęp do pub.dev, Google Maven i Gradle. Korzystaj z lokalnego cache przy dostępnych zgodnych wersjach. Nie czyść cache w ciemno. |
| Telefon odrzuca aktualizację | Odcisk certyfikatu, versionCode i applicationId. Przed usunięciem jakichkolwiek danych zweryfikuj kopię. |

## Źródła techniczne

- [Instalacja Fluttera](https://docs.flutter.dev/install) i [wydania Android](https://docs.flutter.dev/deployment/android)
- [Tożsamość podpisu Androida](https://developer.android.com/studio/publish/app-signing)
- [GitHub Releases](https://docs.github.com/en/repositories/releasing-projects-on-github/about-releases)
- [Zasady rozliczeń GitHub Actions](https://docs.github.com/en/billing/concepts/product-billing/github-actions)
- [Dostępność we Flutterze](https://docs.flutter.dev/ui/accessibility)
