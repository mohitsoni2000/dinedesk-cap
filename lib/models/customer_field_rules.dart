import 'dart:convert';

const List<String> kCustomerMandatoryFieldKeys = <String>[
  'phone',
  'email',
  'address',
  'city',
  'state',
  'company_name',
  'gstin',
  'dob',
  'anniversary',
  'gender',
  'acquisition_source',
  'preferred_channel',
  'preferred_language',
  'id_type',
  'id_number',
  'nationality',
  'notes',
  'tags',
  'preferences',
];

const Map<String, String> kCustomerFieldLabels = <String, String>{
  'phone': 'Mobile Number',
  'email': 'Email',
  'address': 'Address',
  'city': 'City',
  'state': 'State',
  'company_name': 'Company Name',
  'gstin': 'GSTIN',
  'dob': 'Date of Birth',
  'anniversary': 'Anniversary',
  'gender': 'Gender',
  'acquisition_source': 'Acquisition Source',
  'preferred_channel': 'Preferred Channel',
  'preferred_language': 'Preferred Language',
  'id_type': 'ID Type',
  'id_number': 'ID Number',
  'nationality': 'Nationality',
  'notes': 'Notes',
  'tags': 'Tags',
  'preferences': 'Guest Preferences',
};

const List<String> kCustomerProfileFieldKeys = <String>[
  'tags',
  'gender',
  'acquisition_source',
  'preferred_channel',
  'preferred_language',
  'preferences',
  'id_type',
  'id_number',
  'nationality',
];

const List<({String value, String label})> kCustomerGenderOptions =
    <({String value, String label})>[
  (value: 'female', label: 'Female'),
  (value: 'male', label: 'Male'),
  (value: 'other', label: 'Other'),
  (value: 'undisclosed', label: 'Prefer not to say'),
];

const List<({String value, String label})> kCustomerAcquisitionSourceOptions =
    <({String value, String label})>[
  (value: 'walk_in', label: 'Walk-in'),
  (value: 'instagram', label: 'Instagram'),
  (value: 'google', label: 'Google / Maps'),
  (value: 'zomato', label: 'Zomato'),
  (value: 'swiggy', label: 'Swiggy'),
  (value: 'referral', label: 'Referral'),
  (value: 'qr', label: 'Bill / Table QR'),
  (value: 'whatsapp', label: 'WhatsApp'),
  (value: 'event', label: 'Event / Banquet'),
  (value: 'other', label: 'Other'),
];

const List<({String value, String label})> kCustomerPreferredChannelOptions =
    <({String value, String label})>[
  (value: 'whatsapp', label: 'WhatsApp'),
  (value: 'sms', label: 'SMS'),
  (value: 'call', label: 'Phone Call'),
  (value: 'email', label: 'Email'),
];

const List<({String value, String label})> kCustomerPreferredLanguageOptions =
    <({String value, String label})>[
  (value: 'en', label: 'English'),
  (value: 'hi', label: 'Hindi'),
  (value: 'pa', label: 'Punjabi'),
  (value: 'gu', label: 'Gujarati'),
  (value: 'mr', label: 'Marathi'),
  (value: 'ta', label: 'Tamil'),
  (value: 'te', label: 'Telugu'),
  (value: 'other', label: 'Other'),
];

/// Normalizes typed DOB/Anniversary inputs: accepts `YYYY-MM-DD` or year-less
/// `DD-MM` / `MM-DD`? To stay unambiguous, accepts `YYYY-MM-DD` or `1900-MM-DD`
/// and formats `1900-MM-DD` without the sentinel year for display.
String formatCustomerOccasionDate(String? raw) {
  if (raw == null || raw.trim().isEmpty) return '';
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(raw.trim());
  if (m == null) return raw.trim();
  const months = <String>[
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];
  final monthIdx = (int.tryParse(m.group(2)!) ?? 0) - 1;
  final day = int.tryParse(m.group(3)!) ?? 0;
  if (monthIdx < 0 || monthIdx >= 12 || day < 1 || day > 31) return raw.trim();
  return m.group(1) == '1900'
      ? '$day ${months[monthIdx]}'
      : '$day ${months[monthIdx]} ${m.group(1)}';
}

