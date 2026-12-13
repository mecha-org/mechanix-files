import 'package:file/file.dart';
import 'package:flutter/material.dart';
import 'package:mechanix_files/core/utils/app_file_system.dart';
import 'package:mechanix_files/l10n/app_localizations.dart';
import 'package:mechanix_files/core/constants/icons.dart';
import 'package:path/path.dart' as p;
import 'package:widgets/widgets.dart';

/// Checks a name when the user saves it: returns an error to show under the
/// field, or null to accept it (the sheet then closes with the name).
typedef NameSaveCallback = Future<String?> Function(String name);

/// Checks a name as it is typed: returns an error to show, or null.
typedef NameValidator = String? Function(String name);

/// Characters names can't contain.
const _forbiddenNameChars = r'/\:*?"<>|';

/// Why [name] isn't a valid file name, or null if it is.
String? invalidNameError(AppLocalizations l10n, String name) {
  if (name.split('').any(_forbiddenNameChars.contains)) {
    return l10n.invalidCharacters;
  }
  if (name == '.' || name == '..') return l10n.invalidName;
  return null;
}

/// Why [name] can't be used in folder [dir] (invalid or taken), or null.
Future<String?> nameErrorIn(
  AppLocalizations l10n,
  String dir,
  String name,
) async {
  final invalid = invalidNameError(l10n, name);
  if (invalid != null) return invalid;
  final type = await AppFileSystem.instance.type(
    p.join(dir, name),
    followLinks: false,
  );
  if (type != FileSystemEntityType.notFound) return l10n.nameAlreadyExists;
  return null;
}

/// Bottom sheet asking for a file or folder name, used for "New folder" and
/// "Rename"; with [obscureText], also for a PDF password.
Future<String?> showNameSheet(
  BuildContext context, {
  required String title,
  required String initialName,
  required NameSaveCallback onSave,
  NameValidator? validate,
  bool showBack = false,
  bool showClear = false,
  bool selectBaseName = false,
  ValueChanged<String>? onChanged,
  Key? fieldKey,
  bool obscureText = false,
  bool trimInput = true,
  String? hintText,
}) {
  return MechanixBottomSheet.showModal<String>(
    context: context,
    showDragHandle: true,
    // Stays open on a tap outside; closes with back, the check or a drag.
    isDismissible: false,
    builder:
        (_) => NameSheet(
          title: title,
          initialName: initialName,
          onSave: onSave,
          validate: validate,
          showBack: showBack,
          showClear: showClear,
          selectBaseName: selectBaseName,
          onChanged: onChanged,
          fieldKey: fieldKey,
          obscureText: obscureText,
          trimInput: trimInput,
          hintText: hintText,
        ),
  );
}

class NameSheet extends StatefulWidget {
  final String title;
  final String initialName;
  final NameSaveCallback onSave;

  /// Checked on every change; while it reports an error, saving is off.
  final NameValidator? validate;
  final bool showBack;
  final bool showClear;
  final bool selectBaseName;
  final ValueChanged<String>? onChanged;
  final Key? fieldKey;

  /// Hides the text, with an eye button to show it (passwords).
  final bool obscureText;

  /// Trims spaces from both ends before checking and saving; off for
  /// passwords.
  final bool trimInput;
  final String? hintText;

  const NameSheet({
    super.key,
    required this.title,
    required this.initialName,
    required this.onSave,
    this.validate,
    this.showBack = false,
    this.showClear = false,
    this.selectBaseName = false,
    this.onChanged,
    this.fieldKey,
    this.obscureText = false,
    this.trimInput = true,
    this.hintText,
  });

  @override
  State<NameSheet> createState() => _NameSheetState();
}

class _NameSheetState extends State<NameSheet> {
  late final TextEditingController _controller;

  /// Error from the last save, shown while the field still holds [_errorFor].
  String? _error;
  String? _errorFor;
  bool _saving = false;

  /// Whether the text is hidden right now (see [NameSheet.obscureText]).
  late bool _hidden = widget.obscureText;

  String _value(String text) => widget.trimInput ? text.trim() : text;

