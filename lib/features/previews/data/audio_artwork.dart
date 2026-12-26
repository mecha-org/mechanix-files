import 'dart:convert';
import 'dart:typed_data';

import 'package:file/file.dart';

/// Largest picture block read, so a broken size can't load a huge file.
const _maxArtworkBytes = 16 * 1024 * 1024;

/// The cover picture embedded in an MP3 (ID3v2 APIC) or FLAC (PICTURE
/// block) file, or null if it has none or the file can't be read.
Future<Uint8List?> readEmbeddedArtwork(File file) async {
  RandomAccessFile? raf;
  try {
    raf = await file.open();
    final head = await raf.read(4);
    if (head.length < 4) return null;

    if (head[0] == 0x49 && head[1] == 0x44 && head[2] == 0x33) {
      // "ID3": header is 10 bytes, then the tag.
      await raf.setPosition(0);
      final header = await raf.read(10);
      if (header.length < 10) return null;
      final size = _syncsafe(header, 6);
      if (size <= 0 || size > _maxArtworkBytes) return null;
      // One byte buffer for header + tag, filled in place (no List<int>
      // concatenation or extra copy).
      final tag = Uint8List(10 + size)..setRange(0, 10, header);
      final end = await raf.readInto(tag, 10);
      return id3Artwork(
        end == tag.length ? tag : Uint8List.sublistView(tag, 0, end),
      );
    }

    if (ascii.decode(head, allowInvalid: true) == 'fLaC') {
      return await _flacArtwork(raf);
    }
    return null;
  } catch (_) {
    return null;
  } finally {
    await raf?.close();
  }
}

/// The front cover (or first picture) in an ID3v2.3/2.4 [tag], header
/// included. Unsynchronised tags and ID3v2.2 aren't supported.
Uint8List? id3Artwork(Uint8List tag) {
  if (tag.length < 10) return null;
  final major = tag[3];
  final flags = tag[5];
  if (major != 3 && major != 4) return null;
  if (flags & 0x80 != 0) return null; // unsynchronisation

  var pos = 10;
  if (flags & 0x40 != 0) {
    if (pos + 4 > tag.length) return null;
    // Extended header: v2.4 size includes itself; v2.3 doesn't.
    final extSize =
        major == 4 ? _syncsafe(tag, pos) : _uint32(tag, pos) + 4;
    pos += extSize;
  }

  final end = (10 + _syncsafe(tag, 6)).clamp(0, tag.length);
  Uint8List? first;
  while (pos + 10 <= end) {
    final id = ascii.decode(tag.sublist(pos, pos + 4), allowInvalid: true);
    if (id.codeUnits.every((c) => c == 0)) break; // padding
    final size = major == 4 ? _syncsafe(tag, pos + 4) : _uint32(tag, pos + 4);
    final start = pos + 10;
    if (size <= 0 || start + size > end) break;

    if (id == 'APIC') {
      // A view, not a copy: the picture can be megabytes.
      final picture = _apic(Uint8List.sublistView(tag, start, start + size));
      if (picture != null) {
        if (picture.type == 3) return picture.data; // front cover
        first ??= picture.data;
      }
    }
    pos = start + size;
  }
  return first;
}

/// APIC frame: encoding, MIME (Latin-1, null-ended), picture type,
/// description (null-ended in the frame's encoding), then the image.
({int type, Uint8List data})? _apic(Uint8List frame) {
  if (frame.length < 4) return null;
  final encoding = frame[0];
  var pos = frame.indexOf(0, 1);
  if (pos < 0 || pos + 1 >= frame.length) return null;
  final type = frame[pos + 1];
  pos += 2;

  // UTF-16 descriptions end with two zero bytes, others with one.
  if (encoding == 1 || encoding == 2) {
    while (pos + 1 < frame.length &&
        !(frame[pos] == 0 && frame[pos + 1] == 0)) {
      pos += 2;
    }
    pos += 2;
  } else {
    final nul = frame.indexOf(0, pos);
    if (nul < 0) return null;
    pos = nul + 1;
  }
  if (pos >= frame.length) return null;
  return (type: type, data: Uint8List.sublistView(frame, pos));
}

/// Walks FLAC metadata blocks for a PICTURE (type 6), front cover first.
Future<Uint8List?> _flacArtwork(RandomAccessFile raf) async {
  Uint8List? first;
  var last = false;
  while (!last) {
    final header = await raf.read(4);
    if (header.length < 4) break;
    last = header[0] & 0x80 != 0;
    final type = header[0] & 0x7f;
    final length = (header[1] << 16) | (header[2] << 8) | header[3];

    if (type == 6 && length <= _maxArtworkBytes) {
      final block = await raf.read(length);
      final picture = flacPicture(block);
      if (picture != null) {
        if (picture.type == 3) return picture.data;
        first ??= picture.data;
      }
    } else {
      await raf.setPosition(await raf.position() + length);
    }
  }
  return first;
}

/// A FLAC PICTURE block: type, MIME, description, sizes, then the image.
({int type, Uint8List data})? flacPicture(Uint8List block) {
  try {
    var pos = 0;
    final type = _uint32(block, pos);
    pos += 4;
    pos += 4 + _uint32(block, pos); // MIME
    pos += 4 + _uint32(block, pos); // description
    pos += 16; // width, height, depth, colours
    final length = _uint32(block, pos);
    pos += 4;
    if (pos + length > block.length) return null;
    return (type: type, data: Uint8List.sublistView(block, pos, pos + length));
  } catch (_) {
    return null;
  }
}

int _uint32(List<int> b, int i) =>
    (b[i] << 24) | (b[i + 1] << 16) | (b[i + 2] << 8) | b[i + 3];

int _syncsafe(List<int> b, int i) =>
    ((b[i] & 0x7f) << 21) |
    ((b[i + 1] & 0x7f) << 14) |
    ((b[i + 2] & 0x7f) << 7) |
    (b[i + 3] & 0x7f);
