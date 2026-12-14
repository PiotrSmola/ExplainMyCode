import 'package:explain_my_code/core/clock.dart';
import 'package:explain_my_code/features/demo/sample_project.dart';
import 'package:explain_my_code/features/projects/data/library_repository.dart';
import 'package:explain_my_code/features/source/domain/language.dart';
import 'package:explain_my_code/features/study/data/card_repository.dart';
import 'package:explain_my_code/features/study/domain/cards.dart';
import 'package:explain_my_code/features/study/ui/card_view.dart';
import 'package:explain_my_code/l10n/strings.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/test_app.dart';

/// Details of revealed cards, on the cards of the built-in example.
void main() {
  late List<LoadedCard> cards;

  Future<void> loadExample(WidgetTester tester) async {
    final db = memoryDatabase();
    await tester.runAsync(() async {
      final library = LibraryRepository(
        db,
        clock: FixedClock(DateTime.utc(2026)),
      );
      final repo = CardRepository(db, library);
      final id = await installSampleProject(library, repo);
      final all = await repo.watchProjectCards(id).first;
      cards = [for (final c in all) (await repo.load(c.cardId))!];
      await db.close();
    });
  }

  Future<void> show(
    WidgetTester tester,
    LoadedCard card, {
    int? choice,
    bool graded = true,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          localizationsDelegates: Strings.localizationsDelegates,
          supportedLocales: Strings.supportedLocales,
          home: Scaffold(
            body: SingleChildScrollView(
              child: CardView(
                card: card,
                revealed: true,
                choice: choice,
                graded: graded,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  LoadedCard firstOf(CardKind kind, [bool Function(LoadedCard)? test]) =>
      cards.firstWhere((c) => c.kind == kind && (test?.call(c) ?? true));

  testWidgets('self-check points can be ticked off', (tester) async {
    await loadExample(tester);
    await show(
      tester,
      firstOf(CardKind.explain, (c) => c.payload.hints.isNotEmpty),
    );
    CheckboxListTile hint() =>
        tester.widget(find.byKey(const ValueKey('hint-0')));
    expect(hint().value, isFalse);
    await tester.tap(find.byKey(const ValueKey('hint-0')));
    await tester.pump();
    expect(hint().value, isTrue);
    await tester.tap(find.byKey(const ValueKey('hint-0')));
    await tester.pump();
    expect(hint().value, isFalse);
  });

  testWidgets('a wrong choice is marked after the reveal', (tester) async {
    final semantics = tester.ensureSemantics();
    await loadExample(tester);
    final card = firstOf(CardKind.locate);
    final answer = card.payload.answer!;
    final wrong = answer == 0 ? 1 : 0;
    await show(tester, card, choice: wrong);
    Finder icon(IconData data, int i) => find.descendant(
      of: find.byKey(ValueKey('choice-$i')),
      matching: find.byIcon(data),
    );
    expect(icon(Icons.check_circle, answer), findsOneWidget);
    expect(icon(Icons.cancel, wrong), findsOneWidget);
    expect(find.byIcon(Icons.cancel), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('your answer, wrong')), findsOneWidget);

    // A right choice gets only the check mark.
    await show(tester, card, choice: answer);
    expect(find.byIcon(Icons.cancel), findsNothing);
    semantics.dispose();
  });

  testWidgets('choices in prose are not set in a code font', (tester) async {
    await loadExample(tester);
    for (final card in cards.where((c) => c.kind == CardKind.locate)) {
      await show(tester, card);
      final code =
          languageById(card.payload.languageId).category == FileCategory.code;
      final title = tester.widget<Text>(
        find.descendant(
          of: find.byKey(const ValueKey('choice-0')),
          matching: find.text(card.payload.choices[0]),
        ),
      );
      expect(
        title.style?.fontFamily == 'monospace',
        code,
        reason: card.card.path,
      );
    }
  });

  testWidgets('the preview does not ask for a grade', (tester) async {
    await loadExample(tester);
    final card = firstOf(CardKind.explain);
    await show(tester, card, graded: false);
    expect(find.text('Compare it with your own explanation.'), findsOneWidget);
    expect(find.textContaining('grade yourself'), findsNothing);
    await show(tester, card);
    expect(
      find.text(
        'Compare it with your own explanation and grade yourself honestly.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('one called name is not plural', (tester) async {
    await loadExample(tester);
    final card = firstOf(
      CardKind.explain,
      (c) => c.payload.hints.any(
        (h) => h.kind == HintKind.calls && h.names.length == 1,
      ),
    );
    final name = card.payload.hints
        .firstWhere((h) => h.kind == HintKind.calls)
        .names
        .single;
    await show(tester, card);
    expect(
      find.text('It calls $name. Do you know what it does?'),
      findsOneWidget,
    );
    final pl = lookupStrings(const Locale('pl'));
    expect(pl.hintCalls(1, 'a'), 'Wywołuje a. Czy wiesz, co robi?');
    expect(pl.hintCalls(2, 'a, b'), 'Wywołuje a, b. Czy wiesz, co robią?');
  });

  testWidgets('the section question uses English quotes', (tester) async {
    await loadExample(tester);
    final card = firstOf(CardKind.section);
    await show(tester, card);
    expect(
      find.text('What does the section “${card.payload.label}” say?'),
      findsOneWidget,
    );
  });
}
