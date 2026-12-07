import 'dart:convert';

import 'package:cooli/features/ride/model/ride_model.dart';
import 'package:cooli/features/ride/repo/ride_repo.dart';
import 'package:cooli/features/ride/view/ride_searching_driver_view.dart';
import 'package:cooli/features/ride/view/ride_tracking_view.dart';
import 'package:cooli/features/ride/view_model/ride_view_model.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

class _StubAdapter implements HttpClientAdapter {
  final Future<ResponseBody> Function(RequestOptions options) handler;

  _StubAdapter(this.handler);

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) =>
      handler(options);
}

Map<String, dynamic> _bookingJson({
  required String status,
  required String statusDisplay,
  int? driverId,
  String? driverName,
  String? driverMobile,
  String? vehicleNumber,
  String? startOtp,
}) =>
    {
      'id': 239,
      'user': 76,
      'user_mobile': '+919876543299',
      'vehicle_type': 10,
      'vehicle_type_name': 'Bike',
      'vehicle_type_service': 'Ride',
      'pickup_address': '123 Main St',
      'pickup_latitude': '12.971600',
      'pickup_longitude': '77.594600',
      'pickup_instructions': 'vipin',
      'drop_address': 'vipin',
      'drop_latitude': '12.935200',
      'drop_longitude': '77.624500',
      'drop_instructions': 'Ring bell',
      'number_of_passengers': 2,
      'driver_id': driverId,
      'driver_name': driverName,
      'driver_mobile': driverMobile,
      'vehicle_number': vehicleNumber ?? '',
      'distance_km': '5.18',
      'estimated_fare': '603.60',
      'estimated_travel_time': 10,
      'final_fare': null,
      'actual_distance_km': null,
      'actual_travel_time': null,
      'status': status,
      'status_display': statusDisplay,
      'start_otp': startOtp,
      'otp_generated_time': null,
      'otp_verified': false,
      'otp_failed_attempts': 0,
      'scheduled_pickup_time': null,
      'driver_assigned_time':
          driverId != null ? '2026-12-05T11:55:17.924148Z' : null,
      'driver_arriving_time': null,
      'driver_arrived_time': null,
      'ride_started_time': null,
      'ride_completed_time': null,
      'drivers_notified_time': '2026-12-05T11:55:06.731152Z',
      'created_at': '2026-12-05T11:55:06.591937Z',
      'updated_at': '2026-12-05T11:55:17.924307Z',
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
  });

  test('RideRepo.fetchRideBookingDetails calls /ride/bookings/{id}/ and parses driver fields',
      () async {
    String? requestedPath;
    final dio = Dio();
    dio.httpClientAdapter = _StubAdapter((options) async {
      requestedPath = options.uri.path;
      return ResponseBody.fromString(
        jsonEncode(_bookingJson(
          status: 'driver_assigned',
          statusDisplay: 'Driver Assigned',
          driverId: 45,
          driverName: 'neww',
          driverMobile: '6482111212',
          vehicleNumber: '',
        )),
        200,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );
    });

    final repo = RideRepo(dio: dio);
    final booking = await repo.fetchRideBookingDetails(239);

    expect(requestedPath, endsWith('/ride/bookings/239/'));
    expect(booking, isNotNull);
    expect(booking!.id, 239);
    expect(booking.driverId, 45);
    expect(booking.driverName, 'neww');
    expect(booking.driverMobile, '6482111212');
    expect(booking.vehicleTypeName, 'Bike');
    expect(booking.status, 'driver_assigned');
    expect(booking.statusDisplay, 'Driver Assigned');
    expect(booking.distanceKm, 5.18);
    expect(booking.estimatedFare, 603.60);
    expect(booking.estimatedTravelTime, 10);
    expect(booking.hasDriverAccepted, isTrue);

    final pending = RideBookingData.fromJson(_bookingJson(
      status: 'pending',
      statusDisplay: 'Pending',
    ));
    expect(pending.hasDriverAccepted, isFalse);
  });

  testWidgets(
      'RideSearchingDriverView polls /ride/bookings/239/ and navigates only after driver accepts',
      (tester) async {
    int pollCount = 0;
    final dio = Dio();
    dio.httpClientAdapter = _StubAdapter((options) async {
      if (options.uri.path.endsWith('/ride/bookings/239/')) {
        pollCount++;
        final payload = pollCount == 1
            ? _bookingJson(status: 'pending', statusDisplay: 'Searching Drivers')
            : _bookingJson(
                status: 'driver_assigned',
                statusDisplay: 'Driver Assigned',
                driverId: 45,
                driverName: 'neww',
                driverMobile: '6482111212',
              );
        return ResponseBody.fromString(
          jsonEncode(payload),
          200,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
          },
        );
      }
      return ResponseBody.fromString(
        '[]',
        200,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );
    });

    final repo = RideRepo(dio: dio);
    final rideVm = RideViewModel(repo: repo);

    await tester.pumpWidget(
      ChangeNotifierProvider<RideViewModel>.value(
        value: rideVm,
        child: MaterialApp(
          routes: {
            RideTrackingView.routeName: (_) => RideTrackingView(rideRepo: repo),
          },
          home: RideSearchingDriverView(
            bookingId: 239,
            pickupLocation: '123 Main St',
            dropLocation: 'vipin',
            fare: 603.60,
            rideRepo: repo,
            pollInterval: const Duration(milliseconds: 200),
          ),
        ),
      ),
    );

    // First poll returns pending -> stays on searching screen, no dummy driver
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(pollCount, 1);
    expect(find.byType(RideSearchingDriverView), findsOneWidget);
    expect(find.byType(GoogleMap), findsOneWidget);
    expect(find.text('Connecting you to a driver'), findsOneWidget);
    expect(find.text('Pick-up by 123 Main St'), findsOneWidget);
    expect(find.text('vipin'), findsOneWidget);
    expect(find.textContaining('Dropoff by '), findsOneWidget);
    expect(find.byType(RideTrackingView), findsNothing);
    expect(find.text('Rahul Kumar'), findsNothing);

    // Second poll returns driver_assigned -> navigates to RideTrackingView
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(pollCount, greaterThanOrEqualTo(2));
    expect(find.byType(RideTrackingView), findsOneWidget);
    expect(find.text('neww'), findsOneWidget);
    expect(find.text('Driver Assigned'), findsWidgets);
    expect(find.text('Rahul Kumar'), findsNothing);
  });

  testWidgets(
      'RideTrackingView displays live driver details from booking 239 without dummy data',
      (tester) async {
    final dio = Dio();
    dio.httpClientAdapter = _StubAdapter((options) async {
      if (options.uri.path.endsWith('/ride/bookings/239/')) {
        return ResponseBody.fromString(
          jsonEncode(_bookingJson(
            status: 'driver_assigned',
            statusDisplay: 'Driver Assigned',
            driverId: 45,
            driverName: 'neww',
            driverMobile: '6482111212',
            vehicleNumber: '',
            startOtp: null,
          )),
          200,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
          },
        );
      }
      return ResponseBody.fromString(
        '[]',
        200,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );
    });

    final repo = RideRepo(dio: dio);
    final rideVm = RideViewModel(repo: repo);
    final acceptedBooking = RideBookingData.fromJson(_bookingJson(
      status: 'driver_assigned',
      statusDisplay: 'Driver Assigned',
      driverId: 45,
      driverName: 'neww',
      driverMobile: '6482111212',
      vehicleNumber: '',
      startOtp: null,
    ));

    await tester.pumpWidget(
      ChangeNotifierProvider<RideViewModel>.value(
        value: rideVm,
        child: MaterialApp(
          onGenerateRoute: (settings) {
            return MaterialPageRoute(
              settings: RouteSettings(
                name: RideTrackingView.routeName,
                arguments: {
                  'bookingId': 239,
                  'bookingData': acceptedBooking,
                  'paymentMethod': 'Cash',
                },
              ),
              builder: (_) => RideTrackingView(rideRepo: repo),
            );
          },
        ),
      ),
    );

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('neww'), findsOneWidget);
    expect(find.text('Driver Assigned'), findsWidgets);
    expect(find.text('Bike  •  6482111212'), findsOneWidget);
    expect(find.text('123 Main St'), findsOneWidget);
    expect(find.text('vipin'), findsOneWidget);
    expect(find.text('OTP: Pending'), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (w) =>
            w is RichText &&
            w.text.toPlainText().contains('Arriving in 10 min') &&
            w.text.toPlainText().contains('5.18 km') &&
            w.text.toPlainText().contains('₹603.60'),
      ),
      findsOneWidget,
    );

    // Ensure dummy values are gone
    expect(find.text('Rahul Kumar'), findsNothing);
    expect(find.text('4.9'), findsNothing);
    expect(find.text('KL 07 AB 1234'), findsNothing);
    expect(find.text('OTP: 4219'), findsNothing);
  });
}
