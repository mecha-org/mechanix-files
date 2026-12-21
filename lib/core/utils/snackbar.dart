import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:mechanix_files/core/utils/middle_ellipsis.dart';
import 'package:widgets/widgets.dart';

/// Shows [text] in a Mechanix snackbar at the top of the screen, as the Clock
/// and Music apps do.
void showAppSnackbar(
  BuildContext context,
  String text, {
  String? actionLabel,
  VoidCallback? onAction,
}) {
  final hasAction = actionLabel != null && onAction != null;

  _appSnackbar(
    context,
    message: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis),
    actionLabel: actionLabel,
    onAction: onAction,
    // An action makes MechanixSnackbar persist by default; hide it anyway.
    persist: false,
  ).show(context, duration: Duration(seconds: hasAction ? 4 : 2));
}

/// Shows a snackbar whose text follows [text] (e.g. "Copying 12 items ·
/// 45%") and stays until closed with the returned controller.
///
/// With [name], [text] holds [progressNameSlot] where the name goes, and
/// only the name is shortened (in the middle) to fit, so the rest, such as
/// the percentage, always shows.
MechanixSnackbarController showProgressSnackbar(
  BuildContext context,
  ValueListenable<String> text, {
  String? name,
  String? actionLabel,
  VoidCallback? onAction,
}) {
  return _appSnackbar(
    context,
    message: ValueListenableBuilder<String>(
      valueListenable: text,
      builder:
          (context, value, _) =>
              name == null || !value.contains(progressNameSlot)
                  ? Text(value, maxLines: 1, overflow: TextOverflow.ellipsis)
                  : _progressLabel(value, name),
    ),
    actionLabel: actionLabel,
    onAction: onAction,
    persist: true,
  ).show(context);
}

/// Marks where the name goes in a [showProgressSnackbar] text.
const progressNameSlot = '\uFFFC';

/// [text] with [name] in place of [progressNameSlot]: the name gets the width
/// the text around it leaves and is shortened in the middle to fit.
Widget _progressLabel(String text, String name) {
  final at = text.indexOf(progressNameSlot);
  final before = text.substring(0, at);
  final after = text.substring(at + progressNameSlot.length);
  return Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      if (before.isNotEmpty) Text(before, maxLines: 1, softWrap: false),
      Flexible(child: MiddleEllipsisText(name)),
      if (after.isNotEmpty) Text(after, maxLines: 1, softWrap: false),
    ],
  );
}

/// The app's snackbar look: a 48px flat grey bar with the message and
/// action on one line.
MechanixSnackbar _appSnackbar(
  BuildContext context, {
  required Widget message,
  String? actionLabel,
  VoidCallback? onAction,
  required bool persist,
}) {
  final colorScheme = Theme.of(context).colorScheme;
  final hasAction = actionLabel != null && onAction != null;

  return MechanixSnackbar(
    position: MechanixSnackbarPosition.top,
    message: SizedBox(
      height: 48,
      child: Align(alignment: AlignmentDirectional.centerStart, child: message),
    ),
    padding: const EdgeInsets.symmetric(horizontal: 16),
    action:
        hasAction
            ? MechanixSnackbarAction(label: actionLabel, onPressed: onAction)
            : null,
    // Message and action on one line, as in the design.
    layout: SnackbarLayout.inline,
    // Flat grey bar with no outline.
    backgroundColor: colorScheme.surfaceContainerHighest,
    foregroundColor: colorScheme.onSurface,
    borderColor: Colors.transparent,
    borderRadius: BorderRadius.circular(0),
    persist: persist,
  );
}
