import 'dart:convert';
import 'dart:typed_data';

import 'package:file/memory.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mechanix_files/features/previews/data/audio_artwork.dart';

List<int> syncsafe(int n) => [
  (n >> 21) & 0x7f,
  (n >> 14) & 0x7f,
  (n >> 7) & 0x7f,
  n & 0x7f,
];

List<int> be32(int n) => [
  (n >> 24) & 0xff,
  (n >> 16) & 0xff,
  (n >> 8) & 0xff,
  n & 0xff,
];

/// ID3v2.3 tag with one APIC frame holding [image] as [pictureType].
Uint8List id3WithPicture(List<int> image, {int pictureType = 3}) {
  final apic = [
    0, // Latin-1
    ...ascii.encode('image/png'), 0,
    pictureType,
    ...ascii.encode('cover'), 0,
    ...image,
  ];
  final frame = [...ascii.encode('APIC'), ...be32(apic.length), 0, 0, ...apic];
  return Uint8List.fromList([
    ...ascii.encode('ID3'), 3, 0, 0, ...syncsafe(frame.length),
    ...frame,
  ]);
}

void main() {
  const image = [1, 2, 3, 4, 5];

  test('reads the APIC picture from an ID3v2.3 tag', () {
    expect(id3Artwork(id3WithPicture(image)), image);
  });

  test('falls back to a non-cover picture', () {
    expect(id3Artwork(id3WithPicture(image, pictureType: 0)), image);
  });

  test('reads the picture from a FLAC PICTURE block', () {
    final block = Uint8List.fromList([
      ...be32(3),
      ...be32(9), ...ascii.encode('image/png'),
      ...be32(0),
      ...List.filled(16, 0),
      ...be32(image.length), ...image,
    ]);
    expect(flacPicture(block)?.data, image);
  });

  test('readEmbeddedArtwork reads an MP3 file, null without artwork', () async {
    final fs = MemoryFileSystem();
    final mp3 = fs.file('/a.mp3')
      ..writeAsBytesSync([...id3WithPicture(image), 0xff, 0xfb]);
    expect(await readEmbeddedArtwork(mp3), image);

    final plain = fs.file('/b.mp3')..writeAsBytesSync([0xff, 0xfb, 0, 0]);
    expect(await readEmbeddedArtwork(plain), isNull);
  });
}
