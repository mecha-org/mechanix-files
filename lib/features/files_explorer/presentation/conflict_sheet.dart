import 'package:flutter/material.dart';
import 'package:mechanix_files/features/files_explorer/data/models/conflict_resolution_strategy.dart';
import 'package:mechanix_files/l10n/app_localizations.dart';
import 'package:widgets/widgets.dart';

/// What the user chose for a name conflict.
class ConflictChoice {
  final ConflictResolutionStrategy strategy;

  /// Use [strategy] for the remaining conflicts too, without asking.
  final bool applyToAll;

  const ConflictChoice(this.strategy, {this.applyToAll = false});
}

/// Asks what to do with [fileName], which already exists where items are
/// pasted: Replace or Skip.
Future<ConflictChoice?> showConflictSheet(
  BuildContext context, {
  required String fileName,
  required int remaining,
}) {
  return MechanixBottomSheet.showModal<ConflictChoice>(
    context: context,
    useRootNavigator: true,
    showDragHandle: true,
    isDismissible: false,
    enableDrag: false,
    builder: (_) => ConflictSheet(fileName: fileName, remaining: remaining),
  );
}

class ConflictSheet extends StatefulWidget {
  final String fileName;
  final int remaining;

  const ConflictSheet({
    super.key,
    required this.fileName,
    required this.remaining,
  });

  @override
  State<ConflictSheet> createState() => _ConflictSheetState();
}

class _ConflictSheetState extends State<ConflictSheet> {
  /// Skip by default, so Continue never overwrites by accident.
  ConflictResolutionStrategy _strategy = ConflictResolutionStrategy.skip;
  bool _applyToAll = false;

  void _select(ConflictResolutionStrategy? value) {
    if (value != null) setState(() => _strategy = value);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final optionStyle = theme.textTheme.titleMedium?.copyWith(
      color: colorScheme.onSurface,
    );

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            /// "'some.pdf' already exists"
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 16),
              child: Text(
                l10n.fileAlreadyExists(widget.fileName),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleMedium?.copyWith(
                  color: colorScheme.onSurface,
                ),
              ),
            ),

            // Each option is a row with its control in the same fixed-width
            // slot, so the radio buttons, checkbox and labels line up.
            _OptionRow(
              label: l10n.replace,
              style: optionStyle,
              onTap: () => _select(ConflictResolutionStrategy.replace),
              control: MechanixRadio<ConflictResolutionStrategy>(
                key: const ValueKey('conflict_replace'),
                value: ConflictResolutionStrategy.replace,
                groupValue: _strategy,
                onChanged: _select,
              ),
            ),
            _OptionRow(
              label: l10n.skip,
              style: optionStyle,
              onTap: () => _select(ConflictResolutionStrategy.skip),
              control: MechanixRadio<ConflictResolutionStrategy>(
                key: const ValueKey('conflict_skip'),
                value: ConflictResolutionStrategy.skip,
                groupValue: _strategy,
                onChanged: _select,
              ),
            ),

            if (widget.remaining > 1)
              _OptionRow(
                label: l10n.applyToAllFiles(widget.remaining),
                style: optionStyle,
                onTap: () => setState(() => _applyToAll = !_applyToAll),
                control: MechanixCheckbox(
                  key: const ValueKey('conflict_apply_all'),
                  value: _applyToAll,
                  onChanged: (v) => setState(() => _applyToAll = v ?? false),
                ),
              ),

            const SizedBox(height: 24),

            Row(
              children: [
                Expanded(
                  child: MechanixButton.outline(
                    key: const ValueKey('conflict_close'),
                    size: ButtonSize.medium,
                    widthSizing: ButtonLayoutSizing.fill,
                    icon: Icons.close,
                    label: l10n.close.toUpperCase(),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: MechanixButton.filled(
                    key: const ValueKey('conflict_continue'),
                    size: ButtonSize.medium,
                    widthSizing: ButtonLayoutSizing.fill,
                    label: l10n.continueLabel.toUpperCase(),
                    onPressed:
                        () => Navigator.of(context).pop(
                          ConflictChoice(
                            _strategy,
                            applyToAll: widget.remaining > 1 && _applyToAll,
                          ),
                        ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// One option: [control] centred in a 48px slot, then [label].
class _OptionRow extends StatelessWidget {
  final Widget control;
  final String label;
  final TextStyle? style;
  final VoidCallback onTap;

  const _OptionRow({
    required this.control,
    required this.label,
    required this.style,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: SizedBox(
        height: 56,
        child: Row(
          children: [
            SizedBox(width: 48, child: Center(child: control)),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: style,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
