import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/cancel.dart';
import '../../../l10n/strings.dart';
import '../data/repo_source.dart';
import '../domain/repo_ref.dart';

String linkProblemText(Strings t, RepoLinkProblem problem) => switch (problem) {
  RepoLinkProblem.empty => t.linkProblemEmpty,
  RepoLinkProblem.notGitHub => t.linkProblemNotGitHub,
  RepoLinkProblem.credentials => t.linkProblemCredentials,
  RepoLinkProblem.port => t.linkProblemPort,
  RepoLinkProblem.profile => t.linkProblemProfile,
  RepoLinkProblem.notRepository => t.linkProblemNotRepository,
  RepoLinkProblem.invalid => t.linkProblemInvalid,
};

String formatClock(BuildContext context, DateTime time) =>
    DateFormat.Hm(Localizations.localeOf(context).toLanguageTag())
        .format(time.toLocal());

/// User-facing description of a failed operation. Never includes response
/// bodies or downloaded content.
String errorText(BuildContext context, Object error) {
  final t = Strings.of(context)!;
  if (error is CancelledException) return t.errorCancelled;
  if (error is! RepoSourceException) return t.errorUnexpected;
  return switch (error.kind) {
    RepoErrorKind.notFound => t.errorNotFound,
    RepoErrorKind.notPublic => t.errorNotPublic,
    RepoErrorKind.rateLimited =>
      error.retryAt == null
          ? t.errorRateLimitedNoTime
          : t.errorRateLimited(formatClock(context, error.retryAt!)),
    RepoErrorKind.forbidden => t.errorForbidden,
    RepoErrorKind.network => t.errorNetwork,
    RepoErrorKind.timeout => t.errorTimeout,
    RepoErrorKind.server => t.errorServer,
    RepoErrorKind.tooLarge => t.errorTooLarge,
    RepoErrorKind.invalidResponse => t.errorInvalidResponse,
    RepoErrorKind.cancelled => t.errorCancelled,
  };
}
