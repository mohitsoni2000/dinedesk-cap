import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/providers.dart';
import '../models/customer_field_rules.dart';
import '../theme/tokens.dart';
import '../utils/ack_message.dart';
import 'app_card.dart';
import 'app_input_box.dart';
import 'app_surface.dart';
import 'dynamic_toast.dart';
import 'liquid_chrome.dart';
import 'sheet_handle.dart';

class CustomerSheet {
  static Future<Map<String, dynamic>?> show(
    BuildContext context, {
    bool coGuestMode = false,
  }) {
    return showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.32),
      builder: (_) => _CustomerSheet(coGuestMode: coGuestMode),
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
  final bool coGuestMode;

  const _CustomerSheet({
    this.editCustomer,
    this.coGuestMode = false,
  });

  @override
  ConsumerState<_CustomerSheet> createState() => _CustomerSheetState();
}

class _CustomerSheetState extends ConsumerState<_CustomerSheet> {
  final TextEditingController _search = TextEditingController();
  final TextEditingController _quickPhone = TextEditingController();
  Timer? _debounce;
  List<Map<String, dynamic>> _results = [];
  bool _searching = false;
  bool _quickBusy = false;
  String? _quickError;
  bool _showCreate = false;

  // Core fields
  final TextEditingController _name = TextEditingController();
  final TextEditingController _phone = TextEditingController();
  final TextEditingController _email = TextEditingController();
  final TextEditingController _address = TextEditingController();
  final TextEditingController _city = TextEditingController();
  final TextEditingController _notes = TextEditingController();

  // GST fields
  final TextEditingController _companyName = TextEditingController();
  final TextEditingController _gstin = TextEditingController();
  final TextEditingController _state = TextEditingController();
  bool _addGstDetails = false;

  // Full profile / governance fields
  final TextEditingController _dob = TextEditingController();
  final TextEditingController _anniversary = TextEditingController();
  final TextEditingController _tags = TextEditingController();
  final TextEditingController _prefFood = TextEditingController();
  final TextEditingController _prefAllergies = TextEditingController();
  final TextEditingController _prefNotes = TextEditingController();
  final TextEditingController _idNumber = TextEditingController();
  final TextEditingController _nationality = TextEditingController();
  String? _idType;
  String? _gender;
  String? _acquisitionSource;
  String? _preferredChannel;
  String? _preferredLanguage;
  bool _whatsappOptOut = false;
  bool _marketingOptIn = false;
  bool _showProfile = false;

  // Referral lookup (create mode when loyalty is ON)
  final TextEditingController _referrerPhone = TextEditingController();
  String? _referredByCustomerId;
  String? _referredByLabel;
  bool _referrerBusy = false;

  bool _creating = false;
  String? _createError;
  Map<String, bool> _hadInitialValue = const <String, bool>{};

  bool get _isEditing => widget.editCustomer != null;

  void _onPhoneChanged() {
    if (!mounted) return;
    final hasPhone = _phone.text.trim().isNotEmpty;
    if (!hasPhone && _marketingOptIn) {
      setState(() => _marketingOptIn = false);
      return;
    }
    setState(() {});
  }

