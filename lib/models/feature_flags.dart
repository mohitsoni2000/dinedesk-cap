class FeatureFlags {
  final bool discounts;
  final bool complimentary;
  final bool voidBills;
  final bool splitPayment;
  final bool liquorBilling;
  final bool beveragesBilling;
  final bool serviceCharge;
  final bool reservations;
  final bool customers;
  final bool customerEdit;
  final bool inventory;
  final bool kotPrinting;
  final bool directKot;
  final bool directBill;
  final bool holdOrder;
  final bool cancelOrder;
  final bool orderNotes;
  final bool kotHistory;
  final bool kotAndBill;
  final bool quickSettle;
  final bool customerLink;
  final bool roomHousekeeping;
  final bool packages;
  final bool multiFloor;
  final bool operatorPinAuth;
  final String operatorPinMode;
  final int operatorPinSessionMinutes;
  final bool operatorPinKot;
  final bool operatorPinHold;
  final bool operatorPinKotAndBill;
  final bool operatorPinGenerateBill;
  final bool operatorPinPayment;
  final bool operatorPinCancelOrder;
  final bool operatorPinKotEdit;
  final bool operatorPinQuickSettle;
  final bool operatorPinRenameTable;
  final bool operatorPinKotReprint;
  final bool operatorPinBillReprint;
  final bool autoKot;
  final int autoKotThreshold;
  final bool itemVariations;
  final bool waiterAssignment;
  final bool kotEdit;
  final bool kitchenDisplay;
  final bool readyToServe;

  final bool cashOnlyDiscounts;
  final bool reports;
  final bool advancedReports;
  final bool multiTerminal;
  final bool takeaway;
  final bool billPrinting;
  final bool autoPrintBillOnGenerate;
  final bool generateBill;
  final bool printSummary;
  final bool tableReservationAlerts;
  final bool customerCredit;
  final bool companyBill;
  final bool tableMerge;
  final bool tableShift;
  final bool kotShift;
  final bool tableLink;
  final bool tableUnlink;
  final bool collectPayment;
  final bool shiftManagement;
  final bool tableZones;
  final bool floorSeparateRevenue;
  final bool floorCapacityLimit;
  final bool auditTrail;
  final bool secureSearch;
  final bool twoFactorAuth;
  final bool onlineOrders;
  final bool onlineWebview;
  final bool zomatoIntegration;
  final bool swiggyIntegration;
  final bool onlineBrandSelection;
  final bool rooms;
  final bool printGroups;
  final bool itemScheduling;
  final bool kotEditSkipPrint;
  final bool kotEditReasonOptional;
  final bool favouriteItems;
  final bool tempTable;
  final bool kotReprint;
  final bool billReprint;
  final bool customPrintLayouts;
  final bool offers;
  final bool menuAccessGroups;
  final bool weighedItems;
  final bool billingButton;

  /// Daily tokens for table-less (counter) orders.
  final bool orderTokens;

  /// The entry-ticket module. Its two per-role rights below only count while
  /// this is on; there is no separate cover-redeem right (cover rides on this
  /// plus [collectPayment]).
  final bool entryTickets;
  final bool ticketIssue;
  final bool ticketCheckin;

  /// Table guest count (PAX) capture, optional enforcement, and edit right.
  final bool tablePax;
  final bool tablePaxRequired;
  final bool tablePaxEdit;

  /// Customer governance & group dining flags mirrored from Desk.
  final bool operatorFullCustomerDetails;
  final bool customerRoleFieldRules;
  final bool customerSmartValidation;
  final bool guestPreferencesBanner;
  final bool loyalty;
  final bool loyaltySlabRules;
  final bool requireCustomerPhone;

  const FeatureFlags({
    this.discounts = false,
    this.complimentary = false,
    this.voidBills = false,
    this.splitPayment = false,
    this.liquorBilling = false,
    this.beveragesBilling = false,
    this.serviceCharge = true,
    this.reservations = false,
    this.customers = false,
    this.customerEdit = true,
    this.inventory = false,
    this.kotPrinting = true,
    this.directKot = false,
    this.directBill = false,
    this.holdOrder = true,
    this.cancelOrder = true,
    this.orderNotes = true,
    this.kotHistory = true,
    this.kotAndBill = true,
    this.quickSettle = true,
    this.customerLink = true,
    this.roomHousekeeping = true,
    this.packages = false,
    this.multiFloor = false,
    this.operatorPinAuth = true,
    this.operatorPinMode = 'per_action',
    this.operatorPinSessionMinutes = 15,
    this.operatorPinKot = false,
    this.operatorPinHold = false,
    this.operatorPinKotAndBill = false,
    this.operatorPinGenerateBill = false,
    this.operatorPinPayment = false,
    this.operatorPinCancelOrder = false,
    this.operatorPinKotEdit = false,
    this.operatorPinQuickSettle = false,
    this.operatorPinRenameTable = false,
    this.operatorPinKotReprint = false,
    this.operatorPinBillReprint = false,
    this.autoKot = false,
    this.autoKotThreshold = 5,
    this.itemVariations = false,
    this.waiterAssignment = false,
    this.kotEdit = false,
    this.kitchenDisplay = false,
    this.readyToServe = false,
    this.cashOnlyDiscounts = false,
    this.reports = false,
    this.advancedReports = false,
    this.multiTerminal = false,
    this.takeaway = false,
    this.billPrinting = false,
    this.autoPrintBillOnGenerate = false,
    this.generateBill = false,
    this.printSummary = false,
    this.tableReservationAlerts = false,
    this.customerCredit = false,
    this.companyBill = false,
    this.tableMerge = false,
    this.tableShift = false,
    this.kotShift = false,
    this.tableLink = false,
    this.tableUnlink = false,
    this.collectPayment = false,
    this.shiftManagement = false,
    this.tableZones = false,
    this.floorSeparateRevenue = false,
    this.floorCapacityLimit = false,
    this.auditTrail = false,
    this.secureSearch = false,
    this.twoFactorAuth = false,
    this.onlineOrders = false,
    this.onlineWebview = false,
    this.zomatoIntegration = false,
    this.swiggyIntegration = false,
    this.onlineBrandSelection = false,
    this.rooms = false,
    this.printGroups = false,
    this.itemScheduling = false,
    this.kotEditSkipPrint = false,
    this.kotEditReasonOptional = false,
    this.favouriteItems = false,
    this.tempTable = false,
    this.kotReprint = false,
    this.billReprint = false,
    this.customPrintLayouts = false,
    this.offers = false,
    this.menuAccessGroups = false,
    this.weighedItems = false,
    this.billingButton = false,
    this.orderTokens = false,
    this.entryTickets = false,
    this.ticketIssue = false,
    this.ticketCheckin = false,
    this.tablePax = false,
    this.tablePaxRequired = false,
    this.tablePaxEdit = false,
    this.operatorFullCustomerDetails = false,
    this.customerRoleFieldRules = false,
    this.customerSmartValidation = false,
    this.guestPreferencesBanner = false,
    this.loyalty = false,
    this.loyaltySlabRules = false,
    this.requireCustomerPhone = false,
  });

  /// Whether this user may work the gate: issue tickets, check guests in, or
  /// both.
  bool get hasGate => entryTickets && (ticketIssue || ticketCheckin);

  /// Whether this user may show a ticket's QR on screen or print its slip
  /// again: issue rights. A copy works like the original (whoever scans it
  /// first gets in, and can spend its cover), so check-in rights alone are
  /// not enough.
  bool get canCopyTickets => entryTickets && ticketIssue;

  /// Print Bill is offered by bill printing. The reprint permission is for a
  /// second copy, so someone without it still gets the first one.
  bool get canPrintBill => billPrinting;

  /// Quick Settle makes the bill and takes the money, so besides its own
  /// switch it needs both rights; without Generate Bill it would fail after
  /// the order and KOT have already gone.
  bool get canQuickSettle => quickSettle && generateBill && collectPayment;

  /// Hold parks an order for later; a billed order can only be paid or voided,
  /// so the desk refuses to hold it.
  bool canHold({required bool billed}) => holdOrder && !billed;

  factory FeatureFlags.fromMap(Map<String, dynamic> map) {
    bool flag(String key, [bool fallback = false]) {
      final v = map[key];
      if (v == null) return fallback;
      if (v is bool) return v;
      if (v is int) return v == 1;
      if (v is String) return v == '1' || v == 'true';
      return fallback;
    }

    return FeatureFlags(
      discounts: flag('flag_discounts'),
      complimentary: flag('flag_complimentary'),
      voidBills: flag('flag_void_bills', true),
      splitPayment: flag('flag_split_payment'),
      liquorBilling: flag('flag_liquor_billing'),
      beveragesBilling: flag('flag_beverages_billing'),
      serviceCharge: flag('flag_service_charge', true),
      reservations: flag('flag_reservations'),
      customers: flag('flag_customers'),
      customerEdit: flag('flag_customer_edit', true),
      inventory: flag('flag_inventory'),
      kotPrinting: flag('flag_kot_printing', true),
      directKot: flag('flag_direct_kot'),
      directBill: flag('flag_direct_bill'),
      holdOrder: flag('flag_hold_order', true),
      // A desk that predates the permission decided Cancel by Void bills.
      cancelOrder: map.containsKey('flag_cancel_order')
          ? flag('flag_cancel_order')
          : flag('flag_void_bills', true),
      orderNotes: flag('flag_order_notes', true),
      kotHistory: flag('flag_kot_history', true),
      kotAndBill: flag('flag_kot_and_bill', true),
      quickSettle: flag('flag_quick_settle', true),
      customerLink: flag('flag_customer_link', true),
      roomHousekeeping: flag('flag_room_housekeeping', true),
      packages: flag('flag_packages'),
      multiFloor: flag('flag_multi_floor'),
      operatorPinAuth: flag('flag_operator_pin_auth', true),
      operatorPinMode: map['operator_pin_mode']?.toString() ?? 'per_action',
      operatorPinSessionMinutes:
          int.tryParse('${map['operator_pin_session_minutes']}') ?? 15,
      operatorPinKot: flag('operator_pin_kot'),
      operatorPinHold: flag('operator_pin_hold'),
      operatorPinKotAndBill: flag('operator_pin_kot_and_bill'),
      operatorPinGenerateBill: flag('operator_pin_generate_bill'),
      operatorPinPayment: flag('operator_pin_payment'),
      operatorPinCancelOrder: flag('operator_pin_cancel_order'),
      operatorPinKotEdit: flag('operator_pin_kot_edit'),
      operatorPinQuickSettle: flag('operator_pin_quick_settle'),
      operatorPinRenameTable: flag('operator_pin_rename_table'),
      operatorPinKotReprint: flag('operator_pin_kot_reprint'),
      operatorPinBillReprint: flag('operator_pin_bill_reprint'),
      autoKot: flag('flag_auto_kot'),
      autoKotThreshold: int.tryParse('${map['auto_kot_threshold']}') ?? 5,
      itemVariations: flag('flag_item_variations'),
      waiterAssignment: flag('flag_waiter_assignment'),
      kotEdit: flag('flag_kot_edit'),
      kitchenDisplay: flag('flag_kitchen_display'),
      readyToServe: flag('flag_ready_to_serve'),
      cashOnlyDiscounts: flag('flag_cash_only_discounts'),
      reports: flag('flag_reports', true),
      advancedReports: flag('flag_advanced_reports'),
      multiTerminal: flag('flag_multi_terminal'),
      takeaway: flag('flag_takeaway', true),
      billPrinting: flag('flag_bill_printing', true),
      autoPrintBillOnGenerate: flag('flag_auto_print_bill_on_generate'),
      generateBill: flag('flag_generate_bill'),
      printSummary: flag('flag_print_summary'),
      tableReservationAlerts: flag('flag_table_reservation_alerts'),
      customerCredit: flag('flag_customer_credit'),
      companyBill: flag('flag_company_bill'),
      tableMerge: flag('flag_table_merge', true),
      tableShift: flag('flag_table_shift', true),
      kotShift: flag('flag_kot_shift'),
      tableLink: flag('flag_table_link', true),
      tableUnlink: map.containsKey('flag_table_unlink')
          ? flag('flag_table_unlink')
          : flag('flag_table_link', true),
      collectPayment: flag('flag_collect_payment', true),
      shiftManagement: flag('flag_shift_management'),
      tableZones: flag('flag_table_zones'),
      floorSeparateRevenue: flag('flag_floor_separate_revenue'),
      floorCapacityLimit: flag('flag_floor_capacity_limit'),
      auditTrail: flag('flag_audit_trail'),
      secureSearch: flag('flag_secure_search'),
      twoFactorAuth: flag('flag_two_factor_auth'),
      onlineOrders: flag('flag_online_orders'),
      onlineWebview: flag('flag_online_webview'),
      zomatoIntegration: flag('flag_zomato_integration', true),
      swiggyIntegration: flag('flag_swiggy_integration', true),
      onlineBrandSelection: flag('flag_online_brand_selection', true),
      rooms: flag('flag_rooms'),
      printGroups: flag('flag_print_groups'),
      itemScheduling: flag('flag_item_scheduling'),
      kotEditSkipPrint: flag('flag_kot_edit_skip_print'),
      kotEditReasonOptional: flag('flag_kot_edit_reason_optional'),
      favouriteItems: flag('flag_favourite_items'),
      tempTable: flag('flag_temp_table'),
      kotReprint: flag('flag_kot_reprint'),
      billReprint: flag('flag_bill_reprint'),
      customPrintLayouts: flag('flag_custom_print_layouts'),
      offers: flag('flag_offers'),
      menuAccessGroups: flag('flag_menu_access_groups'),
      weighedItems: flag('flag_weighed_items'),
      billingButton: flag('flag_billing_button'),
      orderTokens: flag('flag_order_tokens'),
      entryTickets: flag('flag_entry_tickets'),
      ticketIssue: flag('flag_ticket_issue'),
      ticketCheckin: flag('flag_ticket_checkin'),
      tablePax: flag('flag_table_pax'),
      tablePaxRequired: flag('flag_table_pax_required'),
      tablePaxEdit: flag('flag_table_pax_edit'),
      operatorFullCustomerDetails: flag('flag_operator_full_customer_details'),
      customerRoleFieldRules: flag('flag_customer_role_field_rules'),
      customerSmartValidation: flag('flag_customer_smart_validation'),
      guestPreferencesBanner: flag('flag_guest_preferences_banner'),
      loyalty: flag('flag_loyalty'),
      loyaltySlabRules: flag('flag_loyalty_slab_rules'),
      requireCustomerPhone: flag('flag_require_customer_phone'),
    );
  }
}
