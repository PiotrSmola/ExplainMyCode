import 'dart:convert';

/// What goes into a copy of the user's own study data. Downloaded code,
/// card text and recordings are never part of it.
class ExportOptions {
  const ExportOptions({
    this.notes = true,
    this.ratings = true,
    this.sourceRefs = true,
  });

  /// The user's own notes.
  final bool notes;

  /// Answers, schedule and review history.
  final bool ratings;

  /// Repository, path and line numbers of each card.
  final bool sourceRefs;

  bool get isEmpty => !notes && !ratings;

  @override
  bool operator ==(Object other) =>
      other is ExportOptions &&
      other.notes == notes &&
      other.ratings == ratings &&
      other.sourceRefs == sourceRefs;

  @override
  int get hashCode => Object.hash(notes, ratings, sourceRefs);

  ExportOptions copyWith({bool? notes, bool? ratings, bool? sourceRefs}) =>
      ExportOptions(
        notes: notes ?? this.notes,
        ratings: ratings ?? this.ratings,
        sourceRefs: sourceRefs ?? this.sourceRefs,
      );
}

class ExportReview {
  const ExportReview({required this.atUtc, required this.grade});

  final DateTime atUtc;
  final String grade;

  Map<String, Object?> toJson() => {
    'at': atUtc.toUtc().toIso8601String(),
    'grade': grade,
  };
}

class ExportCard {
  const ExportCard({
    required this.cardId,
    required this.kind,
    required this.status,
    this.path,
    this.startLine,
    this.endLine,
    this.step,
    this.reps,
    this.lapses,
    this.dueUtc,
    this.reviews = const [],
    this.note,
  });

  final String cardId;
  final String kind;
  final String status;
  final String? path;
  final int? startLine;
  final int? endLine;
  final int? step;
  final int? reps;
  final int? lapses;
  final DateTime? dueUtc;
  final List<ExportReview> reviews;
  final String? note;

  Map<String, Object?> toJson() => {
    'id': cardId,
    'kind': kind,
    'status': status,
    if (path != null) 'path': path,
    if (startLine != null) 'lines': [startLine, endLine],
    if (step != null) 'step': step,
    if (reps != null) 'reps': reps,
    if (lapses != null) 'lapses': lapses,
    if (dueUtc != null) 'due': dueUtc!.toUtc().toIso8601String(),
    if (reviews.isNotEmpty) 'reviews': [for (final r in reviews) r.toJson()],
    if (note != null) 'note': note,
  };
}

class ExportProject {
  const ExportProject({this.repository, this.commit, required this.cards});

  /// owner/name, or null when source references are left out.
  final String? repository;
  final String? commit;
  final List<ExportCard> cards;

  Map<String, Object?> toJson() => {
    if (repository != null) 'repository': repository,
    if (commit != null) 'commit': commit,
    'cards': [for (final c in cards) c.toJson()],
  };
}

class ExportData {
  const ExportData({
    required this.exportedAtUtc,
    required this.appVersion,
    required this.options,
    required this.projects,
  });

  final DateTime exportedAtUtc;
  final String appVersion;
  final ExportOptions options;
  final List<ExportProject> projects;

  int get cardCount => projects.fold(0, (n, p) => n + p.cards.length);

  int get noteCount => projects.fold(
    0,
    (n, p) => n + p.cards.where((c) => c.note != null).length,
  );

  bool get isEmpty => cardCount == 0;

  String toJsonText() => const JsonEncoder.withIndent('  ').convert({
    'format': 'explainmycode-notes',
    'version': 1,
    'app': appVersion,
    'exported': exportedAtUtc.toUtc().toIso8601String(),
    'contains': [
      if (options.notes) 'notes',
      if (options.ratings) 'ratings',
      if (options.sourceRefs) 'source-references',
    ],
    'projects': [for (final p in projects) p.toJson()],
  });
}

/// Headings used in the Markdown copy, so that it follows the app language.
class MarkdownLabels {
  const MarkdownLabels({
    required this.title,
    required this.exported,
    required this.note,
    required this.reviews,
    required this.due,
    required this.project,
    required this.lines,
  });

  final String title;
  final String exported;
  final String note;
  final String reviews;
  final String due;
  final String project;
  final String Function(int start, int end) lines;
}

String _day(DateTime d) => d.toUtc().toIso8601String().substring(0, 10);

/// Markdown copy. User notes are put in quote blocks, so that headings or
/// lists in them do not change the structure of the file.
String exportMarkdown(ExportData data, MarkdownLabels l) {
  final out = StringBuffer()
    ..writeln('# ${l.title}')
    ..writeln()
    ..writeln(
      '${l.exported}: ${_day(data.exportedAtUtc)} • ExplainMyCode '
      '${data.appVersion}',
    );
  for (final (i, p) in data.projects.indexed) {
    out
      ..writeln()
      ..writeln('## ${p.repository ?? '${l.project} ${i + 1}'}');
    for (final c in p.cards) {
      out.writeln();
      final where = c.path == null
          ? c.cardId
          : '`${c.path}` ${l.lines(c.startLine!, c.endLine!)}';
      out.writeln('### $where • ${c.kind}');
      if (c.reps != null) {
        out.writeln();
        out.writeln(
          '- ${c.status}, step ${c.step}, reps ${c.reps}, '
          'lapses ${c.lapses}'
          '${c.dueUtc == null ? '' : ', ${l.due} ${_day(c.dueUtc!)}'}',
        );
        if (c.reviews.isNotEmpty) {
          out.writeln(
            '- ${l.reviews}: '
            '${c.reviews.map((r) => '${_day(r.atUtc)} ${r.grade}').join(', ')}',
          );
        }
      }
      if (c.note != null) {
        out
          ..writeln()
          ..writeln('${l.note}:')
          ..writeln();
        for (final line in c.note!.split('\n')) {
          out.writeln(line.isEmpty ? '>' : '> $line');
        }
      }
    }
  }
  return out.toString();
}
