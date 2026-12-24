import 'dart:io';

import 'package:examelia/store.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('remove from saved set keeps others, undo re-adds', () async {
    final Store store = Store.instance;
    store.sets = <QuestionSet>[
      QuestionSet(
        id: 'held-set',
        name: 'Held',
        questionIds: <String>['a', 'b', 'c'],
        createdAt: 1766534400000,
        optionOrder: <String, List<int>>{
          'b': <int>[1, 0],
        },
      ),
    ];
    final (bool ok, int removed) =
        await store.removeQuestionsFromSet('held-set', <String>['b']);
    expect(ok, isTrue);
    expect(removed, 1);
    expect(store.setById('held-set')!.questionIds, <String>['a', 'c']);
    expect(store.setById('held-set')!.optionOrder, isEmpty);
    final (bool ok2, int added) =
        await store.addQuestionsToSet('held-set', <String>['b', 'a']);
    expect(ok2, isTrue);
    expect(added, 1);
    expect(store.setById('held-set')!.questionIds, <String>['a', 'c', 'b']);
  });

  test('saved set view: live set, remove, add, OMR generate', () {
    final String src = File('lib/screens.dart').readAsStringSync();
    expect(src, contains('Store.instance.setById(widget.set.id)'));
    expect(src, contains('removeQuestionsFromSet(set.id'));
    expect(src, contains("targetSetId: set.id"));
    expect(src, contains("r.settings.name == 'saved-set-view'"));
    // OMR from saved set uses the set's own questions/count.
    expect(src, contains('paperQuestions: list, title: set.name'));
  });
}
