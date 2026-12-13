import 'dart:convert';

enum DecodeProblem { empty, binary, lfsPointer, encoding }

sealed class DecodeResult {
  const DecodeResult();
}

class DecodedText extends DecodeResult {
  const DecodedText(this.text, {this.hadBom = false});

  /// Content without a byte order mark. Line endings are kept.
  final String text;
  final bool hadBom;
}

class DecodeFailure extends DecodeResult {
  const DecodeFailure(this.problem);

  final DecodeProblem problem;
}

/// Accepts UTF-8 text with an optional BOM. Binary content, Git LFS
/// pointers and other encodings are refused with a reason.
DecodeResult decodeSource(List<int> bytes) {
  var start = 0;
  var hadBom = false;
  if (bytes.length >= 3 &&
      bytes[0] == 0xEF &&
      bytes[1] == 0xBB &&
      bytes[2] == 0xBF) {
    start = 3;
    hadBom = true;
  }
  if (bytes.length - start == 0) {
    return const DecodeFailure(DecodeProblem.empty);
  }
  final probeEnd = bytes.length < start + 8000 ? bytes.length : start + 8000;
  var controls = 0;
  for (var i = start; i < probeEnd; i++) {
    final b = bytes[i];
    if (b == 0) return const DecodeFailure(DecodeProblem.binary);
    if (b < 0x09 || (b > 0x0D && b < 0x20)) controls++;
  }
  if (controls > (probeEnd - start) ~/ 20) {
    return const DecodeFailure(DecodeProblem.binary);
  }
  final String text;
  try {
    text = utf8.decode(bytes.sublist(start));
  } on FormatException {
    return const DecodeFailure(DecodeProblem.encoding);
  }
  if (text.startsWith('version https://git-lfs.github.com/spec/')) {
    return const DecodeFailure(DecodeProblem.lfsPointer);
  }
  if (text.trim().isEmpty) return const DecodeFailure(DecodeProblem.empty);
  return DecodedText(text, hadBom: hadBom);
}

/// Splits text into lines numbered like on GitHub: CRLF, LF and CR all end
/// a line, and a final line break does not create an extra empty line.
List<String> splitLines(String text) {
  final lines = text.split(RegExp(r'\r\n|\n|\r'));
  if (lines.length > 1 && lines.last.isEmpty) lines.removeLast();
  return lines;
}
