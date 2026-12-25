import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/entry_ticket.dart';
import '../models/customer_field_rules.dart';
import '../models/feature_flags.dart';
import '../models/kot_print_config.dart';
import '../models/pay_mode.dart';
import '../models/qsr_config.dart';
import '../models/server_models.dart';
import '../models/room_arrival_hold.dart';
import '../models/token.dart';
import '../models/wire.dart';
import '../services/connection_bootstrap.dart';
import '../services/connection_supervisor.dart';
import '../services/customer_link_service.dart';
import '../services/link_monitor.dart';
import '../services/offline_snapshot.dart';
import '../services/socket_service.dart';
import '../services/sync_service.dart';
import '../services/wifi_binding.dart';
import 'money.dart';

enum TableState { mine, other, dirty, reserved, free }

enum OrderStatus { sent, modified, cancelled, paid }

enum SyncStatus { synced, pending, failed }

class RestaurantTable {
  static const _absent = Object();

  final String id;
  final String serverId;
  final int seats;
  final String floor;
  final TableState state;

  final List<String> joinedOperatorIds;

  final List<String> joinedOperatorNames;
  final int? coverCount;
  final Money? bill;
  final String? note;
  final String? activeOrderId;
  final int activeBillCount;
  final int orderItemCount;
  final int oldestKotMinutes;
  final int kotCount;
  final DateTime? occupiedSince;
  const RestaurantTable({
    required this.id,
    required this.serverId,
    required this.seats,
    required this.floor,
    required this.state,
    this.joinedOperatorIds = const [],
    this.joinedOperatorNames = const [],
    this.coverCount,
    this.bill,
    this.note,
    this.activeOrderId,
    this.activeBillCount = 0,
    this.orderItemCount = 0,
    this.oldestKotMinutes = 0,
    this.kotCount = 0,
    this.occupiedSince,
  });

  RestaurantTable copyWith({
    String? id,
    String? serverId,
    int? seats,
    String? floor,
    TableState? state,
    List<String>? joinedOperatorIds,
    List<String>? joinedOperatorNames,
    Object? coverCount = _absent,
    Object? bill = _absent,
    Object? note = _absent,
    Object? activeOrderId = _absent,
    int? activeBillCount,
    int? orderItemCount,
    int? oldestKotMinutes,
    int? kotCount,
    Object? occupiedSince = _absent,
  }) =>
      RestaurantTable(
        id: id ?? this.id,
        serverId: serverId ?? this.serverId,
        seats: seats ?? this.seats,
        floor: floor ?? this.floor,
        state: state ?? this.state,
        joinedOperatorIds: joinedOperatorIds ?? this.joinedOperatorIds,
        joinedOperatorNames: joinedOperatorNames ?? this.joinedOperatorNames,
        coverCount:
            coverCount == _absent ? this.coverCount : coverCount as int?,
        bill: bill == _absent ? this.bill : bill as Money?,
        note: note == _absent ? this.note : note as String?,
        activeOrderId: activeOrderId == _absent
            ? this.activeOrderId
            : activeOrderId as String?,
        activeBillCount: activeBillCount ?? this.activeBillCount,
        orderItemCount: orderItemCount ?? this.orderItemCount,
        oldestKotMinutes: oldestKotMinutes ?? this.oldestKotMinutes,
        kotCount: kotCount ?? this.kotCount,
        occupiedSince: occupiedSince == _absent
            ? this.occupiedSince
            : occupiedSince as DateTime?,
      );
}

enum RoomState { mine, occupied, free, dirty, cleaning, inspect, blocked }

class RestaurantRoom {
  static const _absent = Object();

  final String id;
  final String serverId;
  final int capacity;
  final RoomState state;
  final String? guestName;
  final String? activeOrderId;
  final int activeBillCount;
  final int orderItemCount;
  final Money? bill;
  final RoomArrivalHold? arrivalHold;
  const RestaurantRoom({
    required this.id,
    required this.serverId,
    required this.capacity,
    required this.state,
    this.guestName,
    this.activeOrderId,
    this.activeBillCount = 0,
    this.orderItemCount = 0,
    this.bill,
    this.arrivalHold,
  });

  RoomArrivalHold? activeHold(String istToday) {
    final hold = arrivalHold;
    return hold != null && hold.holdsNight(istToday) ? hold : null;
  }

