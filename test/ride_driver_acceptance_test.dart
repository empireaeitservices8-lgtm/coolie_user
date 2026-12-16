import 'dart:convert';

import 'package:cooli/features/dashboard/view/main_navigation_view.dart';
import 'package:cooli/features/ride/model/ride_model.dart';
import 'package:cooli/features/ride/repo/ride_repo.dart';
import 'package:cooli/features/ride/view/ride_rating_view.dart';
import 'package:cooli/features/ride/view/ride_searching_driver_view.dart';
import 'package:cooli/features/ride/view/ride_tracking_view.dart';
import 'package:cooli/features/ride/view_model/ride_view_model.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:lottie/lottie.dart';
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
    expect(find.byType(Lottie), findsOneWidget);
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

  test('RideRepo.cancelRideBooking calls /ride/bookings/{id}/cancel/ with user_id and reason',
      () async {
    String? requestedPath;
    String? requestedMethod;
    dynamic requestedBody;
    final dio = Dio();
    dio.httpClientAdapter = _StubAdapter((options) async {
      requestedPath = options.uri.path;
      requestedMethod = options.method;
      requestedBody = options.data;
      return ResponseBody.fromString(
        jsonEncode({'message': 'Ride booking cancelled'}),
        200,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );
    });

    final repo = RideRepo(dio: dio);
    final result = await repo.cancelRideBooking(239, userId: 73);

    expect(requestedMethod, 'POST');
    expect(requestedPath, endsWith('/ride/bookings/239/cancel/'));
    expect(requestedBody, {'user_id': 73, 'reason': 'Change of plan'});
    expect(result.success, isTrue);
    expect(result.message, 'Ride booking cancelled');
  });

  testWidgets(
      'Tapping Cancel Ride on RideSearchingDriverView calls cancel API and navigates to home',
      (tester) async {
    bool cancelCalled = false;
    dynamic cancelBody;
    final dio = Dio();
    dio.httpClientAdapter = _StubAdapter((options) async {
      if (options.uri.path.endsWith('/ride/bookings/239/cancel/')) {
        cancelCalled = true;
        cancelBody = options.data;
        return ResponseBody.fromString(
          jsonEncode({'message': 'Ride cancelled'}),
          200,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
          },
        );
      }
      if (options.uri.path.endsWith('/ride/bookings/239/')) {
        return ResponseBody.fromString(
          jsonEncode(
              _bookingJson(status: 'pending', statusDisplay: 'Searching')),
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

    await tester.pumpWidget(
      MaterialApp(
        routes: {
          MainNavigationView.routeName: (_) =>
              const Scaffold(body: Text('Home Screen')),
        },
        home: RideSearchingDriverView(
          bookingId: 239,
          pickupLocation: '123 Main St',
          dropLocation: 'vipin',
          rideRepo: repo,
          pollInterval: const Duration(seconds: 30),
        ),
      ),
    );

    await tester.pump();
    expect(find.text('Cancel Ride'), findsOneWidget);

    await tester.tap(find.text('Cancel Ride'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();

    expect(cancelCalled, isTrue);
    expect(cancelBody, {'user_id': 1, 'reason': 'Change of plan'});
    expect(find.text('Home Screen'), findsOneWidget);
    expect(find.byType(RideSearchingDriverView), findsNothing);
  });

  testWidgets(
      'Tapping Cancel Ride on RideTrackingView calls cancel API and navigates to home',
      (tester) async {
    bool cancelCalled = false;
    dynamic cancelBody;
    final dio = Dio();
    dio.httpClientAdapter = _StubAdapter((options) async {
      if (options.uri.path.endsWith('/ride/bookings/239/cancel/')) {
        cancelCalled = true;
        cancelBody = options.data;
        return ResponseBody.fromString(
          jsonEncode({'message': 'Ride cancelled'}),
          200,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
          },
        );
      }
      if (options.uri.path.endsWith('/ride/bookings/239/')) {
        return ResponseBody.fromString(
          jsonEncode(_bookingJson(
            status: 'driver_assigned',
            statusDisplay: 'Driver Assigned',
            driverId: 45,
            driverName: 'neww',
            driverMobile: '6482111212',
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
    ));

    await tester.pumpWidget(
      ChangeNotifierProvider<RideViewModel>.value(
        value: rideVm,
        child: MaterialApp(
          routes: {
            MainNavigationView.routeName: (_) =>
                const Scaffold(body: Text('Home Screen')),
          },
          onGenerateRoute: (_) => MaterialPageRoute(
            settings: RouteSettings(
              name: RideTrackingView.routeName,
              arguments: {
                'bookingId': 239,
                'bookingData': acceptedBooking,
                'paymentMethod': 'Cash',
              },
            ),
            builder: (_) => RideTrackingView(
              rideRepo: repo,
              pollInterval: const Duration(seconds: 30),
            ),
          ),
        ),
      ),
    );

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    final cancelFinder = find.text('Cancel Ride');
    expect(cancelFinder, findsOneWidget);
    await tester.ensureVisible(cancelFinder);
    await tester.pump();
    await tester.tap(cancelFinder);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();

    expect(cancelCalled, isTrue);
    expect(cancelBody, {'user_id': 76, 'reason': 'Change of plan'});
    expect(find.text('Home Screen'), findsOneWidget);
    expect(find.byType(RideTrackingView), findsNothing);
  });

  test('RideBookingData.fromJson parses driver_live and traveling status', () {
    final booking = RideBookingData.fromJson({
      'id': 283,
      'user': 73,
      'user_mobile': '+918585858585',
      'vehicle_type': 10,
      'vehicle_type_name': 'Bike',
      'vehicle_type_service': 'Ride',
      'pickup_address': 'Kalamassery, Kanayannur, Ernakulam, Kerala, 683104',
      'pickup_latitude': '10.052168',
      'pickup_longitude': '76.319903',
      'drop_address': 'Vypin, Pallipuram, Kochi, Ernakulam, Kerala',
      'drop_latitude': '10.078103',
      'drop_longitude': '76.205973',
      'number_of_passengers': 1,
      'driver_id': 27,
      'driver_name': 'pavi',
      'driver_mobile': '1234567890',
      'distance_km': '12.80',
      'estimated_fare': '756.00',
      'estimated_travel_time': 25,
      'status': 'traveling',
      'status_display': 'Traveling',
      'start_otp': '1622',
      'otp_verified': true,
      'pickup_lat': 10.052168,
      'pickup_lng': 76.319903,
      'drop_lat': 10.078103,
      'drop_lng': 76.205973,
      'driver_lat': 10.003891,
      'driver_lng': 76.375734,
      'route': {
        'stage': 'to_dropoff',
        'origin': {'lat': 10.003891, 'lng': 76.375734},
        'pickup': {
          'lat': 10.052168,
          'lng': 76.319903,
          'address': 'Kalamassery, Kanayannur, Ernakulam, Kerala, 683104',
        },
        'destination': {
          'lat': 10.078103,
          'lng': 76.205973,
          'address': 'Vypin, Pallipuram, Kochi, Ernakulam, Kerala',
        },
        'driver_live': {'lat': 10.003891, 'lng': 76.375734},
      },
    });

    expect(booking.id, 283);
    expect(booking.status, 'traveling');
    expect(booking.otpVerified, isTrue);
    expect(booking.hasDriverAccepted, isTrue);
    expect(booking.hasDriverLiveLocation, isTrue);
    expect(booking.driverLat, 10.003891);
    expect(booking.driverLng, 76.375734);
    expect(booking.routeStage, 'to_dropoff');
  });

  testWidgets(
      'RideTrackingView displays live driver_live marker after OTP verified and updates on poll',
      (tester) async {
    int pollCount = 0;
    final dio = Dio();
    dio.httpClientAdapter = _StubAdapter((options) async {
      if (options.uri.path.endsWith('/ride/bookings/283/')) {
        pollCount++;
        final lat = pollCount == 1 ? 10.003891 : 10.015555;
        final lng = pollCount == 1 ? 76.375734 : 76.351111;
        return ResponseBody.fromString(
          jsonEncode({
            ..._bookingJson(
              status: 'traveling',
              statusDisplay: 'Traveling',
              driverId: 27,
              driverName: 'pavi',
              driverMobile: '1234567890',
              startOtp: '1622',
            ),
            'id': 283,
            'otp_verified': true,
            'driver_lat': lat,
            'driver_lng': lng,
            'route': {
              'stage': 'to_dropoff',
              'driver_live': {'lat': lat, 'lng': lng},
            },
          }),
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
    final initialBooking = RideBookingData.fromJson({
      ..._bookingJson(
        status: 'traveling',
        statusDisplay: 'Traveling',
        driverId: 27,
        driverName: 'pavi',
        driverMobile: '1234567890',
        startOtp: '1622',
      ),
      'id': 283,
      'otp_verified': true,
      'route': {
        'stage': 'to_dropoff',
        'driver_live': {'lat': 10.003891, 'lng': 76.375734},
      },
    });

    await tester.pumpWidget(
      ChangeNotifierProvider<RideViewModel>.value(
        value: rideVm,
        child: MaterialApp(
          onGenerateRoute: (_) => MaterialPageRoute(
            settings: RouteSettings(
              name: RideTrackingView.routeName,
              arguments: {
                'bookingId': 283,
                'bookingData': initialBooking,
                'paymentMethod': 'Cash',
              },
            ),
            builder: (_) => RideTrackingView(
              rideRepo: repo,
              pollInterval: const Duration(milliseconds: 200),
            ),
          ),
        ),
      ),
    );

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    // Travelling status hides Call, OTP, and Pickup point container while keeping Drop-off visible
    expect(find.text('Call'), findsNothing);
    expect(find.text('OTP Verified'), findsNothing);
    expect(find.text('Pickup point'), findsNothing);
    expect(find.text('Drop-off location'), findsOneWidget);
    final map1 = tester.widget<GoogleMap>(find.byType(GoogleMap));
    final driverMarker1 = map1.markers
        .firstWhere((m) => m.markerId == const MarkerId('driver_car'));
    expect(driverMarker1.position, const LatLng(10.003891, 76.375734));

    // Next poll updates driver_live coordinates
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pump();
    final map2 = tester.widget<GoogleMap>(find.byType(GoogleMap));
    final driverMarker2 = map2.markers
        .firstWhere((m) => m.markerId == const MarkerId('driver_car'));
    expect(driverMarker2.position, const LatLng(10.015555, 76.351111));
  });

  testWidgets(
      'RideTrackingView shows alert when status becomes cancelled and navigates home',
      (tester) async {
    final dio = Dio();
    dio.httpClientAdapter = _StubAdapter((options) async {
      if (options.uri.path.endsWith('/ride/bookings/283/')) {
        return ResponseBody.fromString(
          jsonEncode({
            ..._bookingJson(
              status: 'cancelled',
              statusDisplay: 'Cancelled',
              driverId: 27,
              driverName: 'pavi',
              driverMobile: '1234567890',
            ),
            'id': 283,
          }),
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
    final initialBooking = RideBookingData.fromJson({
      ..._bookingJson(
        status: 'driver_assigned',
        statusDisplay: 'Driver Assigned',
        driverId: 27,
        driverName: 'pavi',
        driverMobile: '1234567890',
      ),
      'id': 283,
    });

    await tester.pumpWidget(
      ChangeNotifierProvider<RideViewModel>.value(
        value: rideVm,
        child: MaterialApp(
          routes: {
            MainNavigationView.routeName: (_) =>
                const Scaffold(body: Text('Home Screen')),
          },
          onGenerateRoute: (_) => MaterialPageRoute(
            settings: RouteSettings(
              name: RideTrackingView.routeName,
              arguments: {
                'bookingId': 283,
                'bookingData': initialBooking,
              },
            ),
            builder: (_) => RideTrackingView(
              rideRepo: repo,
              pollInterval: const Duration(seconds: 30),
            ),
          ),
        ),
      ),
    );

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.text('Ride Cancelled'), findsOneWidget);

    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Go to Home'),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();

    expect(find.text('Home Screen'), findsOneWidget);
    expect(find.byType(RideTrackingView), findsNothing);
  });

  testWidgets(
      'RideSearchingDriverView shows alert when status becomes cancelled and navigates home',
      (tester) async {
    final dio = Dio();
    dio.httpClientAdapter = _StubAdapter((options) async {
      if (options.uri.path.endsWith('/ride/bookings/239/')) {
        return ResponseBody.fromString(
          jsonEncode(
              _bookingJson(status: 'cancelled', statusDisplay: 'Cancelled')),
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

    await tester.pumpWidget(
      MaterialApp(
        routes: {
          MainNavigationView.routeName: (_) =>
              const Scaffold(body: Text('Home Screen')),
        },
        home: RideSearchingDriverView(
          bookingId: 239,
          pickupLocation: '123 Main St',
          dropLocation: 'vipin',
          rideRepo: repo,
          pollInterval: const Duration(seconds: 30),
        ),
      ),
    );

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.text('Ride Cancelled'), findsOneWidget);

    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Go to Home'),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();

    expect(find.text('Home Screen'), findsOneWidget);
    expect(find.byType(RideSearchingDriverView), findsNothing);
  });

  testWidgets(
      'RideTrackingView shows completed alert with payable amount and navigates to RideRatingView after Payment Done',
      (tester) async {
    final dio = Dio();
    dio.httpClientAdapter = _StubAdapter((options) async {
      if (options.uri.path.endsWith('/ride/bookings/283/')) {
        return ResponseBody.fromString(
          jsonEncode({
            ..._bookingJson(
              status: 'completed',
              statusDisplay: 'Completed',
              driverId: 27,
              driverName: 'pavi',
              driverMobile: '1234567890',
              vehicleNumber: 'KL 07 BT 4586',
            ),
            'id': 283,
            'estimated_fare': '756.00',
            'final_fare': '780.00',
          }),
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
    final initialBooking = RideBookingData.fromJson({
      ..._bookingJson(
        status: 'traveling',
        statusDisplay: 'Traveling',
        driverId: 27,
        driverName: 'pavi',
        driverMobile: '1234567890',
        vehicleNumber: 'KL 07 BT 4586',
      ),
      'id': 283,
      'otp_verified': true,
    });

    await tester.pumpWidget(
      ChangeNotifierProvider<RideViewModel>.value(
        value: rideVm,
        child: MaterialApp(
          routes: {
            MainNavigationView.routeName: (_) =>
                const Scaffold(body: Text('Home Screen')),
          },
          onGenerateRoute: (_) => MaterialPageRoute(
            settings: RouteSettings(
              name: RideTrackingView.routeName,
              arguments: {
                'bookingId': 283,
                'bookingData': initialBooking,
              },
            ),
            builder: (_) => RideTrackingView(
              rideRepo: repo,
              pollInterval: const Duration(seconds: 30),
            ),
          ),
        ),
      ),
    );

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.text('Ride Completed'), findsOneWidget);
    expect(
      find.text('Your drive has been completed. Please pay ₹780.'),
      findsOneWidget,
    );
    expect(find.text('Payment Done'), findsOneWidget);

    await tester.tap(find.text('Payment Done'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();

    expect(find.byType(RideRatingView), findsOneWidget);
    expect(find.text('How was your ride?'), findsOneWidget);
    expect(find.text('pavi'), findsOneWidget);
    expect(find.text('KL 07 BT 4586'), findsOneWidget);
    expect(find.byType(RideTrackingView), findsNothing);
  });

  testWidgets(
      'RideRatingView submits rating payload to POST /api/ratings/ and navigates home',
      (tester) async {
    Map<String, dynamic>? capturedBody;
    String? capturedMethod;
    String? capturedPath;

    final dio = Dio();
    dio.httpClientAdapter = _StubAdapter((options) async {
      capturedMethod = options.method;
      capturedPath = options.uri.path;
      if (options.data is Map) {
        capturedBody = Map<String, dynamic>.from(options.data as Map);
      }
      return ResponseBody.fromString(
        jsonEncode({'message': 'Rating submitted successfully'}),
        201,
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
            MainNavigationView.routeName: (_) =>
                const Scaffold(body: Text('Home Screen')),
          },
          home: RideRatingView(
            bookingId: 126,
            userId: 1,
            driverId: 12,
            driverName: 'Ramesh Kumar',
            vehicleNumber: 'KL 07 BT 4586',
            rideRepo: repo,
          ),
        ),
      ),
    );

    await tester.pump();
    expect(find.text('How was your ride?'), findsOneWidget);
    expect(find.text('Ramesh Kumar'), findsOneWidget);
    expect(find.text('KL 07 BT 4586'), findsOneWidget);

    await tester.enterText(
      find.byType(TextField),
      'Smooth and punctual ride!',
    );
    await tester.tap(find.text('Submit Rating'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();

    expect(capturedMethod, 'POST');
    expect(capturedPath, '/api/ratings/');
    expect(capturedBody, {
      'user': 1,
      'rating_type': 'driver',
      'rated_entity_id': 12,
      'booking_id': 126,
      'service_type': 'ride',
      'rating': 5,
      'review': 'Smooth and punctual ride!',
    });
    expect(find.text('Home Screen'), findsOneWidget);
  });

  testWidgets('RideRatingView Skip navigates home without submitting API',
      (tester) async {
    var apiCalled = false;
    final dio = Dio();
    dio.httpClientAdapter = _StubAdapter((options) async {
      apiCalled = true;
      return ResponseBody.fromString('{}', 200);
    });

    final repo = RideRepo(dio: dio);
    final rideVm = RideViewModel(repo: repo);

    await tester.pumpWidget(
      ChangeNotifierProvider<RideViewModel>.value(
        value: rideVm,
        child: MaterialApp(
          routes: {
            MainNavigationView.routeName: (_) =>
                const Scaffold(body: Text('Home Screen')),
          },
          home: RideRatingView(
            bookingId: 126,
            userId: 1,
            driverId: 12,
            driverName: 'Ramesh Kumar',
            vehicleNumber: 'KL 07 BT 4586',
            rideRepo: repo,
          ),
        ),
      ),
    );

    await tester.pump();
    await tester.tap(find.text('Skip'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(apiCalled, isFalse);
    expect(find.text('Home Screen'), findsOneWidget);
  });
}
