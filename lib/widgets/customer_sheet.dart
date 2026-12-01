import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/providers.dart';
import '../utils/ack_message.dart';
import '../theme/tokens.dart';
import 'app_card.dart';
import 'app_input_box.dart';
import 'app_surface.dart';
import 'dynamic_toast.dart';
import 'liquid_chrome.dart';
import 'sheet_handle.dart';

class CustomerSheet {
  static Future<Map<String, dynamic>?> show(BuildContext context) {
    return showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.32),
      builder: (_) => const _CustomerSheet(),
    );
  }

  static Future<Map<String, dynamic>?> showEdit(
    BuildContext context,
    Map<String, dynamic> customer,
  ) {
    return showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.32),
      builder: (_) => _CustomerSheet(editCustomer: customer),
    );
  }
}

class _CustomerSheet extends ConsumerStatefulWidget {
  final Map<String, dynamic>? editCustomer;

  const _CustomerSheet({this.editCustomer});
  @override
  ConsumerState<_CustomerSheet> createState() => _CustomerSheetState();
}

class _CustomerSheetState extends ConsumerState<_CustomerSheet> {
  final TextEditingController _search = TextEditingController();
  Timer? _debounce;
  List<Map<String, dynamic>> _results = [];
  bool _searching = false;
  bool _showCreate = false;

  final TextEditingController _name = TextEditingController();
  final TextEditingController _phone = TextEditingController();
  final TextEditingController _email = TextEditingController();
  final TextEditingController _address = TextEditingController();
  final TextEditingController _notes = TextEditingController();

  final TextEditingController _companyName = TextEditingController();
  final TextEditingController _gstin = TextEditingController();
  final TextEditingController _state = TextEditingController();
  bool _addGstDetails = false;

  bool _creating = false;
  String? _createError;

  bool get _isEditing => widget.editCustomer != null;

  @override
  void initState() {
    super.initState();
    final customer = widget.editCustomer;
    if (customer == null) return;

    _showCreate = true;
    _name.text = customer['name']?.toString() ?? '';
    _phone.text = customer['phone']?.toString() ?? '';
    _email.text = customer['email']?.toString() ?? '';
    _address.text = customer['address']?.toString() ?? '';
    _notes.text = customer['notes']?.toString() ?? '';
    _companyName.text = customer['company_name']?.toString() ?? '';
    _gstin.text = customer['gstin']?.toString() ?? '';
    _state.text = customer['state']?.toString() ?? '';
    _addGstDetails = _companyName.text.isNotEmpty ||
        _gstin.text.isNotEmpty ||
        _state.text.isNotEmpty;
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    _name.dispose();
    _phone.dispose();
    _email.dispose();
    _address.dispose();
    _notes.dispose();
    _companyName.dispose();
    _gstin.dispose();
    _state.dispose();
    super.dispose();
  }

  void _onSearchChanged(String query) {
    _debounce?.cancel();
    if (query.trim().isEmpty) {
      setState(() {
        _results = [];
        _searching = false;
      });
      return;
    }
    setState(() => _searching = true);
    _debounce = Timer(const Duration(milliseconds: 300), () {
      _performSearch(query.trim());
    });
  }

  void _performSearch(String query) {
    final socket = ref.read(socketServiceProvider);
    socket.emit('customer:search', {'query': query}, onAck: (response) {
      if (!mounted) return;
      if (_showCreate || _isEditing) {
        _searching = false;
        return;
      }
      // A failed search is not "no results": that would invite creating a
      // customer who already exists.
      if (response['kind'] == 'error') {
        setState(() => _searching = false);
        DynamicToast.show(context,
            message: ackFailureText(response,
                fallback: 'Customer search failed',
                noAnswer: 'No answer from the desk — search again'),
            kind: ToastKind.error);
        return;
      }
      final list = response['customers'];
      setState(() {
        _searching = false;
        _results = list is List
            ? list.map((e) => Map<String, dynamic>.from(e as Map)).toList()
            : [];
      });
    });
  }

  void _selectCustomer(Map<String, dynamic> customer) {
    HapticFeedback.mediumImpact();
    Navigator.of(context).pop(customer);
  }

