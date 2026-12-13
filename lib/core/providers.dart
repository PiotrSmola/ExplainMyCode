import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'clock.dart';
import 'db/database.dart';

/// Local database. Tests override it with an in-memory instance.
final databaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase.open();
  ref.onDispose(db.close);
  return db;
});

final clockProvider = Provider<Clock>((ref) => const SystemClock());
