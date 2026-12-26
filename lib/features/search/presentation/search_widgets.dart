import 'package:flutter/material.dart';

/// Draws composing text (a word the keyboard is still predicting) without the
/// default underline.
class PlainTextEditingController extends TextEditingController {
  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) => super.buildTextSpan(
    context: context,
    style: style,
    withComposing: false,
  );
}

/// Decoration for a search field in a header: no border, fill or padding
/// from the app's input theme, only [hintText].
InputDecoration searchFieldDecoration(
  BuildContext context, {
  String? hintText,
}) {
  final theme = Theme.of(context);
  const noBorder = InputBorder.none;

  return InputDecoration(
    isDense: true,
    isCollapsed: true,
    contentPadding: EdgeInsets.zero,
    filled: false,
    border: noBorder,
    enabledBorder: noBorder,
    focusedBorder: noBorder,
    disabledBorder: noBorder,
    errorBorder: noBorder,
    focusedErrorBorder: noBorder,
    hintText: hintText,
    hintStyle: theme.textTheme.titleMedium?.copyWith(
      color: theme.colorScheme.onSecondaryFixed,
    ),
  );
}

/// A one-line [name] with the first match of [query] (ignoring case) in
/// [highlightColor].
class HighlightedName extends StatelessWidget {
  final String name;
  final String query;
  final TextStyle? style;
  final Color highlightColor;

  const HighlightedName({
    super.key,
    required this.name,
    required this.query,
    required this.highlightColor,
    this.style,
  });

  @override
  Widget build(BuildContext context) {
    final q = query.trim();
    final at = q.isEmpty ? -1 : name.toLowerCase().indexOf(q.toLowerCase());
    if (at < 0) {
      return Text(
        name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: style,
      );
    }

    final end = at + q.length;
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(text: name.substring(0, at)),
          TextSpan(
            text: name.substring(at, end),
            style: TextStyle(color: highlightColor),
          ),
          TextSpan(text: name.substring(end)),
        ],
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: style,
    );
  }
}

/// Centered "no results" message: [title], with [subtitle] under it.
class SearchNoResults extends StatelessWidget {
  final String title;
  final String? subtitle;

  const SearchNoResults({super.key, required this.title, this.subtitle});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              title,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium?.copyWith(
                color: colorScheme.onSurface,
              ),
            ),
            if (subtitle != null) ...[
              const SizedBox(height: 4),
              Text(
                subtitle!,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
