import 'package:intl/intl.dart';

/// Human readable size such as "12.3 KB", localized.
String formatBytes(int bytes, String locale) {
  if (bytes < 1024) return '$bytes B';
  final number = NumberFormat('0.#', locale);
  if (bytes < 1024 * 1024) return '${number.format(bytes / 1024)} KB';
  return '${number.format(bytes / (1024 * 1024))} MB';
}

String shortSha(String sha) => sha.length > 7 ? sha.substring(0, 7) : sha;
