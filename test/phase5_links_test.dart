import 'package:flutter_test/flutter_test.dart';
import 'package:studynote/models/models.dart';
import 'package:studynote/services/object_links.dart';
import 'package:studynote/ui/tools_screen.dart';

void main() {
  group('object links', () {
    test('math expression updates linked graph across pages', () {
      final math = DynamicObject(
        kind: 'math',
        data: {'body': 'y = x^2 + 1', 'linkId': 'g1'},
      );
      final graph = DynamicObject(
        kind: 'graph',
        data: {
          'linkId': 'g1',
          'functions': [
            {'expr': 'x'},
          ],
        },
      );
      final note = Note(title: 't')
        ..pages[0].objects.add(math)
        ..pages.add(NotePage()..objects.add(graph));
      expect(propagateObjectLinks(note, math), 1);
      final fns = graph.data['functions'] as List;
      expect((fns.first as Map)['expr'], 'x^2 + 1');
    });

    test('table numbers update linked stats chart', () {
      final table = DynamicObject(
        kind: 'table',
        data: {
          'linkId': 'g2',
          'rows': [
            ['国語', '80'],
            ['数学', '65'],
          ],
        },
      );
      final stats = DynamicObject(kind: 'stats', data: {'linkId': 'g2'});
      final note = Note(title: 't')..pages[0].objects.addAll([table, stats]);
      propagateObjectLinks(note, table);
      expect(stats.data['labels'], ['国語', '数学']);
      expect(stats.data['values'], [80.0, 65.0]);
    });

    test('same-kind sync mirrors data and keeps own title', () {
      final a = DynamicObject(
        kind: 'sticky',
        data: {'title': 'A', 'body': 'hello', 'linkId': 'g3'},
      );
      final b = DynamicObject(
        kind: 'sticky',
        data: {'title': 'B', 'body': 'old', 'linkId': 'g3'},
      );
      final note = Note(title: 't')..pages[0].objects.addAll([a, b]);
      propagateObjectLinks(note, a);
      expect(b.data['body'], 'hello');
      expect(b.data['title'], 'B');
    });

    test('chemical formula derives molar mass', () {
      final o = DynamicObject(kind: 'sticky', data: {'formula': 'H2O'});
      final note = Note(title: 't')..pages[0].objects.add(o);
      propagateObjectLinks(note, o);
      expect((o.data['molarMass'] as double), closeTo(18.02, 0.1));
    });

    test('unlinked object propagates nowhere', () {
      final o = DynamicObject(kind: 'math', data: {'body': 'x'});
      final note = Note(title: 't')..pages[0].objects.add(o);
      expect(propagateObjectLinks(note, o), 0);
    });
  });

  test('tools catalog has no 準備中 entries', () {
    for (final entry in toolCatalog.entries) {
      for (final tool in entry.value) {
        expect(tool.implemented, isTrue, reason: '${entry.key}/${tool.name}');
      }
    }
  });

  test('old JSON without new fields still loads', () {
    final lib = Library.fromJson({
      'notes': [
        {
          'id': 'n1',
          'title': '旧ノート',
          'pages': [
            {'id': 'p1'},
          ],
        },
      ],
    });
    expect(lib.notes.single.title, '旧ノート');
    expect(lib.notes.single.pages, isNotEmpty);
  });
}
