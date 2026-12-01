import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/providers.dart';
import '../theme/tokens.dart';
import 'dynamic_toast.dart';

const List<String> kItemNoteTags = <String>[
  '🌶️ Less Spicy',
  '🌶️🌶️ Extra Spicy',
  'Jain (No Onion/Garlic)',
  'Serve First',
  'Parcel / Pack',
  'Crispy',
  'Less Oil / Salt',
  'Separate Gravy',
];

const List<String> kOrderNoteTags = <String>[
  'VIP Table ⭐',
  'Serve Starters First',
  'Parcel / Pack',
  'Birthday Table 🎂',
  'Kids Friendly (No Chilly)',
  'Rush / Fast Table ⚡',
];

bool noteContainsTag(String text, String tag) => text
    .split(',')
    .map((s) => s.trim())
    .any((segment) => segment == tag);

/// Toggles [tag] inside [controller] as a comma-separated segment.
void toggleNoteTag(TextEditingController controller, String tag) {
  final parts = controller.text
      .split(',')
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .toList();
  if (parts.contains(tag)) {
    parts.removeWhere((p) => p == tag);
  } else {
    parts.add(tag);
  }
  final next = parts.join(', ');
  controller.value = TextEditingValue(
    text: next,
    selection: TextSelection.collapsed(offset: next.length),
  );
}

/// Horizontal or wrapped quick-select chips that toggle tags in [controller].
class NoteTagChips extends StatelessWidget {
  final TextEditingController controller;
  final List<String> tags;
  final bool wrap;
  final VoidCallback onChanged;

  const NoteTagChips({
    super.key,
    required this.controller,
    required this.tags,
    required this.onChanged,
    this.wrap = false,
  });

  Widget _buildChip(BuildContext context, String tag) {
    final isSelected = noteContainsTag(controller.text, tag);
    return GestureDetector(
      onTap: () {
        unawaited(HapticFeedback.selectionClick());
        toggleNoteTag(controller, tag);
        onChanged();
      },
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: wrap ? 8 : 10,
          vertical: wrap ? 4 : 6,
        ),
        decoration: BoxDecoration(
          color: isSelected
              ? context.palette.terraSoft
              : (wrap ? context.palette.paper : context.palette.surface),
          borderRadius: const BorderRadius.all(AppRadii.pill),
          border: Border.all(
            color: isSelected
                ? context.palette.terraBorder
                : context.palette.hairline,
            width: isSelected ? 1.5 : 1,
          ),
        ),
        child: Text(
          tag,
          style: AppTypography.caption.copyWith(
            fontSize: wrap ? 11 : null,
            color: isSelected
                ? context.palette.onTerraSoft
                : context.palette.ink70,
            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (wrap) {
      return Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [for (final tag in tags) _buildChip(context, tag)],
      );
    }
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final tag in tags)
            Padding(
              padding: const EdgeInsets.only(right: 6, bottom: 8),
              child: _buildChip(context, tag),
            ),
        ],
      ),
    );
  }
}

/// Shows a note dialog with quick tags, optional helper text, and an optional
/// secondary toggle (e.g. "Also apply to all cart items").
Future<({String note, bool secondaryChecked})?> showNoteEditorDialog(
  BuildContext context, {
  required String title,
  required String hintText,
  required List<String> tags,
  String initialNote = '',
  String? helperText,
  String? secondaryToggleLabel,
  bool initialSecondaryChecked = false,
  String confirmLabel = 'Save',
}) {
  return showDialog<({String note, bool secondaryChecked})>(
    context: context,
    builder: (ctx) => _NoteEditorDialog(
      title: title,
      hintText: hintText,
      tags: tags,
      initialNote: initialNote,
      helperText: helperText,
      secondaryToggleLabel: secondaryToggleLabel,
      initialSecondaryChecked: initialSecondaryChecked,
      confirmLabel: confirmLabel,
    ),
  );
}

class _NoteEditorDialog extends StatefulWidget {
  final String title;
  final String hintText;
  final List<String> tags;
  final String initialNote;
  final String? helperText;
  final String? secondaryToggleLabel;
  final bool initialSecondaryChecked;
  final String confirmLabel;

