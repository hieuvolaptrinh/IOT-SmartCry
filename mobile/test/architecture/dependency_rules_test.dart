import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  group('dependency direction', () {
    test('domain does not import outer layers', () {
      _expectNoImports(
        directory: 'lib/domain',
        forbiddenSegments: const ['/core/', '/data/', '/ui/', '/viewmodel/'],
      );
    });

    test('data does not import presentation layers', () {
      _expectNoImports(
        directory: 'lib/data',
        forbiddenSegments: const ['/ui/', '/viewmodel/'],
      );
    });

    test('viewmodels depend on domain, not data or UI', () {
      _expectNoImports(
        directory: 'lib/viewmodel',
        forbiddenSegments: const ['/data/', '/ui/'],
      );
    });

    test('UI does not import concrete data implementations', () {
      _expectNoImports(
        directory: 'lib/ui',
        forbiddenSegments: const ['/data/'],
      );
    });
  });

  test('source tree has no empty Dart placeholders', () {
    final emptyFiles = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((file) => file.path.endsWith('.dart'))
        .where((file) => file.readAsStringSync().trim().isEmpty)
        .map((file) => file.path)
        .toList();

    expect(emptyFiles, isEmpty);
  });
}

void _expectNoImports({
  required String directory,
  required List<String> forbiddenSegments,
}) {
  final violations = <String>[];

  for (final file in Directory(
    directory,
  ).listSync(recursive: true).whereType<File>()) {
    if (!file.path.endsWith('.dart')) continue;

    final imports = file.readAsLinesSync().where(
      (line) => line.trimLeft().startsWith('import '),
    );

    for (final import in imports) {
      final normalized = import.replaceAll('\\', '/');
      if (forbiddenSegments.any(normalized.contains)) {
        violations.add('${file.path}: $import');
      }
    }
  }

  expect(
    violations,
    isEmpty,
    reason: 'Layer dependency violations:\n${violations.join('\n')}',
  );
}
