import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:restro/data/money.dart';
import 'package:restro/data/providers.dart';
import 'package:restro/theme/app_theme.dart';
import 'package:restro/widgets/item_detail_sheet.dart';
import 'package:restro/widgets/note_tag_chips.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ProviderContainer container;

  const burger = MenuItem(
    id: 'itm_burger',
    name: 'Veg Burger',
    section: 'Snacks',
    kitchenSection: 'snack',
    price: Money.rupees(120),
    isVeg: true,
  );

  const dosa = MenuItem(
    id: 'itm_dosa',
    name: 'Masala Dosa',
    section: 'South',
    kitchenSection: 'south',
    price: Money.rupees(140),
    isVeg: true,
  );

  const paneer = MenuItem(
    id: 'itm_paneer',
    name: 'Paneer Butter Masala',
    section: 'Curry',
    kitchenSection: 'curry',
    price: Money.rupees(260),
    isVeg: true,
  );

  setUp(() {
    container = ProviderContainer();
  });

  tearDown(() {
    container.dispose();
  });

  List<CartLine> cart() => container.read(cartProvider);

  Widget buildTestApp(Widget child) {
    return UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(body: child),
      ),
    );
  }

  group('Locally testing Option 1: 5 items in cart & adding notes', () {
    testWidgets(
        'Scenario 1: Adding 5 items and updating note in sheet updates all 5 in place',
        (tester) async {
      // 1. User adds 5 burgers to the cart
      for (var i = 0; i < 5; i++) {
        container.read(cartProvider.notifier).addSimple(burger);
      }

      expect(cart().length, 1);
      expect(cart().single.qty, 5);
      expect(cart().single.itemNote, isEmpty);

      // 2. User opens ItemDetailSheet from menu or cart row
      await tester.pumpWidget(
        buildTestApp(
          Builder(
            builder: (context) => ElevatedButton(
              onPressed: () => ItemDetailSheet.show(context, burger),
              child: const Text('Open Menu Sheet'),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Menu Sheet'));
      await tester.pumpAndSettle();

      // Verify the sheet shows "5× already in cart"
      expect(find.text('5× already in cart'), findsOneWidget);

      // 3. User taps quick note chip "Less Spicy"
      await tester.ensureVisible(find.text('🌶️ Less Spicy'));
      await tester.tap(find.text('🌶️ Less Spicy'));
      await tester.pump();

      // 4. User taps "Edit existing"
      await tester.tap(find.text('Edit existing'));
      await tester.pump();

      // Verify it switched to Edit mode: button becomes "Update Item" and qty is 5
      expect(find.text('Update Item'), findsOneWidget);
      expect(find.text('5'), findsOneWidget);

      // 5. User taps "Update Item"
      await tester.tap(find.text('Update Item'));
      await tester.pumpAndSettle();

      // VERIFY: The 5 items stay as 1 single line with qty=5 and note applied!
      // (NO separate 1x line created!)
      expect(cart().length, 1,
          reason: 'Cart must NOT create a separate line for the noted item');
      expect(cart().single.qty, 5,
          reason: 'All 5 items must remain together');
      expect(cart().single.itemNote, '🌶️ Less Spicy',
          reason: 'Note must be applied directly to the 5 items');
    });

    testWidgets(
        'Scenario 2: Editing a 5x cart line directly via updateCustomByUid',
        (tester) async {
      // User has 5 dosas in cart
      for (var i = 0; i < 5; i++) {
        container.read(cartProvider.notifier).addSimple(dosa);
      }

      final lineUid = cart().single.uid;
      expect(cart().single.qty, 5);

      // Cart line is edited with a custom prep note
      container.read(cartProvider.notifier).updateCustomByUid(
            lineUid,
            item: dosa,
            qty: 5,
            mods: const [],
            modsExtra: Money.zero,
            itemNote: 'Extra Crispy, Less Oil',
          );

      expect(cart().length, 1);
      expect(cart().single.qty, 5);
      expect(cart().single.itemNote, 'Extra Crispy, Less Oil');
    });
  });

  group('Locally testing Option 2: Apply notes across all items in cart', () {
    testWidgets(
        'Scenario 3: 5 different items in cart receive note via applyNoteToAll',
        (tester) async {
      final items = [
        burger,
        dosa,
        paneer,
        const MenuItem(
          id: 'itm_naan',
          name: 'Butter Naan',
          section: 'Breads',
          kitchenSection: 'tandoor',
          price: Money.rupees(50),
          isVeg: true,
        ),
        const MenuItem(
          id: 'itm_dal',
          name: 'Dal Makhani',
          section: 'Curry',
          kitchenSection: 'curry',
          price: Money.rupees(220),
          isVeg: true,
        ),
      ];

      for (final item in items) {
        container.read(cartProvider.notifier).addSimple(item);
      }

      expect(cart().length, 5);
      expect(cart().every((l) => l.itemNote.isEmpty), isTrue);

      // Apply note across all 5 items
      container.read(cartProvider.notifier).applyNoteToAll('Jain');

      expect(cart().length, 5);
      expect(cart().every((l) => l.itemNote == 'Jain'), isTrue,
          reason: 'All 5 different items must have received the Jain note');
    });

    testWidgets(
        'Scenario 4: Save & apply note to all cart items button in ItemDetailSheet',
        (tester) async {
      container.read(cartProvider.notifier).addSimple(burger);
      container.read(cartProvider.notifier).addSimple(dosa);
      container.read(cartProvider.notifier).addSimple(paneer);

      expect(cart().length, 3);

      await tester.pumpWidget(
        buildTestApp(
          Builder(
            builder: (context) => ElevatedButton(
              onPressed: () => ItemDetailSheet.show(
                context,
                burger,
                editing: cart().first,
              ),
              child: const Text('Edit Burger Line'),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Edit Burger Line'));
      await tester.pumpAndSettle();

      // Pick quick chip "Serve First"
      await tester.ensureVisible(find.text('Serve First'));
      await tester.tap(find.text('Serve First'));
      await tester.pump();

      // Click "Save & apply note to all 3 cart items"
      final saveAllBtn = find.text('Save & apply note to all 3 cart items');
      await tester.ensureVisible(saveAllBtn);
      await tester.tap(saveAllBtn);
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 3));

      expect(cart().length, 3);
      expect(cart().every((l) => l.itemNote == 'Serve First'), isTrue,
          reason: 'All 3 items must have Serve First applied');
    });

    testWidgets(
        'Scenario 5: Note dialog with "Also apply to all N items in cart" checkbox',
        (tester) async {
      container.read(cartProvider.notifier).addSimple(burger);
      container.read(cartProvider.notifier).addSimple(dosa);

      await tester.pumpWidget(
        buildTestApp(
          Builder(
            builder: (context) => ElevatedButton(
              onPressed: () async {
                final res = await showNoteEditorDialog(
                  context,
                  title: 'Order Note',
                  hintText: 'Special instructions for kitchen…',
                  tags: kOrderNoteTags,
                  secondaryToggleLabel: 'Also apply to all 2 items in cart',
                );
                if (res != null) {
                  container.read(orderNotesProvider.notifier).state = res.note;
                  if (res.secondaryChecked && res.note.isNotEmpty) {
                    container.read(cartProvider.notifier).applyNoteToAll(res.note);
                  }
                }
              },
              child: const Text('Open Order Note Dialog'),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Order Note Dialog'));
      await tester.pumpAndSettle();

      // Tap "Parcel / Pack" quick chip
      await tester.tap(find.text('Parcel / Pack'));
      await tester.pump();

      // Check the "Also apply to all 2 items in cart" checkbox
      final checkbox = find.byType(Checkbox);
      expect(checkbox, findsOneWidget);
      await tester.tap(checkbox);
      await tester.pump();

      // Save
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      // Verify order note and each item note
      expect(container.read(orderNotesProvider), 'Parcel / Pack');
      expect(cart().every((l) => l.itemNote == 'Parcel / Pack'), isTrue);
    });
  });
}