const List<String> kCustomerExtraFieldKeys = <String>[
  'city',
  'state',
  'email',
  'notes',
  'dob',
  'anniversary',
];

const List<({String value, String label})> kCustomerIdTypeOptions =
    <({String value, String label})>[
  (value: 'aadhaar', label: 'Aadhaar'),
  (value: 'pan', label: 'PAN'),
  (value: 'passport', label: 'Passport'),
  (value: 'driving_licence', label: 'Driving Licence'),
  (value: 'voter_id', label: 'Voter ID'),
  (value: 'other', label: 'Other'),
];

String? normalizeCustomerIdType(dynamic raw) {
  final s = raw?.toString().trim();
  if (s == null || s.isEmpty) return null;
  final lower = s.toLowerCase().replaceAll(RegExp(r'[\s-]+'), '_');
  if (lower == 'driving_license' || lower == 'dl') return 'driving_licence';
  if (lower == 'aadhar') return 'aadhaar';
  if (kCustomerIdTypeOptions.any((o) => o.value == lower)) return lower;
  return s;
}

String formatCustomerTagsForInput(dynamic raw) {
  if (raw == null) return '';
  Iterable<String> parts;
  if (raw is List) {
    parts = raw.expand((e) => (e?.toString() ?? '').split(','));
  } else {
    final s = raw.toString().trim();
    if (s.isEmpty) return '';
    try {
      final decoded = jsonDecode(s);
      if (decoded is List) {
        parts = decoded.expand((e) => (e?.toString() ?? '').split(','));
      } else {
        parts = s.split(',');
      }
    } catch (_) {
      parts = s.split(',');
    }
  }
  return parts.map((e) => e.trim()).where((e) => e.isNotEmpty).join(', ');
}

bool _hasNonEmptyTags(dynamic val) => formatCustomerTagsForInput(val).isNotEmpty;

String _todayIsoIst() {
  final ist = DateTime.now().toUtc().add(const Duration(hours: 5, minutes: 30));
  return '${ist.year.toString().padLeft(4, '0')}-${ist.month.toString().padLeft(2, '0')}-${ist.day.toString().padLeft(2, '0')}';
}

class RoleFieldOverride {
  final Map<String, bool> mandatory;
  final Map<String, bool> visible;

  const RoleFieldOverride({
    this.mandatory = const <String, bool>{},
    this.visible = const <String, bool>{},
  });

  factory RoleFieldOverride.fromMap(Map<dynamic, dynamic> map) {
    Map<String, bool> boolMap(dynamic raw) {
      if (raw is! Map) return const <String, bool>{};
      final out = <String, bool>{};
      for (final entry in raw.entries) {
        if (entry.value is bool) out[entry.key.toString()] = entry.value as bool;
      }
      return out;
    }

    return RoleFieldOverride(
      mandatory: boolMap(map['mandatory']),
      visible: boolMap(map['visible']),
    );
  }
}

class CustomerFieldRules {
  final Map<String, bool> mandatory;
  final bool operatorCanSetVip;
  final bool operatorCanSetDefaultDiscount;
  final bool operatorCanSetCreditLimit;
  final bool marketerCanSetVip;
  final bool marketerCanSetDefaultDiscount;
  final bool marketerCanSetCreditLimit;
  final bool marketerCanBulkTag;
  final bool marketerCanExportCsv;
  final Map<String, RoleFieldOverride> roleOverrides;
  final bool enforceOnCrew;

  const CustomerFieldRules({
    this.mandatory = const <String, bool>{},
    this.operatorCanSetVip = false,
    this.operatorCanSetDefaultDiscount = false,
    this.operatorCanSetCreditLimit = false,
    this.marketerCanSetVip = false,
    this.marketerCanSetDefaultDiscount = false,
    this.marketerCanSetCreditLimit = false,
    this.marketerCanBulkTag = true,
    this.marketerCanExportCsv = false,
    this.roleOverrides = const <String, RoleFieldOverride>{},
    this.enforceOnCrew = true,
  });

