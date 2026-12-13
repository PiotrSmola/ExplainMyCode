# ExplainMyCode • stan prac

- Etap **E01** zakończony (gałąź `feat/E01-repo-link`, issue #2). Działa parser linku GitHuba, formularz z „Wklej” na dotknięcie, karta metadanych przez wstrzykiwany `RepoSource`, demonstracja jako „Wypróbuj na przykładzie”.
- Kontrole: `bash tool/check.sh` – format, analiza bez uwag, 17 testów (parser, formularz, schowek, błąd z ponowieniem). Testy używają `FakeRepoSource`, bez sieci.
- Środowisko: Flutter 3.50.1, Dart 3.14.0, JDK 21, Android SDK 36, Build Tools 36.0.0, NDK 28.2.13676358. Gradle przy Maven Central może dostać 429 – pomaga `org.gradle.workers.max=2` w `~/.gradle/gradle.properties` i ponowienie.
- Niezweryfikowane: telefon. Aplikacja nie ma jeszcze klienta HTTP (E02), więc karta metadanych w aplikacji pokazuje błąd.
- Decyzje: Riverpod 2.6.1 do wstrzykiwania zależności, `material_ui` zamiast `package:flutter/material.dart` jak w starterze.
- Następny krok **E02** (#3): `GitHubRestSource` na `dart:io HttpClient`, limity rozmiaru, obsługa 404/403/429/409, testy na fikcyjnym transporcie.

Zakres stały: 0 zł, Android, prywatne dane lokalne. ExplainMyCode przyjmuje link do dowolnego publicznego repo na github.com. Pobiera wybrane pliki anonimowo przez publiczny REST. Bez logowania, tokenów, listy dopuszczonych repo, ograniczenia do Darta, importu ZIP i wykonywania pobranego kodu. Przy limicie nauka z lokalnych kart. Pytania powstają lokalnie z tekstu i opcjonalnie składni. Źródło ustaleń: PLAN.md. Technika: REALIZACJA.md. Polecenia: WARSZTAT.md.

## Po każdym etapie zastąp stan powyżej

Zapisz w maksymalnie 15 wierszach: zadanie i gałąź, co działa, wykonane kontrole, niezweryfikowane elementy, decyzje, blokady, następne ID i pierwsze konkretne polecenie lub test. Nie przechowuj danych prywatnych. Historię odtwarzaj z Git.
