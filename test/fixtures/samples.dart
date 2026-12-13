/// Small synthetic sources written for tests. They are not copied from any
/// repository.
library;

const dartSample = r'''
// Copyright 2026 Example Authors. Licensed under the MIT License.
import 'dart:math';

/// Library of loans.
class Shelf {
  final List<Loan> loans = [];

  bool isOverdue(Loan loan, DateTime today) {
    if (loan.returnedAt != null) {
      return false;
    }
    final due = loan.dueDay;
    return due.isBefore(today);
  }

  int countOpen() {
    var open = 0;
    for (final loan in loans) {
      if (loan.returnedAt == null) open++;
    }
    return open;
  }

  void add(Loan loan) {
    final text = "brace { in a string";
    loans.add(loan);
    print(text);
  }
}

String describe(
  Loan loan,
  bool verbose,
) {
  final title = loan.title.trim();
  if (verbose) return 'Loan of $title until ${loan.dueDay}';
  return title;
}
''';

const pythonSample = '''
import os
from typing import Optional


def overdue(due, today):
    """Return True when the loan is late."""
    if due is None:
        return False
    return due < today


class Shelf:
    def __init__(self):
        self.loans = []

    def count_open(self):
        total = 0
        for loan in self.loans:
            if loan.returned is None:
                total += 1
        return total

    @property
    def size(self):
        value = len(self.loans)
        print(value)
        return value
''';

const jsSample = '''
export function overdue(due, today) {
  if (!due) {
    return false;
  }
  const late = due < today;
  return late;
}

const config = {
  retries: 3,
  delay: 100,
  verbose: false,
  name: "x",
};

export const total = (items) => {
  let sum = 0;
  items.forEach((item) => { sum += item.price; });
  return sum;
};
''';

const markdownSample = '''
# Sample project

Short introduction to the project.
It explains what the tool does.
And who should use it.

## Installation

Run the installer.
Then open the settings.
Restart the editor.

```bash
# not a heading
make install
```

## Tiny
One line.
''';

const gitignoreSample = '''
# Byte-compiled / optimized files
__pycache__/
*.py[cod]
*\$py.class

# Distribution / packaging
build/
dist/
eggs/
*.egg-info/

# Editors
.vscode/
''';

const yamlSample = '''
name: sample
version: 1.0.0

# Dependencies used at runtime
dependencies:
  http: ^1.0.0
  path: ^1.9.0
  intl: ^0.20.0

flags:
  verbose: true
''';

const plainSample = '''
This file has no extension.
It still contains readable text.
Each line says something different.
The app must handle it like any other text.

Second paragraph is short.
''';