  factory CustomerFieldRules.fromMap(Map<dynamic, dynamic> map) {
    final mand = <String, bool>{};
    final rawMand = map['mandatory'];
    if (rawMand is Map) {
      for (final key in kCustomerMandatoryFieldKeys) {
        if (rawMand[key] is bool) mand[key] = rawMand[key] as bool;
      }
    }
    final overrides = <String, RoleFieldOverride>{};
    final rawRoles = map['role_overrides'];
    if (rawRoles is Map) {
      for (final entry in rawRoles.entries) {
        if (entry.value is Map) {
          overrides[entry.key.toString().toLowerCase()] =
              RoleFieldOverride.fromMap(entry.value as Map);
        }
      }
    }
    return CustomerFieldRules(
      mandatory: mand,
      operatorCanSetVip: map['operator_can_set_vip'] == true,
      operatorCanSetDefaultDiscount:
          map['operator_can_set_default_discount'] == true,
      operatorCanSetCreditLimit: map['operator_can_set_credit_limit'] == true,
      marketerCanSetVip: map['marketer_can_set_vip'] == true,
      marketerCanSetDefaultDiscount:
          map['marketer_can_set_default_discount'] == true,
      marketerCanSetCreditLimit: map['marketer_can_set_credit_limit'] == true,
      marketerCanBulkTag: map['marketer_can_bulk_tag'] != false,
      marketerCanExportCsv: map['marketer_can_export_csv'] == true,
      roleOverrides: overrides,
      enforceOnCrew: map['enforce_on_crew'] != false,
    );
  }

  bool isVisible(
    String key, {
    String? role,
    bool roleRulesEnabled = false,
  }) {
    final r = (role ?? '').toLowerCase();
    if (r == 'admin' || !roleRulesEnabled) return true;
    final ov = roleOverrides[r];
    if (ov != null && ov.visible[key] == false) return false;
    return true;
  }

  bool isMandatory(
    String key, {
    String? role,
    bool roleRulesEnabled = false,
    bool phoneFlagOn = false,
  }) {
    final r = (role ?? '').toLowerCase();
    final base = key == 'phone'
        ? (mandatory['phone'] == true || phoneFlagOn)
        : (mandatory[key] == true);
    if (r == 'admin') return base;
    if (roleRulesEnabled) {
      if (!enforceOnCrew && key != 'phone') return false;
      final ov = roleOverrides[r];
      if (ov != null) {
        if (ov.visible[key] == false) return false;
        if (ov.mandatory.containsKey(key)) return ov.mandatory[key]!;
      }
    }
    return base;
  }

  bool hasAnyMandatoryIn(
    List<String> keys, {
    String? role,
    bool roleRulesEnabled = false,
    bool phoneFlagOn = false,
  }) {
    return keys.any((k) => isMandatory(k,
        role: role,
        roleRulesEnabled: roleRulesEnabled,
        phoneFlagOn: phoneFlagOn));
  }

  String? validateMandatory(
    Map<String, dynamic> values, {
    String? role,
    bool roleRulesEnabled = false,
    bool phoneFlagOn = false,
    bool ignoreEmptyIdNumber = false,
  }) {
    final missing = <String>[];
    for (final key in kCustomerMandatoryFieldKeys) {
      if (!isMandatory(key,
          role: role,
          roleRulesEnabled: roleRulesEnabled,
          phoneFlagOn: phoneFlagOn)) {
        continue;
      }
      final val = values[key];
      if (key == 'phone') {
        final digits = (val?.toString() ?? '').replaceAll(RegExp(r'\D'), '');
        if (digits.length < 10) {
          return 'A valid 10-digit mobile number is required';
        }
        continue;
      }
      if (key == 'id_number' &&
          ignoreEmptyIdNumber &&
          (val == null || val.toString().trim().isEmpty)) {
        // Desk strips guest ID numbers from Crew payloads; an untouched blank
        // input on edit preserves whatever is already on file server-side.
        continue;
      }
      if (key == 'tags') {
        if (!_hasNonEmptyTags(val)) {
          missing.add(kCustomerFieldLabels[key] ?? key);
        }
        continue;
      }
      if (key == 'preferences') {
        final hasPref = val is Map &&
            val.values.any((v) => v != null && v.toString().trim().isNotEmpty);
        if (!hasPref) missing.add(kCustomerFieldLabels[key] ?? key);
        continue;
      }
      if (val == null || val.toString().trim().isEmpty) {
        missing.add(kCustomerFieldLabels[key] ?? key);
      }
    }
    if (missing.isNotEmpty) {
      return 'Required: ${missing.join(', ')}';
    }
    return null;
  }