  RestaurantRoom copyWith({
    String? id,
    String? serverId,
    int? capacity,
    RoomState? state,
    Object? guestName = _absent,
    Object? activeOrderId = _absent,
    int? activeBillCount,
    int? orderItemCount,
    Object? bill = _absent,
    Object? arrivalHold = _absent,
  }) =>
      RestaurantRoom(
        id: id ?? this.id,
        serverId: serverId ?? this.serverId,
        capacity: capacity ?? this.capacity,
        state: state ?? this.state,
        guestName: guestName == _absent ? this.guestName : guestName as String?,
        activeOrderId: activeOrderId == _absent
            ? this.activeOrderId
            : activeOrderId as String?,
        activeBillCount: activeBillCount ?? this.activeBillCount,
        orderItemCount: orderItemCount ?? this.orderItemCount,
        bill: bill == _absent ? this.bill : bill as Money?,
        arrivalHold: arrivalHold == _absent
            ? this.arrivalHold
            : arrivalHold as RoomArrivalHold?,
      );
}

class Offer {
  final String id;
  final String name;
  final String ruleType;
  final String? couponCode;
  final bool autoApply;
  const Offer({
    required this.id,
    required this.name,
    required this.ruleType,
    this.couponCode,
    this.autoApply = false,
  });
}

class MenuOption {
  final String id;
  final String groupId;
  final String name;
  final Money priceModifier;
  const MenuOption({
    required this.id,
    required this.groupId,
    required this.name,
    this.priceModifier = Money.zero,
  });
}

class MenuOptionGroup {
  final String id;
  final String itemId;
  final String name;
  final bool isRequired;
  final int minSelect;
  final int maxSelect;
  final List<MenuOption> options;
  const MenuOptionGroup({
    required this.id,
    required this.itemId,
    required this.name,
    this.isRequired = false,
    this.minSelect = 0,
    this.maxSelect = 1,
    this.options = const [],
  });
}

class AddonChoice {
  final String id;
  final String groupId;
  final String name;
  final Money price;
  const AddonChoice({
    required this.id,
    required this.groupId,
    required this.name,
    required this.price,
  });
}

class AddonGroup {
  final String id;
  final String itemId;
  final String name;
  final String selectionType;
  final int minSelect;
  final int maxSelect;
  final List<AddonChoice> choices;
  const AddonGroup({
    required this.id,
    required this.itemId,
    required this.name,
    this.selectionType = 'S',
    this.minSelect = 0,
    this.maxSelect = 1,
    this.choices = const [],
  });
}

class SelectedAddonChoice {
  final String choiceId;
  final String name;
  final Money price;
  const SelectedAddonChoice({
    required this.choiceId,
    required this.name,
    required this.price,
  });

  Map<String, dynamic> toJson() => <String, dynamic>{
        'choice_id': choiceId,
        'name': name,
        'price': price.toWire(),
      };
}

class SelectedAddonGroup {
  final String groupId;
  final String groupName;
  final List<SelectedAddonChoice> choices;
  const SelectedAddonGroup({
    required this.groupId,
    required this.groupName,
    required this.choices,
  });

  Money get extraPrice => choices.map((c) => c.price).sumMoney();

  Map<String, dynamic> toJson() => <String, dynamic>{
        'group_id': groupId,
        'group_name': groupName,
        'choices': choices.map((c) => c.toJson()).toList(),
      };
}

class MenuItemVariation {
  final String id;
  final String name;
  final Money price;

  const MenuItemVariation({
    required this.id,
    required this.name,
    required this.price,
  });
}

class MenuItem {
  final String id;
  final String name;
  final String section;
  final String kitchenSection;
  final Money price;
  final bool isVeg;
  final bool available;
  final String? note;

  final String? measureUnit;
  final int sortOrder;
  final List<MenuOptionGroup> optionGroups;
  final List<MenuItemVariation> variations;
  final List<AddonGroup> addonGroups;
  const MenuItem({
    required this.id,
    required this.name,
    required this.section,
    required this.kitchenSection,
    required this.price,
    required this.isVeg,
    this.available = true,
    this.note,
    this.measureUnit,
    this.sortOrder = 0,
    this.optionGroups = const [],
    this.variations = const [],
    this.addonGroups = const [],
  });

  bool get isWeighed => measureUnit != null && measureUnit!.isNotEmpty;
}

class MenuCategory {
  final String name;
  final int sortOrder;
  const MenuCategory({required this.name, required this.sortOrder});
}

final menuCategoriesProvider = StateProvider<List<MenuCategory>>((_) => []);

final floorNamesProvider = StateProvider<List<String>>((_) => []);

class SelectedOption {
  final String groupName;
  final String optionName;
  final Money priceModifier;
  const SelectedOption({
    required this.groupName,
    required this.optionName,
    this.priceModifier = Money.zero,
  });