  @override
  void initState() {
    super.initState();
    final name = widget.initialName;
    final ext = p.extension(name);
    final end =
        widget.selectBaseName && ext.isNotEmpty && ext.length < name.length
            ? name.length - ext.length
            : name.length;
    _controller = TextEditingController(text: name)
      ..selection = TextSelection(baseOffset: 0, extentOffset: end);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _value(_controller.text);
    if (name.isEmpty || _saving || widget.validate?.call(name) != null) return;

    setState(() => _saving = true);
    final error = await widget.onSave(name);
    if (!mounted) return;

    if (error != null) {
      setState(() {
        _saving = false;
        _error = error;
        _errorFor = name;
      });
      return;
    }
    Navigator.of(context).pop(name);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final underline = UnderlineInputBorder(
      borderSide: BorderSide(color: colorScheme.outline),
    );
    final focusedUnderline = UnderlineInputBorder(
      borderSide: BorderSide(color: colorScheme.primary, width: 2),
    );
    final errorUnderline = UnderlineInputBorder(
      borderSide: BorderSide(color: colorScheme.error, width: 2),
    );

    return Padding(
      // Keeps the field above the on-screen keyboard.
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 20),
          child: ValueListenableBuilder<TextEditingValue>(
            valueListenable: _controller,
            builder: (context, value, _) {
              final name = _value(value.text);
              final liveError =
                  name.isEmpty ? null : widget.validate?.call(name);
              final canSave = name.isNotEmpty && liveError == null && !_saving;
              final error = liveError ?? (name == _errorFor ? _error : null);

              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  /// Header: [back] title, check
                  Row(
                    children: [
                      if (widget.showBack) ...[
                        MechanixIconButton.standard(
                          key: const ValueKey('name_sheet_back'),
                          type: IconButtonType.rounded,
                          icon: ImageIcon(
                            const AssetImage(FileIcons.back),
                            color: colorScheme.onSurface,
                            size: 24,
                          ),
                          onPressed: () => Navigator.of(context).pop(),
                        ),
                        const SizedBox(width: 4),
                      ] else
                        const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          widget.title,
                          style: theme.textTheme.titleLarge?.copyWith(
                            color: colorScheme.onSurface,
                          ),
                        ),
                      ),
                      MechanixIconButton.standard(
                        key: const ValueKey('name_sheet_save'),
                        type: IconButtonType.rounded,
                        icon: ImageIcon(
                          const AssetImage(FileIcons.check),
                          color:
                              canSave
                                  ? colorScheme.onSurface
                                  : colorScheme.onSurface.withValues(
                                    alpha: 0.38,
                                  ),
                          size: 24,
                        ),
                        onPressed: canSave ? _save : null,
                      ),
                    ],
                  ),

                  /// Name field with an underline
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 24, 12, 0),
                    child: MechanixTextField.outlined(
                      key: widget.fieldKey,
                      controller: _controller,
                      autofocus: true,
                      textInputAction: TextInputAction.done,
                      style: theme.textTheme.titleLarge?.copyWith(
                        color: colorScheme.onSurface,
                      ),
                      decoration: InputDecoration(
                        contentPadding: const EdgeInsets.symmetric(
                          vertical: 16,
                        ),
                        border: underline,
                        enabledBorder: underline,
                        focusedBorder: focusedUnderline,
                        errorBorder: errorUnderline,
                        focusedErrorBorder: errorUnderline,
                        error: error == null ? null : _ErrorLine(error),
                        hintText: widget.hintText,
                        hintStyle: theme.textTheme.titleLarge?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                      obscureText: _hidden,
                      suffixIcon:
                          widget.obscureText && value.text.isNotEmpty
                              ? MechanixIconButton.standard(
                                key: const ValueKey('name_sheet_reveal'),
                                type: IconButtonType.rounded,
                                icon: ImageIcon(
                                  AssetImage(
                                    _hidden
                                        ? FileIcons.eye
                                        : FileIcons.eyeSlash,
                                  ),
                                  color: colorScheme.onSurface,
                                  size: 24,
                                ),
                                onPressed:
                                    () => setState(() => _hidden = !_hidden),
                              )
                              : widget.showClear && value.text.isNotEmpty
                              ? MechanixIconButton.standard(
                                key: const ValueKey('name_sheet_clear'),
                                type: IconButtonType.rounded,
                                icon: ImageIcon(
                                  const AssetImage(FileIcons.close),
                                  color: colorScheme.onSurface,
                                  size: 24,
                                ),
                                onPressed: () {
                                  _controller.clear();
                                  widget.onChanged?.call('');
                                },
                              )
                              : null,
                      onChanged: widget.onChanged,
                      onSubmitted: (_) => _save(),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Error under the field: an alert icon and the message, in the error color.
class _ErrorLine extends StatelessWidget {
  final String message;

  const _ErrorLine(this.message);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.error;

    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        children: [
          Icon(Icons.error_outline, size: 20, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: theme.textTheme.bodyMedium?.copyWith(color: color),
            ),
          ),
        ],
      ),
    );
  }
}
