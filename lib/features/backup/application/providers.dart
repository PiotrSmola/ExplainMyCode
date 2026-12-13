import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/documents.dart';
import '../../../core/providers.dart';
import '../data/export_repository.dart';
import '../domain/export_data.dart';

final documentSaverProvider = Provider<DocumentSaver>(
  (ref) => const ChannelDocumentSaver(),
);

final exportRepositoryProvider = Provider<ExportRepository>(
  (ref) => ExportRepository(
    ref.watch(databaseProvider),
    clock: ref.watch(clockProvider),
  ),
);

/// Preview of what an export with the given options would contain.
final exportPreviewProvider = FutureProvider.autoDispose
    .family<ExportData, ExportOptions>(
      (ref, options) => ref.watch(exportRepositoryProvider).collect(options),
    );
