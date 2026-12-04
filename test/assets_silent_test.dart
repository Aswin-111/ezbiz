// Every animation the app ships must be silent: animated WebP (a format with
// no audio) plus PNG posters, nothing else, and no video/audio player package.
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

/// Chunks an (animated) WebP may contain; anything else fails the test.
const _webpChunks = {'VP8 ', 'VP8L', 'VP8X', 'ANIM', 'ANMF', 'ALPH', 'ICCP', 'EXIF', 'XMP '};

String _tag(Uint8List b, int at) => String.fromCharCodes(b.sublist(at, at + 4));

/// Walks the RIFF chunks of a WebP file and returns their tags (top level and
/// inside ANMF frames' headers are image data only by definition).
List<String> webpChunks(Uint8List b) {
  if (b.length < 12 || _tag(b, 0) != 'RIFF' || _tag(b, 8) != 'WEBP') throw const FormatException('not a RIFF/WEBP file');
  final tags = <String>[];
  var i = 12;
  while (i + 8 <= b.length) {
    final tag = _tag(b, i);
    final size = ByteData.sublistView(b, i + 4, i + 8).getUint32(0, Endian.little);
    tags.add(tag);
    i += 8 + size + (size.isOdd ? 1 : 0);
  }
  return tags;
}

void main() {
  test('every file in assets/anim/ is a silent animated WebP or a PNG poster', () {
    final dir = Directory('assets/anim');
    if (!dir.existsSync()) return; // no clips shipped yet
    for (final f in dir.listSync(recursive: true).whereType<File>()) {
      final name = f.path.replaceAll('\\', '/');
      final bytes = f.readAsBytesSync();
      if (name.endsWith('.png')) {
        expect(bytes.sublist(0, 8), [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A], reason: '$name is not a PNG');
        continue;
      }
      expect(name.endsWith('.webp'), isTrue, reason: '$name: only .webp clips and .png posters are allowed (no MP4/video files)');
      final tags = webpChunks(bytes);
      final unknown = tags.where((t) => !_webpChunks.contains(t)).toList();
      expect(unknown, isEmpty, reason: '$name has non-image chunks $unknown');
    }
  });

  test('no video or audio player package is used for animations', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    for (final pkg in ['video_player', 'chewie', 'better_player', 'media_kit', 'just_audio', 'audioplayers', 'flutter_sound', 'soundpool']) {
      expect(RegExp('^\\s+$pkg:', multiLine: true).hasMatch(pubspec), isFalse, reason: '$pkg must not be a dependency');
    }
  });

  test('the WebP chunk walker rejects audio-looking data', () {
    // A RIFF/WEBP with an extra unknown chunk must be caught.
    final b = BytesBuilder()
      ..add('RIFF'.codeUnits)
      ..add([20, 0, 0, 0])
      ..add('WEBP'.codeUnits)
      ..add('SND '.codeUnits)
      ..add([4, 0, 0, 0, 1, 2, 3, 4]);
    expect(webpChunks(b.toBytes()), ['SND ']);
    expect(() => webpChunks(Uint8List.fromList('ftypmp42'.codeUnits)), throwsFormatException);
  });
}
