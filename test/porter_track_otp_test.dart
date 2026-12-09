import 'dart:convert';

import 'package:cooli/features/porter/model/porter_model.dart';
import 'package:cooli/features/porter/repo/porter_repo.dart';
import 'package:cooli/features/porter/view/track_porter_view.dart';
import 'package:cooli/features/porter/view_model/porter_view_model.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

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

class _FakePorterRepo extends PorterRepo {
  final Map<String, dynamic>? detailsResponse;

  _FakePorterRepo({this.detailsResponse});

  @override
  Future<List<PorterVehicleType>> fetchVehicleTypes() async => const [
        PorterVehicleType(
          id: '1',
          name: 'Mini Truck',
          capacity: '750 kg',
          basePrice: 350,
          perKmRate: 15,
          icon: Icons.local_shipping_rounded,
        ),
      ];

  @override
  Future<Map<String, dynamic>?> fetchBookingDetails(dynamic bookingId) async {
    return detailsResponse;
  }
}

void main() {
  testWidgets('TrackPorterView displays delivery_pin fetched from backend',
      (WidgetTester tester) async {
    final fakeRepo = _FakePorterRepo(
      detailsResponse: {
        'id': 58,
        'status': 'delivered',
        'pickup_address': 'Infopark Phase 2, Kochi',
        'delivery_address': 'Kochi, Kerala',
        'pickup_contact_person': 'pavi',
        'pickup_mobile_number': '+919898989898',
        'receiver_name': 'pavitra',
        'receiver_mobile_number': '+919633963396',
        'goods_category': 'General Goods',
        'estimated_fare': '417.74',
        'final_fare': '417.74',
        'receiver_pin': '9096',
        'delivery_pin': '9096',
      },
    );
    final vm = PorterViewModel(repo: fakeRepo);

    await tester.pumpWidget(
      ChangeNotifierProvider<PorterViewModel>.value(
        value: vm,
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: ElevatedButton(
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const TrackPorterView(bookingId: '58'),
                    ),
                  );
                },
                child: const Text('Open Track'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open Track'));
    await tester.pumpAndSettle();

    expect(find.text('Track Booking'), findsOneWidget);
    expect(find.byType(BackButton), findsNothing);
    expect(find.byIcon(Icons.arrow_back_ios_new_rounded), findsNothing);
    expect(find.text('Delivery OTP'), findsOneWidget);
    expect(find.text('Verified at delivery'), findsOneWidget);
    expect(find.text('9096'), findsOneWidget);
  });

  testWidgets('TrackPorterView shows PENDING when delivery_otp is absent',
      (WidgetTester tester) async {
    final fakeRepo = _FakePorterRepo(
      detailsResponse: {
        'id': 43,
        'status': 'pending',
        'pickup_address': 'MG Road, Kochi',
        'delivery_address': 'Kakkanad, Kochi',
        'goods_category': 'Furniture',
        'estimated_fare': '450',
      },
    );
    final vm = PorterViewModel(repo: fakeRepo);

    await tester.pumpWidget(
      ChangeNotifierProvider<PorterViewModel>.value(
        value: vm,
        child: const MaterialApp(
          home: TrackPorterView(bookingId: '43'),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('Delivery OTP'), findsOneWidget);
    expect(find.text('OTP will appear once generated'), findsOneWidget);
    expect(find.text('PENDING'), findsNWidgets(2));
  });

  test('PorterRepo.fetchBookingDetails unwraps nested booking with delivery_otp',
      () async {
    final dio = Dio();
    dio.httpClientAdapter = _StubAdapter((options) async {
      return ResponseBody.fromString(
        jsonEncode({
          'booking': {
            'id': 99,
            'status': 'in_transit',
            'delivery_otp': '7319',
          }
        }),
        200,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );
    });

    final repo = PorterRepo(dio: dio);
    final details = await repo.fetchBookingDetails(99);

    expect(details, isNotNull);
    expect(details!['id'], 99);
    expect(details['delivery_otp'], '7319');
  });
}