  Map<String, dynamic> toJson() => <String, dynamic>{
        'group_name': groupName,
        'option_name': optionName,
        'price_modifier': priceModifier.toWire(),
      };
}

class CartLine {
  static int _nextUid = 0;

  final int uid;
  final MenuItem item;
  final int qty;
  final List<String> mods;
  final List<SelectedOption> selectedOptions;
  final List<SelectedAddonGroup> selectedAddons;
  final Money modsExtra;
  final String itemNote;
  final String? variationId;
  final String? variationName;

  final double? weight;
  final SyncStatus syncStatus;

  CartLine({
    required this.item,
    required this.qty,
    this.mods = const [],
    this.selectedOptions = const [],
    this.selectedAddons = const [],
    this.modsExtra = Money.zero,
    this.itemNote = '',
    this.variationId,
    this.variationName,
    this.weight,
    this.syncStatus = SyncStatus.synced,
  }) : uid = _nextUid++;

  CartLine._clone({
    required this.uid,
    required this.item,
    required this.qty,
    required this.mods,
    required this.selectedOptions,
    required this.selectedAddons,
    required this.modsExtra,
    required this.itemNote,
    this.variationId,
    this.variationName,
    this.weight,
    this.syncStatus = SyncStatus.synced,
  });

  Money get addonsExtra => selectedAddons.map((g) => g.extraPrice).sumMoney();

  Money get unitPrice => item.price + modsExtra + addonsExtra;

  Money get lineTotal => item.isWeighed
      ? unitPrice.timesWeight(weight ?? 0)
      : unitPrice.times(qty);

  bool get isPlain =>
      variationId == null &&
      mods.isEmpty &&
      selectedOptions.isEmpty &&
      selectedAddons.isEmpty &&
      itemNote.trim().isEmpty &&
      !item.isWeighed;

  String get configKey {
    if (item.isWeighed) return 'uid:$uid';
    final optionIds = selectedOptions
        .map((o) => '${o.groupName}=${o.optionName}')
        .toList()
      ..sort();
    final addonIds = <String>[
      for (final group in selectedAddons)
        for (final choice in group.choices) choice.choiceId,
    ]..sort();
    final modList = <String>[...mods]..sort();
    return <String>[
      item.id,
      variationId ?? '-',
      modList.join(','),
      optionIds.join(','),
      addonIds.join(','),
      itemNote.trim(),
    ].join('|');
  }

  CartLine copyWith({
    int? qty,
    List<String>? mods,
    List<SelectedOption>? selectedOptions,
    List<SelectedAddonGroup>? selectedAddons,
    Money? modsExtra,
    String? itemNote,
    String? variationId,
    String? variationName,
    double? weight,
    SyncStatus? syncStatus,
  }) =>
      CartLine._clone(
        uid: uid,
        item: item,
        qty: qty ?? this.qty,
        mods: mods ?? this.mods,
        selectedOptions: selectedOptions ?? this.selectedOptions,
        selectedAddons: selectedAddons ?? this.selectedAddons,
        modsExtra: modsExtra ?? this.modsExtra,
        itemNote: itemNote ?? this.itemNote,
        variationId: variationId ?? this.variationId,
        variationName: variationName ?? this.variationName,
        weight: weight ?? this.weight,
        syncStatus: syncStatus ?? this.syncStatus,
      );
}

class Operator {
  final String name;
  final String role;
  final String shift;

  final String id;

  final String? employeeId;

  const Operator({
    required this.name,
    required this.role,
    required this.shift,
    required this.id,
    this.employeeId,
  });
}

class RestaurantInfo {
  final String name;
  final String address;
  final String adminDeviceLabel;
  final String adminIp;
  const RestaurantInfo({
    required this.name,
    required this.address,
    required this.adminDeviceLabel,
    required this.adminIp,
  });
}

class ConnectionStatus {
  final bool online;
  final String label;
  const ConnectionStatus({
    required this.online,
    required this.label,
  });
}

class OperatorStats {
  final int ordersToday;
  final int tablesServed;
  final int itemsSold;
  const OperatorStats({
    required this.ordersToday,
    required this.tablesServed,
    required this.itemsSold,
  });
}

class HistoryOrder {
  static const _absent = Object();

  final String id;
  final String orderId;
  final String tableId;
  final String time;

  final String date;
  final int itemCount;
  final Money total;
  final OrderStatus status;
  final List<HistoryOrderLine> lines;
  final String? notes;
  final String? createdBy;
  final String? customerId;
  final String? customerName;
  final String? customerDob;
  final String? customerAnniversary;
  final String? customerPreferences;

