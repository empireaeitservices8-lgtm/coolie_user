import 'dart:async';

import 'package:cooli/features/dashboard/view/main_navigation_view.dart';
import 'package:cooli/features/porter/model/porter_model.dart';
import 'package:cooli/features/porter/repo/porter_repo.dart';
import 'package:cooli/features/porter/view/book_porter_view.dart';
import 'package:cooli/features/porter/view_model/porter_view_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

class _ControlledPorterRepo extends PorterRepo {
  final Completer<Map<String, dynamic>> bookingCompleter;
  Map<String, dynamic>? lastPayload;

  _ControlledPorterRepo(this.bookingCompleter);

  @override
  Future<List<PorterVehicleType>> fetchVehicleTypes() async => const [
        PorterVehicleType(
          id: '15',
          name: 'Mini truck',
          capacity: '750 kg',
          basePrice: 350,
          perKmRate: 15,
          icon: Icons.local_shipping_rounded,
        ),
      ];

  @override
  Future<Map<String, dynamic>> createGoodsBooking(
      Map<String, dynamic> payload) {
    lastPayload = payload;
    return bookingCompleter.future;
  }

  @override
  Future<Map<String, dynamic>?> fetchBookingDetails(dynamic bookingId) async =>
      {
        'id': 58,
        'status': 'pending',
        'delivery_pin': '9096',
      };
}

