import 'dart:collection';

import 'package:flutter/material.dart';

/// [text] shortened in the middle to fit [maxWidth] on one line, keeping the
/// extension when [keepExtension], e.g. "holiday_ph…_2024.jpg".
String middleEllipsisString(
  String text,
  double maxWidth,
  TextStyle style, {
  TextScaler textScaler = TextScaler.noScaling,
  bool keepExtension = true,
}) {
  final painter = TextPainter(
    textDirection: TextDirection.ltr,
    maxLines: 1,
    textScaler: textScaler,
  );

  try {
    painter.text = TextSpan(text: text, style: style);
    painter.layout(maxWidth: maxWidth);

    if (!painter.didExceedMaxLines) return text;

    final dot = text.lastIndexOf('.');
    final hasExt = keepExtension && dot > 0 && dot < text.length - 1;

    final ext = hasExt ? text.substring(dot) : '';
    final base = hasExt ? text.substring(0, dot) : text;

    const ellipsis = '…';

    int low = 0;
    int high = base.length;
    String finalText = '$ellipsis$ext';

    while (low <= high) {
      final mid = (low + high) ~/ 2;
      final left = base.substring(0, (mid * 0.6).floor());
      final right = base.substring(base.length - (mid - left.length));

      final candidate = '$left$ellipsis$right$ext';

      painter.text = TextSpan(text: candidate, style: style);
      painter.layout(maxWidth: maxWidth);

      if (painter.didExceedMaxLines) {
        high = mid - 1;
      } else {
        finalText = candidate;
        low = mid + 1;
      }
    }

    return finalText;
  } finally {
    painter.dispose();
  }
}

/// One line of [text] shortened in the middle when it doesn't fit.
///
/// Results are cached by text, width and style, so rebuilding a list doesn't
/// measure the same names again.
class MiddleEllipsisText extends StatelessWidget {
  final String text;
  final TextStyle? style;

  /// Keep the part after the last dot whole; false for folder names.
  final bool keepExtension;

  const MiddleEllipsisText(
    this.text, {
    super.key,
    this.style,
    this.keepExtension = true,
  });

  static const _maxCached = 500;
  static final _cache = LinkedHashMap<_Key, String>();

  @override
  Widget build(BuildContext context) {
    final effectiveStyle = DefaultTextStyle.of(context).style.merge(style);
    final textScaler = MediaQuery.textScalerOf(context);

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxWidth = constraints.maxWidth;
        if (!maxWidth.isFinite) {
          return Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: effectiveStyle,
          );
        }

        final key = _Key(
          text,
          maxWidth,
          effectiveStyle,
          textScaler,
          keepExtension,
        );
        var shown = _cache.remove(key);
        shown ??= middleEllipsisString(
          text,
          maxWidth,
          effectiveStyle,
          textScaler: textScaler,
          keepExtension: keepExtension,
        );
        _cache[key] = shown;
        if (_cache.length > _maxCached) _cache.remove(_cache.keys.first);

        return Text(
          shown,
          maxLines: 1,
          softWrap: false,
          overflow: TextOverflow.clip,
          style: effectiveStyle,
        );
      },
    );
  }
}

class _Key {
  final String text;
  final double width;
  final TextStyle style;
  final TextScaler scaler;
  final bool keepExtension;

  const _Key(
    this.text,
    this.width,
    this.style,
    this.scaler,
    this.keepExtension,
  );

  @override
  bool operator ==(Object other) =>
      other is _Key &&
      other.text == text &&
      other.width == width &&
      other.style == style &&
      other.scaler == scaler &&
      other.keepExtension == keepExtension;

  @override
  int get hashCode => Object.hash(text, width, style, scaler, keepExtension);
}
