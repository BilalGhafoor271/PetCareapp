import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pawpilot/core/avatar/avatar_catalog.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Avatars download one by one, like filters: each tile knows whether its picture is here,
/// downloading, waiting or failed, and a tapped one is fetched ahead of the rest.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('each avatar: waiting, downloading, here; a failed one can be tapped to try again', () async {
    SharedPreferences.setMockInitialValues({});
    final folder = await Directory.systemTemp.createTemp('avatars');
    addTearDown(() => folder.delete(recursive: true));
    const a = PetSticker('golden', 'Golden', 'dog', file: 'golden.png');
    const b = PetSticker('tabby', 'Tabby', 'cat', file: 'tabby.png');
    final lib = StickerLibrary.instance;
    await lib.init(await SharedPreferences.getInstance(), folder: folder, list: [a, b]);
    final waiting = <String, Completer<Uint8List>>{};
    lib.connect(
      list: () async => [
        {'id': 'golden', 'label': 'Golden', 'species': 'dog', 'file': 'golden.png'},
        {'id': 'tabby', 'label': 'Tabby', 'species': 'cat', 'file': 'tabby.png'},
      ],
      download: (f) => (waiting[f] = Completer<Uint8List>()).future,
    );

    expect(lib.stateOf('golden'), StickerState.waiting);
    final got = lib.fetch('golden');
    await Future<void>.delayed(Duration.zero);
    expect(lib.stateOf('golden'), StickerState.downloading);
    expect(lib.stateOf('tabby'), StickerState.waiting, reason: 'only the tapped one');
    waiting['golden.png']!.complete(Uint8List(500));
    expect(await got, isNotNull);
    expect(lib.stateOf('golden'), StickerState.ready);
    expect(lib.fileFor('golden')!.existsSync(), isTrue);

    // a download that fails shows as failed; tapping tries again straight away
    final first = lib.fetch('tabby');
    await Future<void>.delayed(Duration.zero);
    waiting['tabby.png']!.completeError(const SocketException('offline'));
    expect(await first, isNull);
    expect(lib.stateOf('tabby'), StickerState.failed);
    final again = lib.fetch('tabby');
    await Future<void>.delayed(Duration.zero);
    expect(lib.stateOf('tabby'), StickerState.downloading);
    waiting['tabby.png']!.complete(Uint8List(500));
    expect(await again, isNotNull);
    expect(lib.stateOf('tabby'), StickerState.ready);
  });
}