  /// A counter order's token (`T-07`); null for table and room orders.
  final String? tokenLabel;
  final TokenStatus? tokenStatus;
  final FulfillmentType? fulfillmentType;
  final String? orderType;
  final int? personsCount;
  final List<ServerOrderCoGuest> coGuests;
  const HistoryOrder({
    required this.id,
    required this.orderId,
    required this.tableId,
    required this.time,
    required this.date,
    required this.itemCount,
    required this.total,
    required this.status,
    required this.lines,
    this.notes,
    this.createdBy,
    this.customerId,
    this.customerName,
    this.customerDob,
    this.customerAnniversary,
    this.customerPreferences,
    this.tokenLabel,
    this.tokenStatus,
    this.fulfillmentType,
    this.orderType,
    this.personsCount,
    this.coGuests = const <ServerOrderCoGuest>[],
  });

  HistoryOrder copyWith({
    OrderStatus? status,
    Object? customerId = _absent,
    Object? customerName = _absent,
    Object? customerDob = _absent,
    Object? customerAnniversary = _absent,
    Object? customerPreferences = _absent,
    Object? personsCount = _absent,
    List<ServerOrderCoGuest>? coGuests,
  }) =>
      HistoryOrder(
        id: id,
        orderId: orderId,
        tableId: tableId,
        time: time,
        date: date,
        itemCount: itemCount,
        total: total,
        status: status ?? this.status,
        lines: lines,
        notes: notes,
        createdBy: createdBy,
        customerId:
            customerId == _absent ? this.customerId : customerId as String?,
        customerName: customerName == _absent
            ? this.customerName
            : customerName as String?,
        customerDob:
            customerDob == _absent ? this.customerDob : customerDob as String?,
        customerAnniversary: customerAnniversary == _absent
            ? this.customerAnniversary
            : customerAnniversary as String?,
        customerPreferences: customerPreferences == _absent
            ? this.customerPreferences
            : customerPreferences as String?,
        tokenLabel: tokenLabel,
        tokenStatus: tokenStatus,
        fulfillmentType: fulfillmentType,
        orderType: orderType,
        personsCount:
            personsCount == _absent ? this.personsCount : personsCount as int?,
        coGuests: coGuests ?? this.coGuests,
      );
}

class HistoryOrderLine {
  final String orderItemId;
  final String itemId;
  final String name;
  final int qty;
  final Money price;
  final List<String> mods;
  final String kitchenSection;
  final String? variationId;
  final String? variationName;

  final String? kotNumber;

  const HistoryOrderLine({
    required this.orderItemId,
    required this.itemId,
    required this.name,
    required this.qty,
    required this.price,
    this.mods = const [],
    required this.kitchenSection,
    this.variationId,
    this.variationName,
    this.kotNumber,
  });
}

class ActiveOperator {
  final String name;
  final String role;
  const ActiveOperator({required this.name, required this.role});
}

final tablesProvider = StateProvider<List<RestaurantTable>>((_) => []);
final roomsProvider = StateProvider<List<RestaurantRoom>>((_) => []);

final isFloorDataStaleProvider = StateProvider<bool>((_) => false);
final offersProvider = StateProvider<List<Offer>>((_) => []);
final menuProvider = StateProvider<List<MenuItem>>((_) => []);
final menuLoadingProvider = StateProvider<bool>((_) => false);

final startupPermissionsCompleteProvider = StateProvider<bool>((_) => false);

final fastAddPinnedProvider = StateProvider<List<MenuItem>>((_) => []);
final fastAddAutoProvider = StateProvider<List<MenuItem>>((_) => []);

final selectedTableIdProvider = StateProvider<String?>((_) => null);

final orderNotesProvider = StateProvider<String>((_) => '');

final recentItemsProvider =
    StateNotifierProvider<RecentItemsNotifier, List<MenuItem>>(
  (_) => RecentItemsNotifier(),
);

class RecentItemsNotifier extends StateNotifier<List<MenuItem>> {
  static const _maxRecent = 8;
  RecentItemsNotifier() : super(const []);

  void track(MenuItem item) {
    final updated = [item, ...state.where((m) => m.id != item.id)];
    state =
        updated.length > _maxRecent ? updated.sublist(0, _maxRecent) : updated;
  }
}

/// Combines an existing line note with an added note without repeating a
/// segment that is already present.
String mergeCartNote(String existing, String addition) {
  final base = existing.trim();
  final extra = addition.trim();
  if (extra.isEmpty) return base;
  if (base.isEmpty) return extra;
  final parts =
      base.split(',').map((s) => s.trim()).where((s) => s.isNotEmpty).toList();
  for (final part
      in extra.split(',').map((s) => s.trim()).where((s) => s.isNotEmpty)) {
    if (!parts.contains(part)) parts.add(part);
  }
  return parts.join(', ');
}

