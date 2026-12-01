import 'package:flutter/material.dart';
import '../data/money.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/providers.dart';
import '../data/currency.dart';
import '../theme/tokens.dart';
import 'app_input_box.dart';
import 'app_surface.dart';
import 'dynamic_toast.dart';
import 'liquid_chrome.dart';
import 'note_tag_chips.dart';
import 'sheet_handle.dart';
import 'stepper_button.dart';

class ItemDetailSheet extends ConsumerStatefulWidget {
  final MenuItem item;
  final bool autoFocusNote;

  /// The cart line being changed. Null means the sheet adds a new line, which
  /// is what every menu entry point wants: a second size, portion or add-on
  /// combination of an item must sit next to the first, not replace it.
  final CartLine? editing;

  const ItemDetailSheet({
    super.key,
    required this.item,
    this.autoFocusNote = false,
    this.editing,
  });

  @override
  ConsumerState<ItemDetailSheet> createState() => _ItemDetailSheetState();

  static Future<void> show(BuildContext context, MenuItem item,
      {bool autoFocusNote = false, CartLine? editing}) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.32),
      builder: (_) => ItemDetailSheet(
          item: item, autoFocusNote: autoFocusNote, editing: editing),
    );
  }
}

class _ItemDetailSheetState extends ConsumerState<ItemDetailSheet> {
  int _qty = 1;
  int? _existingLineUid;
  final Map<String, String> _singleSelections = {};
  final Set<String> _multiSelections = {};

  final Map<String, Set<String>> _addonSelections = {};
  String _note = '';
  late final TextEditingController _noteController;
  String? _selectedVariationId;
  final FocusNode _noteFocusNode = FocusNode();
  final TextEditingController _weightController = TextEditingController();

  bool get _isWeighed => widget.item.isWeighed;
  double? get _weight => double.tryParse(_weightController.text.trim());

  bool get _hasServerOptions => widget.item.optionGroups.isNotEmpty;
  bool get _hasAddonGroups => widget.item.addonGroups.isNotEmpty;

  bool get _variationsEnabled => ref.read(flagsProvider).itemVariations;
  bool get _hasVariations =>
      _variationsEnabled && widget.item.variations.isNotEmpty;

  MenuItemVariation? get _selectedVariation => widget.item.variations
      .where((v) => v.id == _selectedVariationId)
      .firstOrNull;

