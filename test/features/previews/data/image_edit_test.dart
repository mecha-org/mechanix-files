import 'package:file/memory.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:mechanix_files/features/previews/data/image_edit.dart';

void main() {
  // 2x1 image: red on the left, blue on the right.
  img.Image twoPixels() {
    final image = img.Image(width: 2, height: 1);
    image.setPixelRgb(0, 0, 255, 0, 0);
    image.setPixelRgb(1, 0, 0, 0, 255);
    return image;
  }

  img.Image edit(ImageEdit edit) =>
      img.decodePng(
        editImageBytes(img.encodePng(twoPixels()), '.png', edit),
      )!;

  test('rotates clockwise, as shown on screen', () {
    final rotated = edit(const ImageEdit(quarterTurns: 1));
    expect(rotated.width, 1);
    expect(rotated.height, 2);
    expect(rotated.getPixel(0, 0).r, 255); // red now on top
    expect(rotated.getPixel(0, 1).b, 255); // blue below
  });

  test('crops by fractions of the image', () {
    final cropped = edit(const ImageEdit(left: 0.5));
    expect(cropped.width, 1);
    expect(cropped.getPixel(0, 0).b, 255);
  });

  test('ImageEdit knows when nothing changed', () {
    expect(const ImageEdit().isEmpty, isTrue);
    expect(const ImageEdit(quarterTurns: 4).isEmpty, isTrue);
    expect(const ImageEdit(right: 0.9).isEmpty, isFalse);
  });

  test('editable types and saved extension', () {
    expect(isEditableImage('/a/b.JPG'), isTrue);
    expect(isEditableImage('/a/b.gif'), isFalse);
    expect(isEditableImage('/a/b.svg'), isFalse);
    expect(editedExtension('/a/b.webp'), '.png');
    expect(editedExtension('/a/b.jpeg'), '.jpeg');
  });

  test('copy names count up and do not stack', () {
    final fs = MemoryFileSystem();
    fs.file('/p/two-cat.jpg').createSync(recursive: true);
    expect(editedCopyPath(fs, '/p/two-cat.jpg'), '/p/two-cat (edited).jpg');

    fs.file('/p/two-cat (edited).jpg').createSync();
    expect(editedCopyPath(fs, '/p/two-cat.jpg'), '/p/two-cat (edited 2).jpg');
    expect(
      editedCopyPath(fs, '/p/two-cat (edited).jpg'),
      '/p/two-cat (edited 2).jpg',
    );
  });
}