final cartProvider = StateNotifierProvider<CartNotifier, List<CartLine>>(
  (_) => CartNotifier(),
);

class CartNotifier extends StateNotifier<List<CartLine>> {
  CartNotifier() : super(const <CartLine>[]);

  void addSimple(MenuItem item) {
    assert(
      !item.isWeighed,
      'Weighed items must go through addCustom() with a weight — '
      'route them via ItemDetailSheet.',
    );
    if (item.isWeighed) return;
    _upsert(CartLine(item: item, qty: 1));
  }

  void addCustom({
    required MenuItem item,
    required int qty,
    required List<String> mods,
    required Money modsExtra,
    required String itemNote,
    List<SelectedOption> selectedOptions = const <SelectedOption>[],
    List<SelectedAddonGroup> selectedAddons = const <SelectedAddonGroup>[],
    String? variationId,
    String? variationName,
    double? weight,
  }) {
    if (qty <= 0) return;
    if (item.isWeighed && (weight == null || weight <= 0)) return;

    _upsert(CartLine(
      item: item,
      qty: qty,
      mods: mods,
      selectedOptions: selectedOptions,
      selectedAddons: selectedAddons,
      modsExtra: modsExtra,
      itemNote: itemNote,
      variationId: variationId,
      variationName: variationName,
      weight: weight,
    ));
  }

  /// Replaces the cart line with [uid] in place (preserving cart order), or
  /// adds a new line if [uid] is no longer present.
  void updateCustomByUid(
    int uid, {
    required MenuItem item,
    required int qty,
    required List<String> mods,
    required Money modsExtra,
    required String itemNote,
    List<SelectedOption> selectedOptions = const <SelectedOption>[],
    List<SelectedAddonGroup> selectedAddons = const <SelectedAddonGroup>[],
    String? variationId,
    String? variationName,
    double? weight,
  }) {
    final index = _indexOfUid(uid);
    if (index < 0) {
      addCustom(
        item: item,
        qty: qty,
        mods: mods,
        modsExtra: modsExtra,
        itemNote: itemNote,
        selectedOptions: selectedOptions,
        selectedAddons: selectedAddons,
        variationId: variationId,
        variationName: variationName,
        weight: weight,
      );
      return;
    }
    if (qty <= 0) {
      removeAt(index);
      return;
    }
    if (item.isWeighed && (weight == null || weight <= 0)) return;

    final next = <CartLine>[...state];
    next[index] = CartLine._clone(
      uid: uid,
      item: item,
      qty: qty,
      mods: mods,
      selectedOptions: selectedOptions,
      selectedAddons: selectedAddons,
      modsExtra: modsExtra,
      itemNote: itemNote,
      variationId: variationId,
      variationName: variationName,
      weight: weight,
      syncStatus: next[index].syncStatus,
    );
    state = _coalesce(next);
  }

  void _upsert(CartLine line) {
    final key = line.configKey;
    final index = state.indexWhere((l) => l.configKey == key);
    if (index < 0) {
      state = <CartLine>[...state, line];
      return;
    }
    final next = <CartLine>[...state];
    next[index] = next[index].copyWith(qty: next[index].qty + line.qty);
    state = next;
  }

  List<CartLine> _coalesce(List<CartLine> lines) {
    final merged = <CartLine>[];
    for (final line in lines) {
      if (line.item.isWeighed) {
        merged.add(line);
        continue;
      }
      final key = line.configKey;
      final existing = merged.indexWhere((l) => l.configKey == key);
      if (existing < 0) {
        merged.add(line);
      } else {
        merged[existing] =
            merged[existing].copyWith(qty: merged[existing].qty + line.qty);
      }
    }
    return merged;
  }

  int _indexOfUid(int uid) => state.indexWhere((l) => l.uid == uid);

  void removeByUid(int uid) {
    final index = _indexOfUid(uid);
    if (index < 0) return;
    removeAt(index);
  }

  void setQtyByUid(int uid, int qty) {
    final index = _indexOfUid(uid);
    if (index < 0) return;
    setQtyAt(index, qty);
  }

  void incrementByUid(int uid) {
    final index = _indexOfUid(uid);
    if (index < 0) return;
    setQtyAt(index, state[index].qty + 1);
  }

  void decrementByUid(int uid) {
    final index = _indexOfUid(uid);
    if (index < 0) return;
    setQtyAt(index, state[index].qty - 1);
  }

  void decrementPlainLine(String itemId) {
    final index = state.lastIndexWhere((l) => l.isPlain && l.item.id == itemId);
    if (index < 0) return;
    setQtyAt(index, state[index].qty - 1);
  }

