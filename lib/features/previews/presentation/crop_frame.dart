import 'package:flutter/material.dart';

/// [image] fitted into the available space with a crop frame on top: drag a
/// corner handle to resize, or inside the frame to move it.
///
/// [rect] is the crop as fractions (0 to 1) of the image's width and height.
class CropFrame extends StatefulWidget {
  final ImageProvider image;

  /// The image's size, used to fit it and keep the frame on it.
  final Size imageSize;
  final Rect rect;
  final ValueChanged<Rect> onChanged;

  const CropFrame({
    super.key,
    required this.image,
    required this.imageSize,
    required this.rect,
    required this.onChanged,
  });

  @override
  State<CropFrame> createState() => _CropFrameState();
}

enum _Drag { none, move, topLeft, topRight, bottomLeft, bottomRight }

class _CropFrameState extends State<CropFrame> {
  /// Touch area around each corner handle.
  static const double _handleReach = 32;

  /// Smallest frame side, in logical pixels.
  static const double _minSide = 48;

  _Drag _drag = _Drag.none;

  /// Where the image is drawn inside [size].
  Rect _imageRect(Size size) {
    final fitted =
        applyBoxFit(BoxFit.contain, widget.imageSize, size).destination;
    return Alignment.center.inscribe(fitted, Offset.zero & size);
  }

  Rect _frameRect(Rect imageRect) => Rect.fromLTRB(
    imageRect.left + widget.rect.left * imageRect.width,
    imageRect.top + widget.rect.top * imageRect.height,
    imageRect.left + widget.rect.right * imageRect.width,
    imageRect.top + widget.rect.bottom * imageRect.height,
  );

  _Drag _hit(Offset point, Rect frame) {
    bool near(Offset corner) => (point - corner).distance <= _handleReach;
    if (near(frame.topLeft)) return _Drag.topLeft;
    if (near(frame.topRight)) return _Drag.topRight;
    if (near(frame.bottomLeft)) return _Drag.bottomLeft;
    if (near(frame.bottomRight)) return _Drag.bottomRight;
    if (frame.contains(point)) return _Drag.move;
    return _Drag.none;
  }

  void _update(Offset delta, Rect imageRect) {
    if (imageRect.isEmpty) return;
    final dx = delta.dx / imageRect.width;
    final dy = delta.dy / imageRect.height;
    final minW = (_minSide / imageRect.width).clamp(0.0, 1.0);
    final minH = (_minSide / imageRect.height).clamp(0.0, 1.0);
    final r = widget.rect;

    Rect next;
    switch (_drag) {
      case _Drag.none:
        return;
      case _Drag.move:
        final left = (r.left + dx).clamp(0.0, 1 - r.width);
        final top = (r.top + dy).clamp(0.0, 1 - r.height);
        next = Rect.fromLTWH(left, top, r.width, r.height);
      case _Drag.topLeft:
        next = Rect.fromLTRB(
          (r.left + dx).clamp(0.0, r.right - minW),
          (r.top + dy).clamp(0.0, r.bottom - minH),
          r.right,
          r.bottom,
        );
      case _Drag.topRight:
        next = Rect.fromLTRB(
          r.left,
          (r.top + dy).clamp(0.0, r.bottom - minH),
          (r.right + dx).clamp(r.left + minW, 1.0),
          r.bottom,
        );
      case _Drag.bottomLeft:
        next = Rect.fromLTRB(
          (r.left + dx).clamp(0.0, r.right - minW),
          r.top,
          r.right,
          (r.bottom + dy).clamp(r.top + minH, 1.0),
        );
      case _Drag.bottomRight:
        next = Rect.fromLTRB(
          r.left,
          r.top,
          (r.right + dx).clamp(r.left + minW, 1.0),
          (r.bottom + dy).clamp(r.top + minH, 1.0),
        );
    }
    widget.onChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        final imageRect = _imageRect(size);
        final frame = _frameRect(imageRect);

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onPanStart: (d) => _drag = _hit(d.localPosition, frame),
          onPanUpdate: (d) => _update(d.delta, imageRect),
          onPanEnd: (_) => _drag = _Drag.none,
          onPanCancel: () => _drag = _Drag.none,
          child: Stack(
            children: [
              Positioned.fromRect(
                rect: imageRect,
                // Not repainted while the frame is dragged.
                child: RepaintBoundary(
                  child: Image(image: widget.image, fit: BoxFit.fill),
                ),
              ),
              Positioned.fill(
                child: CustomPaint(
                  painter: _CropPainter(
                    frame: frame,
                    imageRect: imageRect,
                    dim: Colors.black.withValues(alpha: 0.5),
                    line: Colors.white,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Dims the image outside [frame], then draws the frame and its corner
/// handles.
class _CropPainter extends CustomPainter {
  final Rect frame;
  final Rect imageRect;
  final Color dim;
  final Color line;

  _CropPainter({
    required this.frame,
    required this.imageRect,
    required this.dim,
    required this.line,
  });

  static const double _handleSize = 10;

  @override
  void paint(Canvas canvas, Size size) {
    final outside =
        Path()
          ..fillType = PathFillType.evenOdd
          ..addRect(imageRect)
          ..addRect(frame);
    canvas.drawPath(outside, Paint()..color = dim);

    canvas.drawRect(
      frame,
      Paint()
        ..color = line
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );

    final handle = Paint()..color = line;
    for (final corner in [
      frame.topLeft,
      frame.topRight,
      frame.bottomLeft,
      frame.bottomRight,
    ]) {
      canvas.drawRect(
        Rect.fromCenter(
          center: corner,
          width: _handleSize,
          height: _handleSize,
        ),
        handle,
      );
    }
  }

  @override
  bool shouldRepaint(_CropPainter old) =>
      old.frame != frame ||
      old.imageRect != imageRect ||
      old.dim != dim ||
      old.line != line;
}