  static String? validateSmartFormats(
    Map<String, dynamic> values, {
    String? todayIsoOverride,
  }) {
    final email = (values['email']?.toString() ?? '').trim();
    if (email.isNotEmpty &&
        !RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$').hasMatch(email)) {
      return 'Enter a valid email address';
    }
    final gstin = (values['gstin']?.toString() ?? '').trim().toUpperCase();
    if (gstin.isNotEmpty &&
        !RegExp(r'^[0-9]{2}[A-Z]{5}[0-9]{4}[A-Z][1-9A-Z]Z[0-9A-Z]$')
            .hasMatch(gstin)) {
      return 'Enter a valid 15-character GSTIN';
    }
    final todayIso = todayIsoOverride ?? _todayIsoIst();
    final dob = (values['dob']?.toString() ?? '').trim();
    if (RegExp(r'^\d{4}-\d{2}-\d{2}').hasMatch(dob) &&
        dob.substring(0, 10).compareTo(todayIso) > 0) {
      return 'Date of Birth cannot be in the future';
    }
    final anniv = (values['anniversary']?.toString() ?? '').trim();
    if (RegExp(r'^\d{4}-\d{2}-\d{2}').hasMatch(anniv) &&
        anniv.substring(0, 10).compareTo(todayIso) > 0) {
      return 'Anniversary cannot be in the future';
    }
    final idType = (values['id_type']?.toString() ?? '').trim().toLowerCase();
    final idNum =
        (values['id_number']?.toString() ?? '').replaceAll(RegExp(r'\s+'), '');
    if (idNum.isNotEmpty) {
      if (idType == 'aadhaar' && !RegExp(r'^\d{12}$').hasMatch(idNum)) {
        return 'Aadhaar number must be exactly 12 digits';
      }
      if (idType == 'pan' &&
          !RegExp(r'^[A-Z]{5}[0-9]{4}[A-Z]$').hasMatch(idNum.toUpperCase())) {
        return 'PAN must match format ABCDE1234F';
      }
    }
    return null;
  }
}

/// Parses a JSON preferences string or map into readable alert tags.
List<String> extractGuestPreferenceTags(dynamic raw) {
  if (raw == null) return const <String>[];
  Map<dynamic, dynamic>? decoded;
  if (raw is Map) {
    decoded = raw;
  } else if (raw is String && raw.trim().isNotEmpty) {
    try {
      final parsed = jsonDecode(raw);
      if (parsed is Map) decoded = parsed;
    } catch (_) {
      return const <String>[];
    }
  }
  if (decoded == null) return const <String>[];
  final out = <String>[];
  String? pick(String k) {
    final v = decoded![k]?.toString().trim();
    return (v != null && v.isNotEmpty) ? v : null;
  }

  final allergies = pick('allergies');
  if (allergies != null) out.add('Allergy: $allergies');
  final food = pick('food');
  if (food != null) out.add(food);
  final room = pick('room');
  if (room != null) out.add('Pref: $room');
  final notes = pick('notes');
  if (notes != null) out.add(notes);
  return out;
}

/// Returns true when `raw` (YYYY-MM-DD or DD/MM/YYYY) matches today in IST.
bool isSpecialDayTodayIst(String? raw) {
  if (raw == null || raw.trim().isEmpty) return false;
  final s = raw.trim();
  String? mmDd;
  final iso = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(s);
  if (iso != null) {
    mmDd = '${iso.group(2)}-${iso.group(3)}';
  } else {
    final dmy = RegExp(r'^(\d{2})/(\d{2})/\d{4}$').firstMatch(s);
    if (dmy != null) mmDd = '${dmy.group(2)}-${dmy.group(1)}';
  }
  if (mmDd == null) return false;
  final ist = DateTime.now().toUtc().add(const Duration(hours: 5, minutes: 30));
  final today =
      '${ist.month.toString().padLeft(2, '0')}-${ist.day.toString().padLeft(2, '0')}';
  return mmDd == today;
}