  void removeAt(int index) {
    if (index < 0 || index >= state.length) return;
    final next = <CartLine>[...state]..removeAt(index);
    state = next;
  }

  void setQtyAt(int index, int qty) {
    if (index < 0 || index >= state.length) return;
    if (qty <= 0) return removeAt(index);
    final next = <CartLine>[...state];
    next[index] = next[index].copyWith(qty: qty);
    state = next;
  }

  void setNoteAt(int index, String note) {
    if (index < 0 || index >= state.length) return;
    final next = <CartLine>[...state];
    next[index] = next[index].copyWith(itemNote: note.trim());
    state = _coalesce(next);
  }

  /// Applies [note] to every cart line belonging to [itemId]. When [replace] is
  /// false, merges cleanly with any note a line already carries.
  void applyNoteToItem(String itemId, String note, {bool replace = false}) {
    final trimmed = note.trim();
    if (!replace && trimmed.isEmpty) return;
    var changed = false;
    final next = <CartLine>[
      for (final line in state)
        if (line.item.id == itemId)
          () {
            changed = true;
            return line.copyWith(
              itemNote:
                  replace ? trimmed : mergeCartNote(line.itemNote, trimmed),
            );
          }()
        else
          line,
    ];
    if (changed) state = _coalesce(next);
  }

  /// Applies [note] to every line currently in the cart. When [replace] is
  /// false, merges cleanly with any existing line notes.
  void applyNoteToAll(String note, {bool replace = false}) {
    final trimmed = note.trim();
    if (!replace && trimmed.isEmpty) return;
    if (state.isEmpty) return;
    final next = <CartLine>[
      for (final line in state)
        line.copyWith(
          itemNote: replace ? trimmed : mergeCartNote(line.itemNote, trimmed),
        ),
    ];
    state = _coalesce(next);
  }

  void clear() => state = const <CartLine>[];

  /// Puts [lines] in the cart in place of what was there, in one change: a
  /// resumed parked cart. The lines are taken as they are (the resolver has
  /// already merged them).
  void replaceAll(List<CartLine> lines) => state = <CartLine>[...lines];

  void setSyncStatusAll(SyncStatus status) {
    state = <CartLine>[for (final l in state) l.copyWith(syncStatus: status)];
  }

  void setSyncStatusFailed() {
    state = <CartLine>[
      for (final l in state)
        if (l.syncStatus == SyncStatus.pending)
          l.copyWith(syncStatus: SyncStatus.failed)
        else
          l,
    ];
  }

  void retryFailed() {
    state = <CartLine>[
      for (final l in state)
        if (l.syncStatus == SyncStatus.failed)
          l.copyWith(syncStatus: SyncStatus.pending)
        else
          l,
    ];
  }

  Money get total => state.map((l) => l.lineTotal).sumMoney();

  Map<String, int> get plainQtyByItemId {
    final counts = <String, int>{};
    for (final line in state) {
      if (!line.isPlain) continue;
      counts[line.item.id] = (counts[line.item.id] ?? 0) + line.qty;
    }
    return counts;
  }

  Map<String, List<CartLine>> get byKitchen {
    final map = <String, List<CartLine>>{};
    for (final line in state) {
      map.putIfAbsent(line.item.kitchenSection, () => <CartLine>[]).add(line);
    }
    return map;
  }
}

final plainCartQtyProvider = Provider.family<int, String>((ref, itemId) {
  return ref.watch(cartProvider.select((lines) {
    var total = 0;
    for (final line in lines) {
      if (line.isPlain && line.item.id == itemId) total += line.qty;
    }
    return total;
  }));
});

/// Total units of [itemId] across all lines in the cart (plain, customized,
/// or noted).
final itemCartQtyProvider = Provider.family<int, String>((ref, itemId) {
  return ref.watch(cartProvider.select((lines) {
    var total = 0;
    for (final line in lines) {
      if (line.item.id == itemId) total += line.qty;
    }
    return total;
  }));
});

final draftPaxByTableProvider =
    StateProvider<Map<String, int>>((_) => const <String, int>{});

final customerNameByOrderIdProvider = Provider<Map<String, String>>((ref) {
  final history = ref.watch(historyProvider);
  final names = <String, String>{};
  for (final order in history) {
    final name = order.customerName;
    if (name != null && name.isNotEmpty) names[order.orderId] = name;
  }
  return names;
});

final readyTableIdsProvider = Provider<Set<String>>((ref) {
  final ready = ref.watch(readyOrdersProvider);
  return {
    for (final t in ready)
      if (t.tableId != null) t.tableId!,
  };
});

