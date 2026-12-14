import 'package:explain_my_code/l10n/strings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  final pl = lookupStrings(const Locale('pl'));
  final en = lookupStrings(const Locale('en'));

  // Polish uses one form after 2-4, 22-24, 32-34 ... and another one after
  // 5-21, 25-31 ..., 12-14 included.
  const few = [2, 3, 4, 22, 23, 24, 102];
  const many = [5, 11, 12, 13, 14, 21, 25, 111];

  String wordAfter(int number, String text) {
    final words = text.split(RegExp(r'[^\p{L}\p{N}]+', unicode: true));
    return words[words.indexOf('$number') + 1];
  }

  // Message → the word after the number for "few" and for "many".
  final messages = <String, (String Function(int), String, String)>{
    'startSession': (pl.startSession, 'karty', 'kart'),
    'fileCount': (pl.fileCount, 'pliki', 'plików'),
    'downloadFiles': (pl.downloadFiles, 'pliki', 'plików'),
    'lineCount': (pl.lineCount, 'linie', 'linii'),
    'cardCount': (pl.cardCount, 'karty', 'kart'),
    'hiddenLines': (pl.hiddenLines, 'linie', 'linii'),
    'hintReturns': (pl.hintReturns, 'miejsca', 'miejsc'),
    'cardsCreated': (pl.cardsCreated, 'karty', 'kart'),
    'reviewsDue': (pl.reviewsDue, 'powtórki', 'powtórek'),
    'newCards': (pl.newCards, 'nowe', 'nowych'),
    'summaryAnswered': (pl.summaryAnswered, 'ocenione', 'ocenionych'),
    'summarySkipped': (pl.summarySkipped, 'pominięte', 'pominiętych'),
    'summaryFlagged': (pl.summaryFlagged, 'zgłoszone', 'zgłoszonych'),
    'importedByNote': (pl.importedByNote, 'inne', 'innych'),
    'updatedTo (files)': (
      (n) => pl.updatedTo('abc1234', n, 1),
      'pliki',
      'plików',
    ),
    'updatedTo (cards)': (
      (n) => pl.updatedTo('abc1234', 1, n),
      'karty',
      'kart',
    ),
    'updatePartial': (pl.updatePartial, 'zmienionych', 'zmienionych'),
    'recordingsCount': (pl.recordingsCount, 'nagrania', 'nagrań'),
    'cardsShown': (pl.cardsShown, 'karty', 'kart'),
    'exportSummary (cards)': ((n) => pl.exportSummary(n, 1), 'karty', 'kart'),
    'exportSummary (notes)': (
      (n) => pl.exportSummary(1, n),
      'notatki',
      'notatek',
    ),
    'updateUnstudyable': (pl.updateUnstudyable, 'pliki', 'plików'),
  };

  for (final MapEntry(key: name, value: (message, fewWord, manyWord))
      in messages.entries) {
    test('Polish $name agrees with the number', () {
      for (final n in few) {
        expect(wordAfter(n, message(n)), fewWord, reason: message(n));
      }
      for (final n in many) {
        expect(wordAfter(n, message(n)), manyWord, reason: message(n));
      }
    });
  }

  test('starting a session names the number of cards', () {
    // A no-break space keeps the one-letter word with the next one.
    expect(pl.startSession(1), 'Zacznij sesję z\u00a01 kartą');
    expect(pl.startSession(3), 'Zacznij sesję: 3 karty');
    expect(pl.startSession(5), 'Zacznij sesję: 5 kart');
    expect(pl.startSession(12), 'Zacznij sesję: 12 kart');
    expect(pl.startSession(22), 'Zacznij sesję: 22 karty');
    expect(en.startSession(1), 'Start a session of 1 card');
    expect(en.startSession(3), 'Start a session of 3 cards');
  });
}