Future<void> _selectDateAndTime(WidgetTester tester) async {
  final dateField = find.widgetWithText(TextField, 'Select date & time');
  await tester.ensureVisible(dateField);
  await tester.tap(dateField);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));

  // Confirm date picker
  await tester.tap(find.text('OK'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));

  // Confirm time picker
  await tester.tap(find.text('OK'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({'user_id': 73});
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
  });

  testWidgets(
      'BookPorterView booking sheet uses fixed +91, 10-digit limit, optional multi-select helpers, and shows loading indicator on confirm',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);

    final completer = Completer<Map<String, dynamic>>();
    final repo = _ControlledPorterRepo(completer);
    final vm = PorterViewModel(repo: repo);

    await tester.pumpWidget(
      ChangeNotifierProvider<PorterViewModel>.value(
        value: vm,
        child: MaterialApp(
          routes: {
            MainNavigationView.routeName: (_) =>
                const Scaffold(body: Text('Home Page')),
          },
          home: const BookPorterView(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    // Enter pickup & drop text and select date & time so Continue opens the booking details sheet.
    final mainFields = find.byType(TextField);
    await tester.enterText(mainFields.at(0), 'Infopark Phase 2, Kochi');
    await tester.enterText(mainFields.at(1), 'MG Road, Kochi');
    await tester.pump();
    await _selectDateAndTime(tester);

    await tester.tap(find.text('Continue'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    // 1. +91 shown for both pickup and receiver with no dropdown arrow.
    expect(find.text('+91'), findsNWidgets(2));
    expect(find.byIcon(Icons.keyboard_arrow_down_rounded), findsNothing);

    // 2. Fill contact names and test 10-digit mobile number truncation while fields are visible.
    final contactFields = find.widgetWithText(TextField, 'Full name');
    await tester.enterText(contactFields.at(0), 'Pavi');
    await tester.enterText(contactFields.at(1), 'Pavitra');

    final phoneFields =
        find.widgetWithText(TextField, '10-digit mobile number');
    expect(phoneFields, findsNWidgets(2));
    await tester.enterText(phoneFields.at(0), '9898989898123');
    await tester.enterText(phoneFields.at(1), '9633963396999');
    await tester.pump();

    final pickupPhoneWidget = tester.widget<TextField>(phoneFields.at(0));
    final receiverPhoneWidget = tester.widget<TextField>(phoneFields.at(1));
    expect(pickupPhoneWidget.controller?.text, '9898989898');
    expect(receiverPhoneWidget.controller?.text, '9633963396');

    // 3. Scroll to Helper Requirements: both are optional (unselected by default),
    // and user can select one, both, or neither.
    await tester.ensureVisible(
      find.text('Helper Requirements', skipOffstage: false),
    );
    await tester.pump();
    expect(find.text('Optional'), findsOneWidget);
    expect(find.text('Selected ✓'), findsNothing);
    expect(find.text('Tap to select'), findsNWidgets(2));

    // Select Unloading only
    await tester.tap(find.text('Unloading'));
    await tester.pump();
    expect(find.text('Selected ✓'), findsOneWidget);
    expect(find.text('Tap to select'), findsOneWidget);

    // Select Loading too (both selected)
    await tester.tap(find.text('Loading'));
    await tester.pump();
    expect(find.text('Selected ✓'), findsNWidgets(2));
    expect(find.text('Tap to select'), findsNothing);

    // Deselect Unloading (only Loading selected)
    await tester.tap(find.text('Unloading'));
    await tester.pump();
    expect(find.text('Selected ✓'), findsOneWidget);
    expect(find.text('Tap to select'), findsOneWidget);

    // Deselect Loading (none selected)
    await tester.tap(find.text('Loading'));
    await tester.pump();
    expect(find.text('Selected ✓'), findsNothing);
    expect(find.text('Tap to select'), findsNWidgets(2));

    // Scroll to Confirm Booking button and tap it.
    final confirmBtn = find.text('Confirm Booking');
    await tester.ensureVisible(confirmBtn);
    await tester.tap(confirmBtn);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    // 4. Loading indicator & 'Confirming...' appear while request is in-flight.
    expect(find.text('Confirming...'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsWidgets);

    // Complete the booking request cleanly so no pending timers/futures remain.
    completer.complete({
      'id': 58,
      'status': 'pending',
      'delivery_pin': '9096',
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(repo.lastPayload?['loading_requirement'], isFalse);
    expect(repo.lastPayload?['unloading_requirement'], isFalse);
    expect(repo.lastPayload?['pickup_mobile_number'], '+919898989898');
    expect(repo.lastPayload?['receiver_mobile_number'], '+919633963396');
    expect(find.text('Home Page'), findsOneWidget);
  });

  testWidgets('BookPorterView allows selecting both Loading and Unloading',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);

    final completer = Completer<Map<String, dynamic>>();
    final repo = _ControlledPorterRepo(completer);
    final vm = PorterViewModel(repo: repo);

    await tester.pumpWidget(
      ChangeNotifierProvider<PorterViewModel>.value(
        value: vm,
        child: MaterialApp(
          routes: {
            MainNavigationView.routeName: (_) =>
                const Scaffold(body: Text('Home Page')),
          },
          home: const BookPorterView(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    final mainFields = find.byType(TextField);
    await tester.enterText(mainFields.at(0), 'Infopark Phase 2, Kochi');
    await tester.enterText(mainFields.at(1), 'MG Road, Kochi');
    await tester.pump();
    await _selectDateAndTime(tester);

    await tester.tap(find.text('Continue'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    final contactFields = find.widgetWithText(TextField, 'Full name');
    await tester.enterText(contactFields.at(0), 'Pavi');
    await tester.enterText(contactFields.at(1), 'Pavitra');

    final phoneFields =
        find.widgetWithText(TextField, '10-digit mobile number');
    await tester.enterText(phoneFields.at(0), '9898989898');
    await tester.enterText(phoneFields.at(1), '9633963396');
    await tester.pump();

    await tester.ensureVisible(
      find.text('Helper Requirements', skipOffstage: false),
    );
    await tester.pump();

    await tester.tap(find.text('Loading'));
    await tester.tap(find.text('Unloading'));
    await tester.pump();
    expect(find.text('Selected ✓'), findsNWidgets(2));

    final confirmBtn = find.text('Confirm Booking');
    await tester.ensureVisible(confirmBtn);
    await tester.tap(confirmBtn);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    completer.complete({
      'id': 59,
      'status': 'pending',
      'delivery_pin': '1234',
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(repo.lastPayload?['loading_requirement'], isTrue);
    expect(repo.lastPayload?['unloading_requirement'], isTrue);
    expect(find.text('Home Page'), findsOneWidget);
  });

  testWidgets('BookPorterView requires picking date and time before Continue',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);

    final completer = Completer<Map<String, dynamic>>();
    final repo = _ControlledPorterRepo(completer);
    final vm = PorterViewModel(repo: repo);

    await tester.pumpWidget(
      ChangeNotifierProvider<PorterViewModel>.value(
        value: vm,
        child: const MaterialApp(
          home: BookPorterView(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    final mainFields = find.byType(TextField);
    await tester.enterText(mainFields.at(0), 'Infopark Phase 2, Kochi');
    await tester.enterText(mainFields.at(1), 'MG Road, Kochi');
    await tester.pump();

    // Tapping Continue without picking Date & Time should be blocked.
    await tester.tap(find.text('Continue'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('Booking Details'), findsNothing);
    expect(find.text('Please select date and time.'), findsWidgets);

    // After picking Date & Time, Continue should open the Booking Details sheet.
    await _selectDateAndTime(tester);
    await tester.tap(find.text('Continue'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('Booking Details'), findsOneWidget);
  });
}