final linkedTableIdsProvider = Provider<Set<String>>((ref) {
  final groups = ref.watch(linkGroupsProvider);
  return {for (final ids in groups.values) ...ids};
});

final operatorProvider = StateProvider<Operator?>((_) => null);

/// The refusal a kept money attempt (an unanswered ticket sale or Pay &
/// Fire) gets when someone other than the operator who sent it retries it:
/// the desk replays by operator, so their retry would charge again.
const String kOtherOperatorCode = 'other_operator';

final businessDateProvider = Provider<String?>((ref) {
  final history = ref.watch(historyProvider);
  for (final order in history) {
    if (order.date.isNotEmpty) return order.date;
  }
  return null;
});

final operatorStatsProvider = Provider<OperatorStats>((ref) {
  final operatorId = ref.watch(operatorProvider)?.id;
  final businessDate = ref.watch(businessDateProvider);

  if (operatorId == null || operatorId.isEmpty || businessDate == null) {
    return const OperatorStats(ordersToday: 0, tablesServed: 0, itemsSold: 0);
  }

  final mine = ref
      .watch(historyProvider)
      .where((h) => h.date == businessDate)
      .where((h) => h.createdBy == operatorId)
      .where((h) => h.status != OrderStatus.cancelled)
      .toList();

  final tablesServed = mine
      .where((h) => h.status == OrderStatus.paid)
      .map((h) => h.tableId)
      .toSet()
      .length;

  return OperatorStats(
    ordersToday: mine.length,
    tablesServed: tablesServed,
    itemsSold: mine.fold<int>(0, (sum, h) => sum + h.itemCount),
  );
});

final restaurantProvider = StateProvider<RestaurantInfo?>((_) => null);

final connectionProvider = StateProvider<ConnectionStatus>(
  (_) => const ConnectionStatus(online: false, label: 'Not connected'),
);

final activeOperatorsProvider = StateProvider<List<ActiveOperator>>((_) => []);

final historyProvider = StateProvider<List<HistoryOrder>>((_) => []);

final discountsProvider = StateProvider<List<Map<String, dynamic>>>((_) => []);

final flagsProvider = StateProvider<FeatureFlags>((_) => const FeatureFlags());
final customerFieldRulesProvider =
    StateProvider<CustomerFieldRules>((_) => const CustomerFieldRules());
final rawMenuDataProvider = StateProvider<Map<String, dynamic>>((_) => {});

final activeOrdersProvider = StateProvider<List<ServerOrder>>((_) => []);
final socketServiceProvider = Provider<SocketService>((ref) {
  final service = SocketService();
  ref.onDispose(service.dispose);
  return service;
});
final syncServiceProvider = Provider<SyncService>((ref) {
  final service = SyncService(ref.read(socketServiceProvider), ref);
  ref.onDispose(service.dispose);
  return service;
});
final customerLinkServiceProvider = Provider<CustomerLinkService>(
  (ref) => CustomerLinkService(
      ref.read(socketServiceProvider), ref.read(syncServiceProvider)),
);

final connectionBootstrapProvider =
    StateNotifierProvider<ConnectionBootstrap, BootstrapOutcome>(
        (ref) => ConnectionBootstrap(ref));

final connectionSupervisorProvider = Provider<ConnectionSupervisor>((ref) {
  final supervisor = ConnectionSupervisor(ref);
  ref.onDispose(supervisor.dispose);
  return supervisor;
});

/// The link monitor's current verdict (healthy / suspect / dead). Written only
/// by [ConnectionSupervisor]; the banner reads it to show "Weak connection".
final linkHealthProvider = StateProvider<LinkHealth>((_) => LinkHealth.healthy);

/// Pins sockets to Wi-Fi (Android) and reports network changes. Overridden with
/// a fake in tests; the no-op on iOS.
final wifiBindingProvider =
    Provider<WifiBinding>((_) => createPlatformWifiBinding());

/// Server ids of tables that have an order submission sitting in the offline
/// outbox, so the table card can show "queued" instead of looking untouched.
/// Fed by [OfflineOrderQueueService].
final pendingTableIdsProvider = StateProvider<Set<String>>((_) => const {});

/// Items waiting in the outbox (order submissions + KOTs) — the "N queued" in
/// the offline pill.
final outboxPendingCountProvider = StateProvider<int>((_) => 0);

final tablePresencesProvider = StateProvider<Map<String, String>>((_) => {});

final hapticEnabledProvider = StateProvider<bool>((_) => true);

final isAuthenticatedProvider = StateProvider<bool>((_) => false);

