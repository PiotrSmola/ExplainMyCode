String maskLine(String text, int index) {
  final lines = text.split('\n');
  lines[index] = '    …';
  return lines.join('\n');
}

const example =
    'def overdue(due, today):\n    if due is None:\n        return False\n    return due < today';
