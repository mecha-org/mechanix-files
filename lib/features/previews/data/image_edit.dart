import 'dart:isolate';
import 'dart:typed_data';

import 'package:file/file.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;

/// Extensions the image editor can read and save.
const editableImageExtensions = {'.jpg', '.jpeg', '.png', '.bmp', '.webp'};

/// Whether [path] can be cropped and rotated.
bool isEditableImage(String path) =>
    editableImageExtensions.contains(p.extension(path).toLowerCase());

/// The extension an edit of [path] is saved with: the same, except WebP
/// (which can't be written) becomes PNG.
String editedExtension(String path) {
  final ext = p.extension(path).toLowerCase();
  return ext == '.webp' ? '.png' : ext;
}

/// A crop and a rotation to apply to an image.
class ImageEdit {
  /// Crop rectangle as fractions (0 to 1) of the image's width and height,
  /// as shown on screen (after its EXIF orientation).
  final double left;
  final double top;
  final double right;
  final double bottom;

  /// Clockwise quarter turns, applied after the crop.
  final int quarterTurns;

  const ImageEdit({
    this.left = 0,
    this.top = 0,
    this.right = 1,
    this.bottom = 1,
    this.quarterTurns = 0,
  });

  bool get hasCrop => left > 0 || top > 0 || right < 1 || bottom < 1;
  bool get hasRotation => quarterTurns % 4 != 0;
  bool get isEmpty => !hasCrop && !hasRotation;
}

/// Applies [edit] to the image in [bytes] and encodes it for [extension]
/// (from [editedExtension]). Throws a [FormatException] if the image can't
/// be read.
Uint8List editImageBytes(Uint8List bytes, String extension, ImageEdit edit) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) throw const FormatException('Unsupported image');

  // Match what was shown: pixels in their EXIF orientation.
  var image = img.bakeOrientation(decoded);

  if (edit.hasCrop) {
    final x = (edit.left * image.width).round().clamp(0, image.width - 1);
    final y = (edit.top * image.height).round().clamp(0, image.height - 1);
    final right = (edit.right * image.width).round().clamp(x + 1, image.width);
    final bottom = (edit.bottom * image.height).round().clamp(
      y + 1,
      image.height,
    );
    image = img.copyCrop(
      image,
      x: x,
      y: y,
      width: right - x,
      height: bottom - y,
    );
  }

  final turns = edit.quarterTurns % 4;
  if (turns != 0) image = img.copyRotate(image, angle: 90 * turns);

  switch (extension) {
    case '.jpg':
    case '.jpeg':
      return img.encodeJpg(image, quality: 95);
    case '.bmp':
      return img.encodeBmp(image);
    default:
      return img.encodePng(image);
  }
}

/// [editImageBytes] on a background isolate, so the UI keeps running.
Future<Uint8List> editImageInBackground(
  Uint8List bytes,
  String extension,
  ImageEdit edit,
) => Isolate.run(() => editImageBytes(bytes, extension, edit));

/// A free path next to [path] for its edited copy, e.g.
/// "two-cat (edited).jpg", then "two-cat (edited 2).jpg". Editing a copy
/// again doesn't stack the suffix.
String editedCopyPath(FileSystem fs, String path) {
  final dir = p.dirname(path);
  final ext = editedExtension(path);
  final base = p
      .basenameWithoutExtension(path)
      .replaceFirst(RegExp(r' \(edited(?: \d+)?\)$'), '');

  var candidate = p.join(dir, '$base (edited)$ext');
  for (var n = 2; fs.typeSync(candidate) != FileSystemEntityType.notFound; n++) {
    candidate = p.join(dir, '$base (edited $n)$ext');
  }
  return candidate;
}
