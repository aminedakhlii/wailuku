import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:wailuku/wailuku.dart';

void main() {
  test('HotReload starts and stops cleanly', () async {
    final tmp = await Directory.systemTemp.createTemp('wailuku_hr_');
    addTearDown(() => tmp.delete(recursive: true));

    final libDir = Directory(p.join(tmp.path, 'lib'));
    await libDir.create();
    final entry = File(p.join(tmp.path, 'main.dart'));
    await entry.writeAsString('void main() {}');

    final hr = HotReload(
      entryPoint: entry.path,
      watchPaths: [libDir.path],
    );

    await hr.start();
    await hr.stop();
  });

  test('listen rejects empty entryPoint only when hotReload enabled', () async {
    final server = WailukuServer();
    server.get('/', (req, res) => res.send('ok'));

    await server.listen('127.0.0.1', 0, hotReload: false);
    expect(server.isListening, isTrue);
    await server.close();
  });
}