  void _toggleCreateForm() {
    _debounce?.cancel();
    HapticFeedback.selectionClick();
    setState(() {
      _showCreate = !_showCreate;
      _searching = false;
      _createError = null;
    });
  }

  void _handleBack() {
    if (_creating) return;
    if (_isEditing) {
      Navigator.of(context).pop(null);
      return;
    }
    _toggleCreateForm();
  }

  void _submitCreate() {
    if (_creating) return;

    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() {
        _creating = false;
        _createError = 'Name is required';
      });
      return;
    }

    final phoneDigits = _phone.text.replaceAll(RegExp(r'\D'), '');
    if (_phone.text.trim().isEmpty || phoneDigits.length < 10) {
      setState(() {
        _creating = false;
        _createError = 'A valid 10-digit mobile number is required';
      });
      return;
    }

    setState(() {
      _creating = true;
      _createError = null;
    });
    HapticFeedback.mediumImpact();

    final data = <String, dynamic>{
      'name': name,
      if (_phone.text.trim().isNotEmpty) 'phone': _phone.text.trim(),
      if (_email.text.trim().isNotEmpty) 'email': _email.text.trim(),
      if (_address.text.trim().isNotEmpty) 'address': _address.text.trim(),
      if (_notes.text.trim().isNotEmpty) 'notes': _notes.text.trim(),
      if (_addGstDetails && _companyName.text.trim().isNotEmpty)
        'company_name': _companyName.text.trim(),
      if (_addGstDetails && _gstin.text.trim().isNotEmpty)
        'gstin': _gstin.text.trim(),
      if (_addGstDetails && _state.text.trim().isNotEmpty)
        'state': _state.text.trim(),
    };

    final socket = ref.read(socketServiceProvider);
    unawaited(socket.emitAckIdempotent('customer:create', data).then((response) {
      if (!mounted) return;
      if (response['kind'] == 'error') {
        setState(() {
          _creating = false;
          _createError = response['message']?.toString() ?? 'Creation failed';
        });
        return;
      }

      final customer = response['customer'] as Map?;
      if (customer != null) {
        Navigator.of(context).pop(Map<String, dynamic>.from(customer));
      } else {
        Navigator.of(context).pop(Map<String, dynamic>.from(response));
      }
    }).catchError((Object error) {
      if (!mounted) return;
      setState(() {
        _creating = false;
        _createError = error.toString();
      });
    }));
  }

  void _submitEdit() {
    if (_creating) return;

    final customerId = widget.editCustomer?['id']?.toString();
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() {
        _creating = false;
        _createError = 'Name is required';
      });
      return;
    }
    if (customerId == null || customerId.isEmpty) {
      setState(() {
        _creating = false;
        _createError = 'Missing customer id';
      });
      return;
    }

    final phoneText = _phone.text.trim();
    final phoneDigits = phoneText.replaceAll(RegExp(r'\D'), '');
    if (phoneText.isNotEmpty && phoneDigits.length < 10) {
      setState(() {
        _creating = false;
        _createError = 'A valid 10-digit mobile number is required';
      });
      return;
    }

    setState(() {
      _creating = true;
      _createError = null;
    });
    HapticFeedback.mediumImpact();

    final data = <String, dynamic>{
      'customer_id': customerId,
      'name': name,
      if (_phone.text.trim().isNotEmpty) 'phone': _phone.text.trim(),
      if (_email.text.trim().isNotEmpty) 'email': _email.text.trim(),
      if (_address.text.trim().isNotEmpty) 'address': _address.text.trim(),
      if (_notes.text.trim().isNotEmpty) 'notes': _notes.text.trim(),
      if (_addGstDetails && _companyName.text.trim().isNotEmpty)
        'company_name': _companyName.text.trim(),
      if (_addGstDetails && _gstin.text.trim().isNotEmpty)
        'gstin': _gstin.text.trim(),
      if (_addGstDetails && _state.text.trim().isNotEmpty)
        'state': _state.text.trim(),
    };

    final socket = ref.read(socketServiceProvider);
    unawaited(socket.emitAckIdempotent('customer:update', data).then((response) {
      if (!mounted) return;
      if (response['kind'] == 'error') {
        setState(() {
          _creating = false;
          _createError = response['message']?.toString() ?? 'Update failed';
        });
        return;
      }

      final customer = response['customer'] as Map?;
      if (customer != null) {
        Navigator.of(context).pop(Map<String, dynamic>.from(customer));
      } else {
        Navigator.of(context).pop(Map<String, dynamic>.from(response));
      }
    }).catchError((Object error) {
      if (!mounted) return;
      setState(() {
        _creating = false;
        _createError = error.toString();
      });
    }));
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.75,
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
            if (!_isEditing)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Find Customer',
                        style: AppTypography.sheetTitle),
                    const SizedBox(height: 4),
                    const Text('Search by name or phone',
                        style: AppTypography.caption),
                    const SizedBox(height: 12),
                    AppInputBox(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 4),
                      child: TextField(
                        controller: _search,
                        cursorColor: context.palette.terraText,
                        textInputAction: TextInputAction.search,
                        decoration: InputDecoration(
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          hintText: 'Name or phone number...',
                          icon: Icon(Icons.search,
                              color: context.palette.ink50, size: 20),
                          isDense: true,
                        ),
                        onChanged: _onSearchChanged,
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 12),
            Divider(height: 1, color: context.palette.hairline),
            Expanded(
              child: _showCreate
                  ? _buildCreateForm(scroll)
                  : _buildSearchResults(scroll),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.sm,
                AppSpacing.lg,
                AppSpacing.lg + context.sheetBottomInset,
              ),
              child: _showCreate
                  ? Row(
                      children: [
                        Expanded(
                          child: LiquidSecondaryButton(
                            label: _isEditing ? 'Cancel' : 'Back',
                            leadingIcon:
                                _isEditing ? Icons.close : Icons.arrow_back,
                            onPressed: _creating ? null : _handleBack,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: LiquidPrimaryButton(
                            label: _isEditing ? 'Save Changes' : 'Save',
                            fullWidth: true,
                            leadingIcon: Icons.check,
                            onPressed: _creating
                                ? null
                                : (_isEditing ? _submitEdit : _submitCreate),
                          ),
                        ),
                      ],
                    )
                  : LiquidSecondaryButton(
                      label: 'Create New Customer',
                      leadingIcon: Icons.person_add_outlined,
                      onPressed: _toggleCreateForm,
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSearchResults(ScrollController scroll) {
    if (_searching) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: SizedBox(
            width: 24,
            height: 24,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: AppColors.terra,
            ),
          ),
        ),
      );
    }

    if (_search.text.trim().isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.person_search_outlined,
                  color: context.palette.ink30, size: 40),
              const SizedBox(height: 12),
              const Text('Search for a customer', style: AppTypography.caption),
            ],
          ),
        ),
      );
    }

    if (_results.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.search_off, color: context.palette.ink30, size: 40),
              const SizedBox(height: 12),
              Text('No results for "${_search.text.trim()}"',
                  style: AppTypography.caption),
              const SizedBox(height: 4),
              const Text('Try a different search or create a new customer',
                  style: AppTypography.caption),
            ],
          ),
        ),
      );
    }

    return ListView.separated(
      controller: scroll,
      padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg, vertical: AppSpacing.sm),
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemCount: _results.length,
      itemBuilder: (_, i) {
        final c = _results[i];
        final name = c['name']?.toString() ?? 'Unknown';
        final phone = c['phone']?.toString() ?? '';
        final visits = c['visit_count'] ?? c['visits'] ?? 0;
        final creditRaw = c['credit_balance'] ?? c['credit'] ?? 0;
        final double credit = (creditRaw is num) ? creditRaw.toDouble() : 0.0;

        return AppCard(
          onTap: () => _selectCustomer(c),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: context.palette.terraSoft,
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: Text(
                    name.isNotEmpty ? name[0].toUpperCase() : '?',
                    style: AppTypography.title
                        .copyWith(color: context.palette.onTerraSoft),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name,
                        style: AppTypography.bodyMd
                            .copyWith(fontWeight: FontWeight.w600)),
                    if (phone.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(phone, style: AppTypography.caption),
                    ],
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text('$visits visits',
                      style: AppTypography.caption
                          .copyWith(fontWeight: FontWeight.w600)),
                  if (credit > 0) ...[
                    const SizedBox(height: 2),
                    Text('Credit: ${credit.toStringAsFixed(0)}',
                        style: AppTypography.caption
                            .copyWith(color: context.palette.successText)),
                  ],
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildCreateForm(ScrollController scroll) {
    return ListView(
      controller: scroll,
      padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg, vertical: AppSpacing.md),
      children: [
        Text(_isEditing ? 'Edit Customer' : 'New Customer',
            style: AppTypography.title),
        const SizedBox(height: 4),
        Text(
            _isEditing
                ? "Update this customer's details"
                : 'Fill in the details to create a customer',
            style: AppTypography.caption),
        const SizedBox(height: 16),
        _FormField(
            controller: _name, label: 'Name *', icon: Icons.person_outline),
        const SizedBox(height: 12),
        _FormField(
            controller: _phone,
            label: 'Phone',
            icon: Icons.phone_outlined,
            keyboardType: TextInputType.phone),
        const SizedBox(height: 12),
        _FormField(
            controller: _email,
            label: 'Email',
            icon: Icons.email_outlined,
            keyboardType: TextInputType.emailAddress),
        const SizedBox(height: 12),
        _FormField(
            controller: _address,
            label: 'Address',
            icon: Icons.location_on_outlined),
        const SizedBox(height: 12),
        _FormField(
            controller: _notes,
            label: 'Notes',
            icon: Icons.sticky_note_2_outlined,
            maxLines: 2),
        const SizedBox(height: 16),
        GestureDetector(
          onTap: () {
            HapticFeedback.selectionClick();
            setState(() => _addGstDetails = !_addGstDetails);
          },
          behavior: HitTestBehavior.opaque,
          child: Row(
            children: [
              Icon(
                  _addGstDetails
                      ? Icons.check_box
                      : Icons.check_box_outline_blank,
                  size: 20,
                  color:
                      _addGstDetails ? AppColors.terra : context.palette.ink30),
              const SizedBox(width: 10),
              const Text('Add GST invoice details',
                  style: AppTypography.bodyMd),
            ],
          ),
        ),
        if (_addGstDetails) ...[
          const SizedBox(height: 12),
          _FormField(
              controller: _companyName,
              label: 'Company name',
              icon: Icons.business_outlined),
          const SizedBox(height: 12),
          _FormField(
              controller: _gstin,
              label: 'GSTIN',
              icon: Icons.badge_outlined,
              textCapitalization: TextCapitalization.characters),
          const SizedBox(height: 12),
          _FormField(
              controller: _state, label: 'State', icon: Icons.map_outlined),
        ],
        if (_createError != null) ...[
          const SizedBox(height: 12),
          Text(_createError!,
              style: AppTypography.caption
                  .copyWith(color: context.palette.dangerText)),
        ],
        if (_creating) ...[
          const SizedBox(height: 16),
          const Center(
            child: SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          ),
        ],
      ],
    );
  }
}

class _FormField extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final IconData icon;
  final TextInputType keyboardType;
  final int maxLines;
  final TextCapitalization textCapitalization;

  const _FormField({
    required this.controller,
    required this.label,
    required this.icon,
    this.keyboardType = TextInputType.text,
    this.maxLines = 1,
    this.textCapitalization = TextCapitalization.none,
  });

  @override
  Widget build(BuildContext context) {
    return AppInputBox(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      child: TextField(
        controller: controller,
        cursorColor: context.palette.terraText,
        keyboardType: keyboardType,
        maxLines: maxLines,
        textCapitalization: textCapitalization,
        decoration: InputDecoration(
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          hintText: label,
          icon: Icon(icon, color: context.palette.ink50, size: 20),
          isDense: true,
        ),
      ),
    );
  }
}