final hasSavedPairingProvider = StateProvider<bool>((_) => false);
final pinVerifiedAtProvider = StateProvider<DateTime?>((_) => null);
final forceDisconnectedProvider = StateProvider<bool>((_) => false);

final lastKotIdProvider = StateProvider<String?>((_) => null);

/// The token of the order this phone just fired, for the success / token
/// screen; null when that order has none.
final lastTokenProvider = StateProvider<TokenInfo?>((_) => null);

/// The desk's QSR settings (sync `qsr_config`, `qsr_config:updated`).
/// Restaurant mode until a desk says otherwise.
final qsrConfigProvider = StateProvider<QsrConfig>((_) => QsrConfig.restaurant);

/// Entry-ticket types on sale (sync `entry_ticket_types`,
/// `ticket_types:updated`), in the desk's order.
final ticketTypesProvider = StateProvider<List<TicketType>>((_) => const []);

/// The desk's cover / QR settings (sync `entry_ticket_config`).
final ticketConfigProvider =
    StateProvider<TicketConfig>((_) => TicketConfig.none);

/// The payment modes the desk listed for this user (sync `payment_modes`,
/// `payment_modes:updated`), as received. Read [payModesProvider].
final listedPayModesProvider = StateProvider<List<PayMode>>((_) => const []);

/// The payment modes this user may pick: the desk's list without the cover
/// mode, filtered on read so it stays out whichever of the payment-mode and
/// ticket-config updates arrived last. (System modes never get this far.)
final payModesProvider = Provider<List<PayMode>>((ref) {
  final cover = ref.watch(ticketConfigProvider).coverPaymentMode;
  final listed = ref.watch(listedPayModesProvider);
  if (cover == null) return listed;
  return <PayMode>[
    for (final mode in listed)
      if (mode.code != cover) mode,
  ];
});

final linkGroupsProvider = StateProvider<Map<String, List<String>>>((_) => {});

class ReadyTicket {
  final String orderId;
  final String? tableId;

  /// What the order is called: the table, "Token T-07", "Takeaway" or
  /// "Order".
  final String tableName;
  final String kotNumber;
  final List<String> itemLabels;

  /// The token of a counter order; null otherwise.
  final String? tokenLabel;

  const ReadyTicket({
    required this.orderId,
    required this.tableId,
    required this.tableName,
    required this.kotNumber,
    required this.itemLabels,
    this.tokenLabel,
  });

  /// The `order:ready` broadcast; null without an order id. A token order is
  /// called by its token, since that is what the guest holds.
  static ReadyTicket? fromPayload(Map<String, dynamic> m) {
    final orderId = optionalString(m, 'order_id');
    if (orderId == null) return null;
    final tokenLabel = optionalString(m, 'token_label');
    final tableName = tokenLabel != null
        ? 'Token $tokenLabel'
        : optionalString(m, 'table_name') ??
            (optionalString(m, 'order_type') == 'takeaway'
                ? 'Takeaway'
                : 'Order');
    final labels = <String>[
      for (final it in mapList(m['items']))
        '${it['quantity'] ?? 1}× ${it['item_name']?.toString() ?? 'Item'}',
    ];
    return ReadyTicket(
      orderId: orderId,
      tableId: optionalString(m, 'table_id'),
      tableName: tableName,
      kotNumber: optionalString(m, 'kot_number') ?? '',
      itemLabels: labels,
      tokenLabel: tokenLabel,
    );
  }
}

final readyOrdersProvider = StateProvider<List<ReadyTicket>>((_) => []);

/// The desk's KOT print routing (print groups -> LAN printers), as last synced.
/// Null until the desk shares one — and the desk shares one only when print
/// groups are on and at least one network printer exists — in which case the
/// phone cannot print a KOT on its own (see OfflineKotPrinter).
final kotPrintConfigProvider = StateProvider<KotPrintConfig?>((_) => null);

/// table / room server id -> floor id. The cached tables only carry the floor's
/// NAME, but routing a KOT to floor-scoped print groups needs the id.
final slotFloorIdsProvider =
    StateProvider<Map<String, String>>((_) => const <String, String>{});

/// True while the app is running on a cold-start offline session: the operator
/// was restored from the last confirmed session and the menu/orders come from
/// the on-disk snapshot, not from a live desk. Cleared the moment a live sync
/// lands (or the PIN prompt on reconnect is cancelled).
final offlineResumedProvider = StateProvider<bool>((_) => false);

/// The on-disk snapshot for cold-start offline. Overridden in tests.
final offlineSnapshotStoreProvider =
    Provider<OfflineSnapshotStore>((_) => OfflineSnapshotStore());