  Widget _buildClearableDropdown({
    required String? value,
    required String hint,
    required List<({String value, String label})> options,
    required ValueChanged<String?> onChanged,
  }) {
    final normalized = (value != null && value.isNotEmpty) ? value : null;
    final hasUnknown =
        normalized != null && !options.any((o) => o.value == normalized);
    return Row(
      children: [
        Expanded(
          child: AppInputBox(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: normalized,
                isExpanded: true,
                hint: Text(
                  hint,
                  style: AppTypography.bodyMd.copyWith(
                    color: context.palette.ink50,
                  ),
                ),
                items: [
                  for (final opt in options)
                    DropdownMenuItem(value: opt.value, child: Text(opt.label)),
                  if (hasUnknown)
                    DropdownMenuItem(value: normalized, child: Text(normalized)),
                ],
                onChanged: onChanged,
              ),
            ),
          ),
        ),
        if (normalized != null) ...[
          const SizedBox(width: 6),
          IconButton(
            tooltip: 'Clear $hint',
            icon: Icon(Icons.close, size: 18, color: context.palette.ink50),
            onPressed: () => onChanged(null),
          ),
        ],
      ],
    );
  }

  @override
  void initState() {
    super.initState();
    _phone.addListener(_onPhoneChanged);
    final customer = widget.editCustomer;
    if (customer == null) return;

    _showCreate = true;
    _name.text = customer['name']?.toString() ?? '';
    _phone.text = customer['phone']?.toString() ?? '';
    _email.text = customer['email']?.toString() ?? '';
    _address.text = customer['address']?.toString() ?? '';
    _city.text = customer['city']?.toString() ?? '';
    _notes.text = customer['notes']?.toString() ?? '';
    _companyName.text = customer['company_name']?.toString() ?? '';
    _gstin.text = customer['gstin']?.toString() ?? '';
    _state.text = customer['state']?.toString() ?? '';
    _dob.text = customer['dob']?.toString() ?? '';
    _anniversary.text = customer['anniversary']?.toString() ?? '';
    _tags.text = formatCustomerTagsForInput(customer['tags']);
    _idType = normalizeCustomerIdType(customer['id_type']);
    _gender = customer['gender']?.toString();
    _acquisitionSource = customer['acquisition_source']?.toString();
    _preferredChannel = customer['preferred_channel']?.toString();
    _preferredLanguage = customer['preferred_language']?.toString();
    _whatsappOptOut = customer['whatsapp_opt_out'] == 1 ||
        customer['whatsapp_opt_out'] == true;
    _marketingOptIn = false;
    _nationality.text = customer['nationality']?.toString() ?? '';
    _referredByCustomerId = customer['referred_by_customer_id']?.toString();

    final prefsRaw = customer['preferences'];
    if (prefsRaw is Map) {
      _prefFood.text = prefsRaw['food']?.toString() ?? '';
      _prefAllergies.text = prefsRaw['allergies']?.toString() ?? '';
      _prefNotes.text = prefsRaw['notes']?.toString() ?? '';
    } else if (prefsRaw is String && prefsRaw.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(prefsRaw);
        if (decoded is Map) {
          _prefFood.text = decoded['food']?.toString() ?? '';
          _prefAllergies.text = decoded['allergies']?.toString() ?? '';
          _prefNotes.text = decoded['notes']?.toString() ?? '';
        }
      } catch (_) {}
    }

    _hadInitialValue = <String, bool>{
      'phone': _phone.text.trim().isNotEmpty,
      'email': _email.text.trim().isNotEmpty,
      'address': _address.text.trim().isNotEmpty,
      'city': _city.text.trim().isNotEmpty,
      'notes': _notes.text.trim().isNotEmpty,
      'company_name': _companyName.text.trim().isNotEmpty,
      'gstin': _gstin.text.trim().isNotEmpty,
      'state': _state.text.trim().isNotEmpty,
      'dob': _dob.text.trim().isNotEmpty,
      'anniversary': _anniversary.text.trim().isNotEmpty,
      'tags': _tags.text.trim().isNotEmpty,
      'preferences': _prefFood.text.trim().isNotEmpty ||
          _prefAllergies.text.trim().isNotEmpty ||
          _prefNotes.text.trim().isNotEmpty,
      'id_type': _idType != null && _idType!.isNotEmpty,
      'gender': _gender != null && _gender!.isNotEmpty,
      'acquisition_source':
          _acquisitionSource != null && _acquisitionSource!.isNotEmpty,
      'preferred_channel':
          _preferredChannel != null && _preferredChannel!.isNotEmpty,
      'preferred_language':
          _preferredLanguage != null && _preferredLanguage!.isNotEmpty,
      'nationality': _nationality.text.trim().isNotEmpty,
    };

    _addGstDetails = _companyName.text.isNotEmpty ||
        _gstin.text.isNotEmpty ||
        _state.text.isNotEmpty;
    _showProfile = _dob.text.isNotEmpty ||
        _anniversary.text.isNotEmpty ||
        _tags.text.isNotEmpty ||
        (_gender != null && _gender!.isNotEmpty) ||
        (_acquisitionSource != null && _acquisitionSource!.isNotEmpty) ||
        (_preferredChannel != null && _preferredChannel!.isNotEmpty) ||
        (_preferredLanguage != null && _preferredLanguage!.isNotEmpty) ||
        _whatsappOptOut ||
        _prefFood.text.isNotEmpty ||
        _prefAllergies.text.isNotEmpty ||
        _prefNotes.text.isNotEmpty ||
        (_idType != null && _idType!.isNotEmpty) ||
        _nationality.text.isNotEmpty;
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    _quickPhone.dispose();
    _name.dispose();
    _phone.removeListener(_onPhoneChanged);
    _phone.dispose();
    _email.dispose();
    _address.dispose();
    _city.dispose();
    _notes.dispose();
    _companyName.dispose();
    _gstin.dispose();
    _state.dispose();
    _dob.dispose();
    _anniversary.dispose();
    _tags.dispose();
    _prefFood.dispose();
    _prefAllergies.dispose();
    _prefNotes.dispose();
    _idNumber.dispose();
    _nationality.dispose();
    _referrerPhone.dispose();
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

  Future<void> _quickAddByPhone() async {
    final digits = _quickPhone.text.replaceAll(RegExp(r'\D'), '');
    if (digits.length < 10) {
      setState(() => _quickError = 'Enter a valid 10-digit mobile number');
      return;
    }
    if (_quickBusy) return;
    setState(() {
      _quickBusy = true;
      _quickError = null;
    });
    final socket = ref.read(socketServiceProvider);
    try {
      final searchResp = await socket
          .emitAck('customer:search', {'query': digits},
              timeout: const Duration(seconds: 6));
      if (!mounted) return;
      if (searchResp['kind'] == 'error') {
        setState(() {
          _quickBusy = false;
          _quickError =
              searchResp['message']?.toString() ?? 'Could not search phone';
        });
        return;
      }
      final list = searchResp['customers'];
      final matches = list is List
          ? list.map((e) => Map<String, dynamic>.from(e as Map)).toList()
          : <Map<String, dynamic>>[];
      if (matches.length == 1) {
        _selectCustomer(matches.first);
        return;
      }
      if (matches.length > 1) {
        setState(() {
          _quickBusy = false;
          _results = matches;
          _search.text = digits;
          _quickError =
              '${matches.length} guests share $digits — tap the exact guest below.';
        });
        return;
      }

      final suffix = digits.substring(digits.length - 4);
      final createResp = await socket.emitAckIdempotent('customer:create', {
        'name': 'Guest $suffix',
        'phone': digits,
      });
      if (!mounted) return;
      if (createResp['kind'] == 'error') {
        // Non-phone mandatory field rules blocked quick-create; open full form prefilled.
        final msg = createResp['message']?.toString() ??
            'Fill required details to continue';
        final lowerMsg = msg.toLowerCase();
        setState(() {
          _quickBusy = false;
          _phone.text = digits;
          _name.text = 'Guest $suffix';
          _showCreate = true;
          _showProfile = true;
          if (lowerMsg.contains('company') ||
              lowerMsg.contains('gstin') ||
              lowerMsg.contains('state')) {
            _addGstDetails = true;
          }
          _createError = msg;
        });
        return;
      }
      final created = createResp['customer'] as Map?;
      Navigator.of(context).pop(created != null
          ? Map<String, dynamic>.from(created)
          : Map<String, dynamic>.from(createResp));
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _quickBusy = false;
        _quickError = e.toString();
      });
    }
  }

  Future<void> _lookupReferrer() async {
    final q = _referrerPhone.text.trim();
    if (q.isEmpty || _referrerBusy) return;
    setState(() => _referrerBusy = true);
    try {
      final resp = await ref
          .read(socketServiceProvider)
          .emitAck('customer:search', {'query': q});
      if (!mounted) return;
      final list = resp['customers'];
      final matches = list is List
          ? list.map((e) => Map<String, dynamic>.from(e as Map)).toList()
          : <Map<String, dynamic>>[];
      final editingId = widget.editCustomer?['id']?.toString();
      final match = matches
          .where((c) => c['id']?.toString() != editingId)
          .firstOrNull;
      setState(() {
        _referrerBusy = false;
        if (match != null) {
          _referredByCustomerId = match['id']?.toString();
          final phone = match['phone']?.toString() ?? '';
          _referredByLabel =
              '${match['name'] ?? 'Customer'}${phone.isNotEmpty ? ' ($phone)' : ''}';
        } else {
          _referredByCustomerId = null;
          _referredByLabel = 'No customer found';
        }
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _referrerBusy = false;
        _referredByCustomerId = null;
        _referredByLabel = 'Lookup failed';
      });
    }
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

  Map<String, dynamic> _collectPreferences() {
    return <String, dynamic>{
      if (_prefFood.text.trim().isNotEmpty) 'food': _prefFood.text.trim(),
      if (_prefAllergies.text.trim().isNotEmpty)
        'allergies': _prefAllergies.text.trim(),
      if (_prefNotes.text.trim().isNotEmpty) 'notes': _prefNotes.text.trim(),
    };
  }

  Map<String, dynamic> _collectValidationValues() {
    final prefs = _collectPreferences();
    return <String, dynamic>{
      'phone': _phone.text.trim(),
      'email': _email.text.trim(),
      'address': _address.text.trim(),
      'city': _city.text.trim(),
      'state': _state.text.trim(),
      'company_name': _companyName.text.trim(),
      'gstin': _gstin.text.trim(),
      'dob': _dob.text.trim(),
      'anniversary': _anniversary.text.trim(),
      'gender': _gender ?? '',
      'acquisition_source': _acquisitionSource ?? '',
      'preferred_channel': _preferredChannel ?? '',
      'preferred_language': _preferredLanguage ?? '',
      'id_type': _idType ?? '',
      'id_number': _idNumber.text.trim(),
      'nationality': _nationality.text.trim(),
      'notes': _notes.text.trim(),
      'tags': _tags.text.trim(),
      'preferences': prefs,
    };
  }

  void _submitCreateOrEdit({required bool editing}) {
    if (_creating) return;

    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _createError = 'Name is required');
      return;
    }

    final phoneText = _phone.text.trim();
    final phoneDigits = phoneText.replaceAll(RegExp(r'\D'), '');
    if (phoneText.isNotEmpty && phoneDigits.length < 10) {
      setState(() => _createError = 'A valid 10-digit mobile number is required');
      return;
    }

    final flags = ref.read(flagsProvider);
    final rules = ref.read(customerFieldRulesProvider);
    final role = ref.read(operatorProvider)?.role;
    final values = _collectValidationValues();

    final mandatoryErr = rules.validateMandatory(
      values,
      role: role,
      roleRulesEnabled: flags.customerRoleFieldRules,
      phoneFlagOn: flags.requireCustomerPhone,
      ignoreEmptyIdNumber: editing,
    );
    if (mandatoryErr != null) {
      final lowerErr = mandatoryErr.toLowerCase();
      setState(() {
        _showProfile = true;
        if (lowerErr.contains('company') ||
            lowerErr.contains('gstin') ||
            lowerErr.contains('state')) {
          _addGstDetails = true;
        }
        _createError = mandatoryErr;
      });
      return;
    }

    if (flags.customerSmartValidation) {
      final smartErr = CustomerFieldRules.validateSmartFormats(values);
      if (smartErr != null) {
        final lowerErr = smartErr.toLowerCase();
        setState(() {
          if (lowerErr.contains('gstin')) {
            _addGstDetails = true;
          }
          if (lowerErr.contains('birth') ||
              lowerErr.contains('anniversary') ||
              lowerErr.contains('aadhaar') ||
              lowerErr.contains('pan')) {
            _showProfile = true;
          }
          _createError = smartErr;
        });
        return;
      }
    }

    setState(() {
      _creating = true;
      _createError = null;
    });
    HapticFeedback.mediumImpact();

    final prefs = _collectPreferences();
    final cleanTags = formatCustomerTagsForInput(_tags.text);
    void putString(Map<String, dynamic> target, String key, String value) {
      final trimmed = value.trim();
      if (trimmed.isNotEmpty) {
        target[key] = trimmed;
      } else if (editing && _hadInitialValue[key] == true) {
        target[key] = '';
      }
    }

    void putNullable(Map<String, dynamic> target, String key, String? value) {
      final trimmed = value?.trim() ?? '';
      if (trimmed.isNotEmpty) {
        target[key] = trimmed;
      } else if (editing && _hadInitialValue[key] == true) {
        target[key] = null;
      }
    }

    final data = <String, dynamic>{
      if (editing) 'customer_id': widget.editCustomer?['id']?.toString(),
      'name': name,
    };
    putString(data, 'phone', _phone.text);
    putString(data, 'email', _email.text);
    putString(data, 'address', _address.text);
    putString(data, 'city', _city.text);
    putString(data, 'notes', _notes.text);
    putString(data, 'company_name', _addGstDetails ? _companyName.text : '');
    putString(data, 'gstin', _addGstDetails ? _gstin.text : '');
    putString(data, 'state', _addGstDetails ? _state.text : '');
    putNullable(data, 'dob', _dob.text);
    putNullable(data, 'anniversary', _anniversary.text);
    putNullable(data, 'gender', _gender);
    putNullable(data, 'acquisition_source', _acquisitionSource);
    putNullable(data, 'preferred_channel', _preferredChannel);
    putNullable(data, 'preferred_language', _preferredLanguage);
    putNullable(data, 'tags', cleanTags);
    if (_whatsappOptOut || (editing && widget.editCustomer?['whatsapp_opt_out'] == 1)) {
      data['whatsapp_opt_out'] = _whatsappOptOut;
    }
    if (_marketingOptIn && _phone.text.trim().isNotEmpty) {
      data['marketing_opt_in'] = true;
    }
    if (prefs.isNotEmpty) {
      data['preferences'] = prefs;
    } else if (editing && _hadInitialValue['preferences'] == true) {
      data['preferences'] = null;
    }
    putNullable(data, 'id_type', _idType);
    // Desk strips guest ID numbers on Crew reads; only send id_number when the
    // operator actually typed one so blanks never overwrite the stored ID.
    if (_idNumber.text.trim().isNotEmpty) {
      data['id_number'] = _idNumber.text.trim();
    }
    putNullable(data, 'nationality', _nationality.text);
    if (_referredByCustomerId != null && _referredByCustomerId!.isNotEmpty) {
      data['referred_by_customer_id'] = _referredByCustomerId;
    }

    final event = editing ? 'customer:update' : 'customer:create';
    final socket = ref.read(socketServiceProvider);
    unawaited(socket.emitAckIdempotent(event, data).then((response) {
      if (!mounted) return;
      if (response['kind'] == 'error') {
        setState(() {
          _creating = false;
          _createError = response['message']?.toString() ??
              (editing ? 'Update failed' : 'Creation failed');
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
      initialChildSize: 0.78,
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
            if (!_isEditing && !_showCreate)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.coGuestMode ? 'Add Table Guest' : 'Find Customer',
                      style: AppTypography.sheetTitle,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      widget.coGuestMode
                          ? 'Quick-add by phone or search existing guest'
                          : 'Search by name or phone',
                      style: AppTypography.caption,
                    ),
                    if (widget.coGuestMode) ...[
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: AppInputBox(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 14, vertical: 4),
                              child: TextField(
                                controller: _quickPhone,
                                cursorColor: context.palette.terraText,
                                keyboardType: TextInputType.phone,
                                textInputAction: TextInputAction.done,
                                onSubmitted: (_) => _quickAddByPhone(),
                                decoration: InputDecoration(
                                  border: InputBorder.none,
                                  enabledBorder: InputBorder.none,
                                  focusedBorder: InputBorder.none,
                                  hintText: 'Quick 10-digit mobile add...',
                                  icon: Icon(Icons.bolt_outlined,
                                      color: context.palette.terraText,
                                      size: 20),
                                  isDense: true,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          LiquidPrimaryButton(
                            label: _quickBusy ? '...' : 'Add',
                            onPressed: _quickBusy ? null : _quickAddByPhone,
                          ),
                        ],
                      ),
                      if (_quickError != null) ...[
                        const SizedBox(height: 6),
                        Text(
                          _quickError!,
                          style: AppTypography.caption
                              .copyWith(color: context.palette.dangerText),
                        ),
                      ],
                    ],
                    const SizedBox(height: 10),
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
                                : () =>
                                    _submitCreateOrEdit(editing: _isEditing),
                          ),
                        ),
                      ],
                    )
                  : LiquidSecondaryButton(
                      label: widget.coGuestMode
                          ? 'Create New Table Guest'
                          : 'Create New Customer',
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
              Text(
                widget.coGuestMode
                    ? 'Enter a 10-digit phone above or search guests'
                    : 'Search for a customer',
                style: AppTypography.caption,
              ),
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
    final flags = ref.watch(flagsProvider);
    final rules = ref.watch(customerFieldRulesProvider);
    final role = ref.watch(operatorProvider)?.role;
    final isAdmin = (role ?? '').toLowerCase() == 'admin';
    final roleRulesOn = flags.customerRoleFieldRules;
    final phoneFlagOn = flags.requireCustomerPhone;

    bool vis(String key) =>
        rules.isVisible(key, role: role, roleRulesEnabled: roleRulesOn);
    bool req(String key) => rules.isMandatory(key,
        role: role, roleRulesEnabled: roleRulesOn, phoneFlagOn: phoneFlagOn);
    String lbl(String key, String text) => req(key) ? '$text *' : text;

    final canShowFull = isAdmin ||
        flags.operatorFullCustomerDetails ||
        rules.hasAnyMandatoryIn(kCustomerProfileFieldKeys,
            role: role,
            roleRulesEnabled: roleRulesOn,
            phoneFlagOn: phoneFlagOn) ||
        rules.hasAnyMandatoryIn(kCustomerExtraFieldKeys,
            role: role,
            roleRulesEnabled: roleRulesOn,
            phoneFlagOn: phoneFlagOn);

    return ListView(
      controller: scroll,
      padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg, vertical: AppSpacing.md),
      children: [
        Text(
          _isEditing
              ? 'Edit Customer'
              : widget.coGuestMode
                  ? 'New Table Guest'
                  : 'New Customer',
          style: AppTypography.title,
        ),
        const SizedBox(height: 4),
        Text(
          _isEditing
              ? "Update this customer's details"
              : 'Fill in the details to create a customer',
          style: AppTypography.caption,
        ),
        const SizedBox(height: 16),
        _FormField(
          controller: _name,
          label: 'Name *',
          icon: Icons.person_outline,
        ),
        if (vis('phone')) ...[
          const SizedBox(height: 12),
          _FormField(
            controller: _phone,
            label: lbl('phone', 'Phone'),
            icon: Icons.phone_outlined,
            keyboardType: TextInputType.phone,
          ),
        ],
        if (vis('email')) ...[
          const SizedBox(height: 12),
          _FormField(
            controller: _email,
            label: lbl('email', 'Email'),
            icon: Icons.email_outlined,
            keyboardType: TextInputType.emailAddress,
          ),
        ],
        if (vis('address')) ...[
          const SizedBox(height: 12),
          _FormField(
            controller: _address,
            label: lbl('address', 'Address'),
            icon: Icons.location_on_outlined,
          ),
        ],
        if (vis('city')) ...[
          const SizedBox(height: 12),
          _FormField(
            controller: _city,
            label: lbl('city', 'City'),
            icon: Icons.location_city_outlined,
          ),
        ],
        if (vis('notes')) ...[
          const SizedBox(height: 12),
          _FormField(
            controller: _notes,
            label: lbl('notes', 'Notes'),
            icon: Icons.sticky_note_2_outlined,
            maxLines: 2,
          ),
        ],
        if (vis('company_name') || vis('gstin') || vis('state')) ...[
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
                      _addGstDetails ? AppColors.terra : context.palette.ink30,
                ),
                const SizedBox(width: 10),
                const Text('Add GST invoice details',
                    style: AppTypography.bodyMd),
              ],
            ),
          ),
          if (_addGstDetails) ...[
            if (vis('company_name')) ...[
              const SizedBox(height: 12),
              _FormField(
                controller: _companyName,
                label: lbl('company_name', 'Company name'),
                icon: Icons.business_outlined,
              ),
            ],
            if (vis('gstin')) ...[
              const SizedBox(height: 12),
              _FormField(
                controller: _gstin,
                label: lbl('gstin', 'GSTIN'),
                icon: Icons.badge_outlined,
                textCapitalization: TextCapitalization.characters,
              ),
            ],
            if (vis('state')) ...[
              const SizedBox(height: 12),
              _FormField(
                controller: _state,
                label: lbl('state', 'State'),
                icon: Icons.map_outlined,
              ),
            ],
          ],
        ],
        if (canShowFull) ...[
          const SizedBox(height: 16),
          GestureDetector(
            onTap: () {
              HapticFeedback.selectionClick();
              setState(() => _showProfile = !_showProfile);
            },
            behavior: HitTestBehavior.opaque,
            child: Row(
              children: [
                Icon(
                  _showProfile ? Icons.expand_less : Icons.expand_more,
                  size: 20,
                  color: context.palette.ink50,
                ),
                const SizedBox(width: 6),
                const Text('Guest profile & extra details',
                    style: AppTypography.bodyMd),
              ],
            ),
          ),
          if (_showProfile) ...[
            if (vis('dob')) ...[
              const SizedBox(height: 12),
              _FormField(
                controller: _dob,
                label: lbl('dob', 'Date of Birth (YYYY-MM-DD, or 1900-MM-DD)'),
                icon: Icons.cake_outlined,
                keyboardType: TextInputType.datetime,
              ),
            ],
            if (vis('anniversary')) ...[
              const SizedBox(height: 12),
              _FormField(
                controller: _anniversary,
                label: lbl('anniversary', 'Anniversary (YYYY-MM-DD, or 1900-MM-DD)'),
                icon: Icons.favorite_outline,
                keyboardType: TextInputType.datetime,
              ),
            ],
            if (vis('gender')) ...[
              const SizedBox(height: 12),
              _buildClearableDropdown(
                value: _gender,
                hint: lbl('gender', 'Gender'),
                options: kCustomerGenderOptions,
                onChanged: (v) => setState(() => _gender = v),
              ),
            ],
            if (vis('acquisition_source')) ...[
              const SizedBox(height: 12),
              _buildClearableDropdown(
                value: _acquisitionSource,
                hint: lbl('acquisition_source', 'How did they find us?'),
                options: kCustomerAcquisitionSourceOptions,
                onChanged: (v) => setState(() => _acquisitionSource = v),
              ),
            ],
            if (vis('preferred_channel')) ...[
              const SizedBox(height: 12),
              _buildClearableDropdown(
                value: _preferredChannel,
                hint: lbl('preferred_channel', 'Preferred channel'),
                options: kCustomerPreferredChannelOptions,
                onChanged: (v) => setState(() => _preferredChannel = v),
              ),
            ],
            if (vis('preferred_language')) ...[
              const SizedBox(height: 12),
              _buildClearableDropdown(
                value: _preferredLanguage,
                hint: lbl('preferred_language', 'Preferred language'),
                options: kCustomerPreferredLanguageOptions,
                onChanged: (v) => setState(() => _preferredLanguage = v),
              ),
            ],
            if (vis('marketing_opt_in')) ...[
              const SizedBox(height: 8),
              CheckboxListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                activeColor: context.palette.terraText,
                checkColor: context.palette.onTerraSoft,
                value: _marketingOptIn,
                onChanged: _phone.text.trim().isEmpty
                    ? null
                    : (v) => setState(() => _marketingOptIn = v == true),
                title: Text(
                  'Agrees to receive offers on WhatsApp',
                  style: AppTypography.bodyMd.copyWith(
                    color: _phone.text.trim().isEmpty
                        ? context.palette.ink30
                        : null,
                  ),
                ),
                controlAffinity: ListTileControlAffinity.leading,
              ),
            ],
            if (vis('whatsapp_opt_out')) ...[
              CheckboxListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                activeColor: context.palette.terraText,
                checkColor: context.palette.onTerraSoft,
                value: _whatsappOptOut,
                onChanged: (v) => setState(() => _whatsappOptOut = v == true),
                title: const Text(
                  'No WhatsApp messages (opted out)',
                  style: AppTypography.bodyMd,
                ),
                controlAffinity: ListTileControlAffinity.leading,
              ),
            ],
            if (vis('tags')) ...[
              const SizedBox(height: 12),
              _FormField(
                controller: _tags,
                label: lbl('tags', 'Tags (comma separated)'),
                icon: Icons.label_outline,
              ),
            ],
            if (vis('preferences')) ...[
              const SizedBox(height: 12),
              _FormField(
                controller: _prefFood,
                label: lbl('preferences', 'Food preference (veg/jain/etc)'),
                icon: Icons.restaurant_outlined,
              ),
              const SizedBox(height: 12),
              _FormField(
                controller: _prefAllergies,
                label: 'Allergies',
                icon: Icons.warning_amber_outlined,
              ),
              const SizedBox(height: 12),
              _FormField(
                controller: _prefNotes,
                label: 'Seating / other preferences',
                icon: Icons.chair_outlined,
              ),
            ],
            if (vis('id_type')) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: AppInputBox(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 2),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<String>(
                          value: (_idType != null && _idType!.isNotEmpty)
                              ? _idType
                              : null,
                          isExpanded: true,
                          hint: Text(lbl('id_type', 'ID type')),
                          items: [
                            for (final opt in kCustomerIdTypeOptions)
                              DropdownMenuItem(
                                value: opt.value,
                                child: Text(opt.label),
                              ),
                            if (_idType != null &&
                                _idType!.isNotEmpty &&
                                !kCustomerIdTypeOptions
                                    .any((o) => o.value == _idType))
                              DropdownMenuItem(
                                value: _idType,
                                child: Text(_idType!),
                              ),
                          ],
                          onChanged: (v) => setState(() => _idType = v),
                        ),
                      ),
                    ),
                  ),
                  if (_idType != null && _idType!.isNotEmpty) ...[
                    const SizedBox(width: 6),
                    IconButton(
                      tooltip: 'Clear ID type',
                      icon: Icon(Icons.close,
                          size: 18, color: context.palette.ink50),
                      onPressed: () => setState(() => _idType = null),
                    ),
                  ],
                ],
              ),
            ],
            if (vis('id_number')) ...[
              const SizedBox(height: 12),
              _FormField(
                controller: _idNumber,
                label: _isEditing
                    ? 'ID number (leave blank to keep existing)'
                    : lbl('id_number', 'ID number'),
                icon: Icons.credit_card_outlined,
                textCapitalization: TextCapitalization.characters,
              ),
            ],
            if (vis('nationality')) ...[
              const SizedBox(height: 12),
              _FormField(
                controller: _nationality,
                label: lbl('nationality', 'Nationality'),
                icon: Icons.public_outlined,
              ),
            ],
            if (flags.loyalty && !_isEditing && vis('referred_by_customer_id')) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _FormField(
                      controller: _referrerPhone,
                      label: 'Referred by (phone)',
                      icon: Icons.group_add_outlined,
                      keyboardType: TextInputType.phone,
                    ),
                  ),
                  const SizedBox(width: 8),
                  LiquidSecondaryButton(
                    label: _referrerBusy ? '...' : 'Find',
                    onPressed: _referrerBusy ? null : _lookupReferrer,
                  ),
                ],
              ),
              if (_referredByLabel != null) ...[
                const SizedBox(height: 4),
                Text(
                  _referredByLabel!,
                  style: AppTypography.caption.copyWith(
                    color: _referredByCustomerId != null
                        ? context.palette.successText
                        : context.palette.ink50,
                  ),
                ),
              ],
            ],
          ],
        ],
        if (_createError != null) ...[
          const SizedBox(height: 12),
          Text(
            _createError!,
            style: AppTypography.caption
                .copyWith(color: context.palette.dangerText),
          ),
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