  @override
  void initState() {
    super.initState();
    _initDefaults();
    final editing = widget.editing;
    if (editing != null) _loadLine(editing);
    _noteController = TextEditingController(text: _note);
    if (widget.autoFocusNote) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _noteFocusNode.requestFocus();
      });
    }
  }

  void _initDefaults() {
    _singleSelections.clear();
    _multiSelections.clear();
    _addonSelections.clear();
    _selectedVariationId =
        _hasVariations ? widget.item.variations.first.id : null;
    for (final group in widget.item.optionGroups) {
      if ((group.isRequired || group.minSelect > 0) &&
          group.options.isNotEmpty) {
        _singleSelections[group.id] = group.options.first.id;
      }
    }
  }

  /// Switches an add-mode sheet into editing an existing cart [line],
  /// preserving any note already typed in the box.
  void _switchToLine(CartLine line) {
    final typedNote = _noteController.text.trim();
    _initDefaults();
    _loadLine(line);
    if (typedNote.isNotEmpty) {
      _note = mergeCartNote(line.itemNote, typedNote);
    }
    _noteController.value = TextEditingValue(
      text: _note,
      selection: TextSelection.collapsed(offset: _note.length),
    );
    setState(() {});
  }

  Future<void> _pickLineToEdit(List<CartLine> lines) async {
    final picked = await showModalBottomSheet<CartLine>(
      context: context,
      backgroundColor: context.palette.elevated,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: AppRadii.lg),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Choose line to edit', style: AppTypography.title),
            const SizedBox(height: 12),
            for (final line in lines)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  '${line.qty}× ${line.item.name}'
                  '${line.mods.isNotEmpty ? ' · ${line.mods.join(', ')}' : ''}',
                  style: AppTypography.bodyMd,
                ),
                subtitle: line.itemNote.isNotEmpty
                    ? Text('"${line.itemNote}"',
                        style: AppTypography.caption
                            .copyWith(color: ctx.palette.terraText))
                    : null,
                trailing: Text(formatRupeesCompact(line.lineTotal),
                    style: AppTypography.bodyMd
                        .copyWith(fontWeight: FontWeight.w600)),
                onTap: () => Navigator.of(ctx).pop(line),
              ),
            SizedBox(height: ctx.sheetBottomInset),
          ],
        ),
      ),
    );
    if (picked != null && mounted) _switchToLine(picked);
  }

  /// Starts from everything the line already carries, so "Update Item"
  /// without changes leaves it exactly as it was. Options are matched by name
  /// because that is all a cart line keeps of them.
  void _loadLine(CartLine line) {
    _existingLineUid = line.uid;
    _qty = line.qty;
    _note = line.itemNote;
    if (line.variationId != null &&
        widget.item.variations.any((v) => v.id == line.variationId)) {
      _selectedVariationId = line.variationId;
    }
    if (line.weight != null) _weightController.text = '${line.weight}';
    if (line.selectedOptions.isNotEmpty) {
      for (final group in widget.item.optionGroups) {
        _singleSelections.remove(group.id);
        for (final option in group.options) {
          final chosen = line.selectedOptions.any(
              (o) => o.groupName == group.name && o.optionName == option.name);
          if (!chosen) continue;
          if (group.maxSelect > 1) {
            _multiSelections.add(option.id);
          } else {
            _singleSelections[group.id] = option.id;
          }
        }
      }
    }
    for (final group in line.selectedAddons) {
      _addonSelections[group.groupId] = {
        for (final choice in group.choices) choice.choiceId,
      };
    }
  }

  @override
  void dispose() {
    _noteFocusNode.dispose();
    _noteController.dispose();
    _weightController.dispose();
    super.dispose();
  }

  Money get _serverOptionExtra =>
      _selectedServerOptions.map((o) => o.priceModifier).sumMoney();

  List<SelectedOption> get _selectedServerOptions {
    final selected = <SelectedOption>[];
    for (final group in widget.item.optionGroups) {
      for (final option in group.options) {
        final isSelected = _singleSelections[group.id] == option.id ||
            _multiSelections.contains(option.id);
        if (!isSelected) continue;
        selected.add(SelectedOption(
          groupName: group.name,
          optionName: option.name,
          priceModifier: option.priceModifier,
        ));
      }
    }
    return selected;
  }

  Money get _addonExtra =>
      _selectedAddonGroups.map((g) => g.extraPrice).sumMoney();

  List<SelectedAddonGroup> get _selectedAddonGroups {
    final result = <SelectedAddonGroup>[];
    for (final group in widget.item.addonGroups) {
      final chosenIds = _addonSelections[group.id] ?? const <String>{};
      if (chosenIds.isEmpty) continue;
      final choices = group.choices
          .where((c) => chosenIds.contains(c.id))
          .map((c) => SelectedAddonChoice(
                choiceId: c.id,
                name: c.name,
                price: c.price,
              ))
          .toList();
      if (choices.isEmpty) continue;
      result.add(SelectedAddonGroup(
        groupId: group.id,
        groupName: group.name,
        choices: choices,
      ));
    }
    return result;
  }

  void _submit({bool applyNoteToAllCart = false}) {
    HapticFeedback.mediumImpact();
    final modLabels = <String>[];
    final selectedOpts = <SelectedOption>[];

    for (final option in _selectedServerOptions) {
      modLabels.add(option.optionName);
      selectedOpts.add(option);
    }
    final selectedAddonGroups = _selectedAddonGroups;
    for (final group in selectedAddonGroups) {
      for (final choice in group.choices) {
        modLabels.add(choice.name);
      }
    }

    final variationPriceDiff =
        (_selectedVariation?.price ?? widget.item.price) - widget.item.price;
    final allMods = [
      if (_selectedVariation != null) _selectedVariation!.name,
      ...modLabels,
    ];
    final note = _noteController.text.trim();
    final cartNotifier = ref.read(cartProvider.notifier);

    if (_existingLineUid != null) {
      cartNotifier.updateCustomByUid(
        _existingLineUid!,
        item: widget.item,
        qty: _qty,
        mods: allMods,
        selectedOptions: selectedOpts,
        selectedAddons: selectedAddonGroups,
        modsExtra: _serverOptionExtra + variationPriceDiff,
        itemNote: note,
        variationId: _selectedVariationId,
        variationName: _selectedVariation?.name,
        weight: _isWeighed ? _weight : null,
      );
    } else {
      cartNotifier.addCustom(
        item: widget.item,
        qty: _qty,
        mods: allMods,
        selectedOptions: selectedOpts,
        selectedAddons: selectedAddonGroups,
        modsExtra: _serverOptionExtra + variationPriceDiff,
        itemNote: note,
        variationId: _selectedVariationId,
        variationName: _selectedVariation?.name,
        weight: _isWeighed ? _weight : null,
      );
    }
    if (applyNoteToAllCart && note.isNotEmpty) {
      cartNotifier.applyNoteToAll(note);
    }
    final overlay = Overlay.of(context, rootOverlay: true);
    Navigator.of(context).pop();
    if (applyNoteToAllCart && note.isNotEmpty) {
      DynamicToast.showOn(
        overlay,
        message: 'Note applied to all items in cart',
        kind: ToastKind.success,
        duration: const Duration(seconds: 2),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final basePrice = _selectedVariation?.price ?? widget.item.price;
    final unit = basePrice + _serverOptionExtra + _addonExtra;
    final total =
        _isWeighed ? unit.timesWeight(_weight ?? 0) : unit.times(_qty);
    final canAdd = !_isWeighed || (_weight != null && _weight! > 0);
    final cart = ref.watch(cartProvider);
    final existingItemLines = <CartLine>[
      for (final l in cart)
        if (l.item.id == widget.item.id) l,
    ];
    final totalExistingQty =
        existingItemLines.fold<int>(0, (s, l) => s + l.qty);
    final otherCartLines = <CartLine>[
      for (final l in cart)
        if (l.uid != _existingLineUid) l,
    ];
    final trimmedNote = _noteController.text.trim();

    return DraggableScrollableSheet(
      initialChildSize: 0.82,
      maxChildSize: 0.95,
      minChildSize: 0.5,
      expand: false,
      builder: (_, scroll) => AppSurface(
        borderRadius: const BorderRadius.vertical(top: AppRadii.xl),
        padding: EdgeInsets.zero,
        child: Column(
          children: [
            const SizedBox(height: 8),
            const SheetHandle(),
            const SizedBox(height: 12),
            Expanded(
              child: ListView(
                controller: scroll,
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
                children: [
                  Text(widget.item.section.toUpperCase(),
                      style: AppTypography.micro.copyWith(letterSpacing: 1.4)),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      _VegBadge(isVeg: widget.item.isVeg),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(widget.item.name,
                            style: AppTypography.displayMd),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _selectedVariation != null
                        ? formatRupeesCompact(_selectedVariation!.price)
                        : formatRupeesCompact(widget.item.price),
                    style: AppTypography.title,
                  ),
                  if (_existingLineUid == null &&
                      existingItemLines.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(
                        color: context.palette.terraSoft,
                        borderRadius: const BorderRadius.all(AppRadii.sm),
                        border: Border.all(color: context.palette.terraBorder),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.shopping_bag_outlined,
                              size: 16, color: context.palette.onTerraSoft),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              existingItemLines.length == 1
                                  ? '${existingItemLines.single.qty}× already in cart'
                                  : '$totalExistingQty× in cart (${existingItemLines.length} lines)',
                              style: AppTypography.caption.copyWith(
                                color: context.palette.onTerraSoft,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          if (existingItemLines.length == 1)
                            TextButton(
                              style: TextButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                                foregroundColor: context.palette.onTerraSoft,
                              ),
                              onPressed: () =>
                                  _switchToLine(existingItemLines.single),
                              child: const Text('Edit existing'),
                            )
                          else ...[
                            if (trimmedNote.isNotEmpty)
                              TextButton(
                                style: TextButton.styleFrom(
                                  visualDensity: VisualDensity.compact,
                                  foregroundColor: context.palette.onTerraSoft,
                                ),
                                onPressed: () {
                                  ref
                                      .read(cartProvider.notifier)
                                      .applyNoteToItem(
                                          widget.item.id, trimmedNote);
                                  final overlay = Overlay.of(context,
                                      rootOverlay: true);
                                  Navigator.of(context).pop();
                                  DynamicToast.showOn(
                                    overlay,
                                    message:
                                        'Note applied to all $totalExistingQty× ${widget.item.name}',
                                    kind: ToastKind.success,
                                    duration: const Duration(seconds: 2),
                                  );
                                },
                                child: Text('Note all $totalExistingQty×'),
                              ),
                            TextButton(
                              style: TextButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                                foregroundColor: context.palette.onTerraSoft,
                              ),
                              onPressed: () =>
                                  _pickLineToEdit(existingItemLines),
                              child: const Text('Pick line'),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 24),
                  if (_hasVariations) ...[
                    Text('SIZE / VARIANT',
                        style:
                            AppTypography.micro.copyWith(letterSpacing: 1.4)),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final variation in widget.item.variations)
                          GestureDetector(
                            onTap: () {
                              HapticFeedback.selectionClick();
                              setState(
                                  () => _selectedVariationId = variation.id);
                            },
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 180),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 14, vertical: 10),
                              decoration: BoxDecoration(
                                color: _selectedVariationId == variation.id
                                    ? context.palette.terraSoft
                                    : context.palette.surface,
                                borderRadius:
                                    const BorderRadius.all(AppRadii.sm),
                                border: Border.all(
                                  color: _selectedVariationId == variation.id
                                      ? AppColors.terra
                                      : context.palette.hairline,
                                  width: _selectedVariationId == variation.id
                                      ? 1.5
                                      : 1,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    variation.name,
                                    style: AppTypography.bodyMd.copyWith(
                                      fontWeight:
                                          _selectedVariationId == variation.id
                                              ? FontWeight.w600
                                              : FontWeight.w400,
                                      color:
                                          _selectedVariationId == variation.id
                                              ? context.palette.onTerraSoft
                                              : context.palette.ink,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    formatRupeesCompact(variation.price),
                                    style: AppTypography.caption.copyWith(
                                      color:
                                          _selectedVariationId == variation.id
                                              ? context.palette.onTerraSoft
                                              : context.palette.terraText,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    Divider(height: 1, color: context.palette.ink10),
                    const SizedBox(height: 20),
                  ],
                  if (_isWeighed) ...[
                    Text(
                      'WEIGHT (${widget.item.measureUnit})',
                      style: AppTypography.micro.copyWith(letterSpacing: 1.2),
                    ),
                    const SizedBox(height: 8),
                    AppInputBox(
                      child: TextField(
                        controller: _weightController,
                        cursorColor: context.palette.terraText,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        decoration: InputDecoration(
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          hintText: 'e.g. 0.5',
                          suffixText: widget.item.measureUnit,
                        ),
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                  ] else ...[
                    Row(
                      children: [
                        Text('QUANTITY',
                            style: AppTypography.micro
                                .copyWith(letterSpacing: 1.2)),
                        const Spacer(),
                        StepperButton(
                            icon: Icons.remove,
                            onTap: () {
                              if (_qty > 1) setState(() => _qty--);
                            }),
                        const SizedBox(width: 16),
                        ConstrainedBox(
                            constraints: const BoxConstraints(minWidth: 32),
                            child: Center(
                              child:
                                  Text('$_qty', style: AppTypography.headline),
                            )),
                        const SizedBox(width: 16),
                        StepperButton(
                            icon: Icons.add,
                            onTap: () => setState(() => _qty++)),
                      ],
                    ),
                  ],
                  const SizedBox(height: 20),
                  Divider(height: 1, color: context.palette.ink10),
                  const SizedBox(height: 20),
                  if (_hasAddonGroups) ...[
                    for (final group in widget.item.addonGroups) ...[
                      Text(
                        group.name.toUpperCase(),
                        style: AppTypography.micro.copyWith(letterSpacing: 1.4),
                      ),
                      const SizedBox(height: 12),
                      Column(
                        children: [
                          for (final choice in group.choices)
                            _OptionTile(
                              label: choice.name,
                              priceModifier: choice.price,
                              selected: (_addonSelections[group.id] ?? const {})
                                  .contains(choice.id),
                              multiSelect: group.selectionType == 'M',
                              onTap: () {
                                HapticFeedback.selectionClick();
                                setState(() {
                                  final current = _addonSelections.putIfAbsent(
                                      group.id, () => <String>{});
                                  if (group.selectionType == 'M') {
                                    if (current.contains(choice.id)) {
                                      current.remove(choice.id);
                                    } else if (current.length <
                                        group.maxSelect) {
                                      current.add(choice.id);
                                    }
                                  } else {
                                    current
                                      ..clear()
                                      ..add(choice.id);
                                  }
                                });
                              },
                            ),
                        ],
                      ),
                      const SizedBox(height: 20),
                    ],
                  ],
                  if (_hasServerOptions) ...[
                    for (final group in widget.item.optionGroups) ...[
                      Text(
                        group.name.toUpperCase(),
                        style: AppTypography.micro.copyWith(letterSpacing: 1.4),
                      ),
                      const SizedBox(height: 12),
                      Column(
                        children: [
                          for (final option in group.options)
                            _OptionTile(
                              label: option.name,
                              priceModifier: option.priceModifier,
                              selected:
                                  _singleSelections[group.id] == option.id ||
                                      _multiSelections.contains(option.id),
                              multiSelect: group.maxSelect > 1,
                              onTap: () {
                                HapticFeedback.selectionClick();
                                setState(() {
                                  if (group.maxSelect > 1) {
                                    if (_multiSelections.contains(option.id)) {
                                      _multiSelections.remove(option.id);
                                    } else {
                                      final selectedInGroup = group.options
                                          .where((o) =>
                                              _multiSelections.contains(o.id))
                                          .length;
                                      if (selectedInGroup < group.maxSelect) {
                                        _multiSelections.add(option.id);
                                      }
                                    }
                                  } else {
                                    _singleSelections[group.id] = option.id;
                                  }
                                });
                              },
                            ),
                        ],
                      ),
                      const SizedBox(height: 20),
                    ],
                  ],
                  Text('SPECIAL NOTE',
                      style: AppTypography.micro.copyWith(letterSpacing: 1.4)),
                  const SizedBox(height: 8),
                  NoteTagChips(
                    controller: _noteController,
                    tags: kItemNoteTags,
                    onChanged: () =>
                        setState(() => _note = _noteController.text),
                  ),
                  AppInputBox(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                    child: TextField(
                      controller: _noteController,
                      focusNode: _noteFocusNode,
                      cursorColor: context.palette.terraText,
                      decoration: const InputDecoration(
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        hintText: 'Allergies, prep notes…',
                      ),
                      onChanged: (v) => setState(() => _note = v),
                      maxLines: 2,
                    ),
                  ),
                  if (trimmedNote.isNotEmpty && otherCartLines.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      icon: const Icon(Icons.done_all, size: 16),
                      label: Text(
                        _existingLineUid != null
                            ? 'Save & apply note to all ${cart.length} cart items'
                            : existingItemLines.isNotEmpty
                                ? 'Apply note to all ${cart.length} existing cart items'
                                : 'Add & apply note to all cart items',
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: context.palette.terraText,
                        side: BorderSide(color: context.palette.terraBorder),
                      ),
                      onPressed: () {
                        if (_existingLineUid == null &&
                            existingItemLines.isNotEmpty) {
                          ref
                              .read(cartProvider.notifier)
                              .applyNoteToAll(trimmedNote);
                          final overlay =
                              Overlay.of(context, rootOverlay: true);
                          Navigator.of(context).pop();
                          DynamicToast.showOn(
                            overlay,
                            message: 'Note applied to all items in cart',
                            kind: ToastKind.success,
                            duration: const Duration(seconds: 2),
                          );
                          return;
                        }
                        if (!canAdd) return;
                        _submit(applyNoteToAllCart: true);
                      },
                    ),
                  ],
                  const SizedBox(height: 24),
                ],
              ),
            ),
            Padding(
              padding:
                  EdgeInsets.fromLTRB(16, 8, 16, 16 + context.sheetBottomInset),
              child: Row(
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('TOTAL', style: AppTypography.micro),
                      const SizedBox(height: 2),
                      Text(formatRupeesCompact(total),
                          style: AppTypography.headline),
                    ],
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: LiquidPrimaryButton(
                      label: _isWeighed && !canAdd
                          ? 'Enter Weight'
                          : (_existingLineUid != null
                              ? 'Update Item'
                              : 'Add to Order'),
                      fullWidth: true,
                      leadingIcon:
                          _existingLineUid != null ? Icons.check : Icons.add,
                      onPressed: !canAdd ? null : () => _submit(),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OptionTile extends StatelessWidget {
  final String label;
  final Money priceModifier;
  final bool selected;
  final bool multiSelect;
  final VoidCallback onTap;
  const _OptionTile({
    required this.label,
    required this.priceModifier,
    required this.selected,
    required this.multiSelect,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final showPrice = !priceModifier.isZero;
    final priceLabel = priceModifier.isPositive
        ? formatRupeesSigned(priceModifier)
        : priceModifier.isNegative
            ? formatRupeesSigned(priceModifier)
            : '';
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color:
                selected ? context.palette.terraSoft : context.palette.surface,
            borderRadius: const BorderRadius.all(AppRadii.sm),
            border: Border.all(
              color: selected ? AppColors.terra : context.palette.hairline,
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Row(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                width: 18,
                height: 18,
                decoration: BoxDecoration(
                  color: selected ? AppColors.terra : Colors.transparent,
                  shape: multiSelect ? BoxShape.rectangle : BoxShape.circle,
                  borderRadius: multiSelect ? BorderRadius.circular(4) : null,
                  border: Border.all(
                    color: selected ? AppColors.terra : context.palette.ink30,
                    width: 1.5,
                  ),
                ),
                child: selected
                    ? const Icon(Icons.check, size: 12, color: Colors.white)
                    : null,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(label,
                    style: AppTypography.bodyMd.copyWith(
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                      color: selected
                          ? context.palette.onTerraSoft
                          : context.palette.ink,
                    )),
              ),
              if (showPrice)
                Text(priceLabel,
                    style: AppTypography.caption.copyWith(
                      color: priceModifier.isPositive
                          ? (selected
                              ? context.palette.onTerraSoft
                              : context.palette.terraText)
                          : context.palette.successText,
                      fontWeight: FontWeight.w600,
                    )),
            ],
          ),
        ),
      ),
    );
  }
}

class _VegBadge extends StatelessWidget {
  final bool isVeg;
  const _VegBadge({required this.isVeg});
  @override
  Widget build(BuildContext context) {
    final color =
        isVeg ? context.palette.successText : context.palette.dangerText;
    return Container(
      width: 18,
      height: 18,
      decoration: BoxDecoration(
        border: Border.all(color: color, width: 1.5),
        borderRadius: BorderRadius.circular(3),
      ),
      child: Center(
        child: Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
      ),
    );
  }
}
