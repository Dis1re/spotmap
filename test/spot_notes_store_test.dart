import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spotmap/data/spot_notes_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('заметки сохраняются, изменяются и удаляются', () async {
    expect(await SpotNotesStore.loadAll(), isEmpty);

    await SpotNotesStore.save('node/1', '  Тут красивый вид  ');
    expect(await SpotNotesStore.load('node/1'), 'Тут красивый вид');

    await SpotNotesStore.save('node/1', 'Обновлённая заметка');
    expect(await SpotNotesStore.loadAll(), {'node/1': 'Обновлённая заметка'});

    await SpotNotesStore.delete('node/1');
    expect(await SpotNotesStore.load('node/1'), isNull);
  });

  test('пустая заметка не сохраняется и импорт объединяется', () async {
    await SpotNotesStore.save('node/2', '   ');
    expect(await SpotNotesStore.loadAll(), isEmpty);

    await SpotNotesStore.merge({
      'node/2': 'Заметка из резервной копии',
      'node/3': 'Ещё одна',
    });
    expect(await SpotNotesStore.loadAll(), {
      'node/2': 'Заметка из резервной копии',
      'node/3': 'Ещё одна',
    });
  });
}