  const _NoteEditorDialog({
    required this.title,
    required this.hintText,
    required this.tags,
    required this.initialNote,
    this.helperText,
    this.secondaryToggleLabel,
    required this.initialSecondaryChecked,
    required this.confirmLabel,
  });

  @override
  State<_NoteEditorDialog> createState() => _NoteEditorDialogState();
}

class _NoteEditorDialogState extends State<_NoteEditorDialog> {
  late final TextEditingController _controller;
  late bool _secondaryChecked;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialNote);
    _secondaryChecked = widget.initialSecondaryChecked;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: context.palette.elevated,
      title: Text(widget.title, style: AppTypography.title),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            NoteTagChips(
              controller: _controller,
              tags: widget.tags,
              wrap: true,
              onChanged: () => setState(() {}),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _controller,
              maxLines: 3,
              autofocus: true,
              decoration: InputDecoration(
                hintText: widget.hintText,
                filled: true,
                fillColor: context.palette.surface,
                border: OutlineInputBorder(
                  borderRadius: const BorderRadius.all(AppRadii.sm),
                  borderSide: BorderSide(color: context.palette.hairline),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: const BorderRadius.all(AppRadii.sm),
                  borderSide: BorderSide(color: context.palette.hairline),
                ),
                focusedBorder: const OutlineInputBorder(
                  borderRadius: BorderRadius.all(AppRadii.sm),
                  borderSide: BorderSide(color: AppColors.terra, width: 1.5),
                ),
              ),
            ),
            if (widget.helperText != null) ...[
              const SizedBox(height: 8),
              Text(
                widget.helperText!,
                style: AppTypography.caption
                    .copyWith(color: context.palette.ink50),
              ),
            ],
            if (widget.secondaryToggleLabel != null) ...[
              const SizedBox(height: 6),
              InkWell(
                borderRadius: const BorderRadius.all(AppRadii.sm),
                onTap: () =>
                    setState(() => _secondaryChecked = !_secondaryChecked),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 24,
                        height: 24,
                        child: Checkbox(
                          value: _secondaryChecked,
                          activeColor: AppColors.terra,
                          onChanged: (v) => setState(
                              () => _secondaryChecked = v ?? false),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          widget.secondaryToggleLabel!,
                          style: AppTypography.caption.copyWith(
                            color: context.palette.ink,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop((
            note: _controller.text.trim(),
            secondaryChecked: _secondaryChecked,
          )),
          child: Text(widget.confirmLabel,
              style: TextStyle(color: context.palette.terraText)),
        ),
      ],
    );
  }
}

/// Prompts for a note and applies it to every line currently in [cartProvider].
Future<void> showApplyNoteToAllCartItemsDialog(
  BuildContext context,
  WidgetRef ref,
) async {
  final cart = ref.read(cartProvider);
  if (cart.isEmpty) return;
  final totalUnits = cart.fold<int>(0, (sum, l) => sum + l.qty);
  final firstNote = cart.first.itemNote.trim();
  final allShareSameNote =
      cart.every((l) => l.itemNote.trim() == firstNote);
  final overlay = Overlay.of(context, rootOverlay: true);
  final result = await showNoteEditorDialog(
    context,
    title: 'Note for all cart items',
    hintText: 'e.g. Less spicy, Jain, Serve first…',
    tags: kItemNoteTags,
    initialNote: allShareSameNote ? firstNote : '',
    helperText:
        'Applies to all $totalUnits ${totalUnits == 1 ? 'item' : 'items'} '
        '(${cart.length} ${cart.length == 1 ? 'line' : 'lines'}).'
        '${allShareSameNote ? '' : ' Existing item notes are kept.'}',
    confirmLabel: 'Apply to All',
  );
  if (result == null) return;
  if (allShareSameNote) {
    ref.read(cartProvider.notifier).applyNoteToAll(result.note, replace: true);
  } else {
    if (result.note.isEmpty) return;
    ref.read(cartProvider.notifier).applyNoteToAll(result.note);
  }
  DynamicToast.showOn(
    overlay,
    message: result.note.isEmpty
        ? 'Cleared note on all items'
        : 'Note applied to all $totalUnits items',
    kind: ToastKind.success,
    duration: const Duration(seconds: 2),
  );
}
