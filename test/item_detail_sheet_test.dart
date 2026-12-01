import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:restro/data/money.dart';
import 'package:restro/data/providers.dart';
import 'package:restro/models/feature_flags.dart';
import 'package:restro/theme/app_theme.dart';
import 'package:restro/widgets/item_detail_sheet.dart';

/// The item sheet opened from the menu adds; opened on a cart line it edits
/// that line and keeps everything the line already had.
void main() {
  const pizza = MenuItem(
    id: 'itm_pizza',
    name: 'Margherita',
    section: 'Pizza',
    kitchenSection: 'curry',
    price: Money.rupees(200),
    isVeg: true,
    variations: <MenuItemVariation>[
      MenuItemVariation(id: 'v_small', name: 'Small', price: Money.rupees(200)),
      MenuItemVariation(id: 'v_large', name: 'Large', price: Money.rupees(300)),
    ],
  );

  const burger = MenuItem(
    id: 'itm_burger',
    name: 'Veg Burger',
    section: 'Burgers',
    kitchenSection: 'curry',
    price: Money.rupees(120),
    isVeg: true,
    addonGroups: <AddonGroup>[
      AddonGroup(
        id: 'g_addons',
        itemId: 'itm_burger',
        name: 'Add-ons',
        selectionType: 'M',
        maxSelect: 3,
        choices: <AddonChoice>[
          AddonChoice(
              id: 'c_cheese',
              groupId: 'g_addons',
              name: 'Extra Cheese',
              price: Money.rupees(30)),
        ],
      ),
    ],
  );

  const paneer = MenuItem(
    id: 'itm_paneer',
    name: 'Paneer',
    section: 'Dairy',
    kitchenSection: 'curry',
    price: Money.rupees(400),
    isVeg: true,
    measureUnit: 'kg',
  );

  late ProviderContainer container;

  Future<void> openSheet(WidgetTester tester, MenuItem item,
      {CartLine? editing}) async {
    tester.view.physicalSize = const Size(1024, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => unawaited(
                  ItemDetailSheet.show(context, item, editing: editing)),
              child: const Text('open sheet'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open sheet'));
    await tester.pumpAndSettle();
  }

  setUp(() {
    container = ProviderContainer();
    container.read(flagsProvider.notifier).state =
        FeatureFlags.fromMap(const <String, dynamic>{'flag_item_variations': 1});
  });
  tearDown(() => container.dispose());

  List<CartLine> cart() => container.read(cartProvider);

  testWidgets('from the menu, a second size is added as its own line',
      (tester) async {
    container.read(cartProvider.notifier).addCustom(
          item: pizza,
          qty: 1,
          mods: const <String>['Small'],
          modsExtra: Money.zero,
          itemNote: '',
          variationId: 'v_small',
          variationName: 'Small',
        );
    await openSheet(tester, pizza);

    expect(find.text('Add to Order'), findsOneWidget);
    await tester.tap(find.text('Large'));
    await tester.pump();
    await tester.tap(find.text('Add to Order'));
    await tester.pumpAndSettle();

    expect(cart().map((l) => l.variationId).toList(),
        containsAll(<String>['v_small', 'v_large']));
    expect(cart().length, 2);
  });

  testWidgets('editing a cart line keeps the add-ons it already had',
      (tester) async {
    container.read(cartProvider.notifier).addCustom(
          item: burger,
          qty: 2,
          mods: const <String>['Extra Cheese'],
          modsExtra: Money.zero,
          itemNote: '',
          selectedAddons: const <SelectedAddonGroup>[
            SelectedAddonGroup(
              groupId: 'g_addons',
              groupName: 'Add-ons',
              choices: <SelectedAddonChoice>[
                SelectedAddonChoice(
                    choiceId: 'c_cheese',
                    name: 'Extra Cheese',
                    price: Money.rupees(30)),
              ],
            ),
          ],
        );
    await openSheet(tester, burger, editing: cart().single);

    await tester.tap(find.text('Update Item'));
    await tester.pumpAndSettle();

    final line = cart().single;
    expect(line.qty, 2);
    expect(line.selectedAddons.single.choices.single.choiceId, 'c_cheese');
  });

  testWidgets('editing a weighed line starts from its weight',
      (tester) async {
    container.read(cartProvider.notifier).addCustom(
          item: paneer,
          qty: 1,
          mods: const <String>[],
          modsExtra: Money.zero,
          itemNote: '',
          weight: 0.5,
        );
    await openSheet(tester, paneer, editing: cart().single);

    expect(find.text('Update Item'), findsOneWidget,
        reason: 'the weight is already there, so nothing is missing');
    await tester.tap(find.text('Update Item'));
    await tester.pumpAndSettle();

    expect(cart().single.weight, 0.5);
  });

  testWidgets('from the menu, a weighed item adds a second portion',
      (tester) async {
    container.read(cartProvider.notifier).addCustom(
          item: paneer,
          qty: 1,
          mods: const <String>[],
          modsExtra: Money.zero,
          itemNote: '',
          weight: 0.5,
        );
    await openSheet(tester, paneer);

    await tester.enterText(find.byType(TextField).first, '0.3');
    await tester.pump();
    await tester.tap(find.text('Add to Order'));
    await tester.pumpAndSettle();

    expect(cart().map((l) => l.weight).toList(),
        containsAll(<double>[0.5, 0.3]));
  });

  testWidgets('from the menu, Edit existing switches to update all 5 items',
      (tester) async {
    for (var i = 0; i < 5; i++) {
      container.read(cartProvider.notifier).addSimple(burger);
    }
    await openSheet(tester, burger);

    expect(find.text('5× already in cart'), findsOneWidget);
    await tester.tap(find.text('🌶️ Less Spicy'));
    await tester.pump();
    await tester.tap(find.text('Edit existing'));
    await tester.pump();

    expect(find.text('Update Item'), findsOneWidget);
    expect(find.text('5'), findsOneWidget);

    await tester.tap(find.text('Update Item'));
    await tester.pumpAndSettle();

    expect(cart().length, 1);
    expect(cart().single.qty, 5);
    expect(cart().single.itemNote, '🌶️ Less Spicy');
  });

  testWidgets('multiple lines of one item can receive a note across all units',
      (tester) async {
    container.read(cartProvider.notifier).addCustom(
          item: pizza,
          qty: 3,
          mods: const <String>['Small'],
          modsExtra: Money.zero,
          itemNote: '',
          variationId: 'v_small',
          variationName: 'Small',
        );
    container.read(cartProvider.notifier).addCustom(
          item: pizza,
          qty: 2,
          mods: const <String>['Large'],
          modsExtra: const Money.rupees(100),
          itemNote: '',
          variationId: 'v_large',
          variationName: 'Large',
        );
    await openSheet(tester, pizza);

    expect(find.text('5× in cart (2 lines)'), findsOneWidget);
    await tester.tap(find.text('Jain (No Onion/Garlic)'));
    await tester.pump();
    await tester.tap(find.text('Note all 5×'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 3));

    expect(cart().length, 2);
    expect(cart().every((l) => l.itemNote == 'Jain (No Onion/Garlic)'), isTrue);
    expect(cart().fold<int>(0, (s, l) => s + l.qty), 5);
  });

  testWidgets('can apply a note across 5 different cart items at once',
      (tester) async {
    for (var i = 1; i <= 5; i++) {
      container.read(cartProvider.notifier).addSimple(
            MenuItem(
              id: 'itm_$i',
              name: 'Item $i',
              section: 'Main',
              kitchenSection: 'curry',
              price: const Money.rupees(100),
              isVeg: true,
            ),
          );
    }
    await openSheet(tester, burger, editing: cart().first);

    await tester.ensureVisible(find.text('Serve First'));
    await tester.tap(find.text('Serve First'));
    await tester.pump();
    await tester
        .ensureVisible(find.text('Save & apply note to all 5 cart items'));
    await tester
        .tap(find.text('Save & apply note to all 5 cart items'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 3));

    expect(cart().length, 5);
    expect(cart().every((l) => l.itemNote == 'Serve First'), isTrue);
  });
}
