// import 'dart:convert';

// import 'package:cooli/features/address/model/address_model.dart';
// import 'package:cooli/features/address/repo/address_repo.dart';
// import 'package:cooli/features/address/view_model/address_view_model.dart';
// import 'package:cooli/features/auth/model/auth_model.dart';
// import 'package:cooli/features/auth/view_model/auth_view_model.dart';
// import 'package:cooli/features/dashboard/model/dashboard_model.dart';
// import 'package:cooli/features/dashboard/repo/dashboard_repo.dart';
// import 'package:cooli/features/dashboard/view/home_view.dart';
// import 'package:cooli/features/dashboard/view/service_sub_categories_view.dart';
// import 'package:cooli/features/dashboard/view_model/dashboard_view_model.dart';
// import 'package:cooli/features/profile/repo/profile_repo.dart';
// import 'package:cooli/features/profile/view_model/profile_view_model.dart';
// import 'package:cooli/features/ride/view/ride_vehicle_selection_view.dart';
// import 'package:cooli/utils/sp_keys.dart' as sp_keys;
// import 'package:dio/dio.dart';
// import 'package:flutter/material.dart';
// import 'package:flutter_test/flutter_test.dart';
// import 'package:provider/provider.dart';
// import 'package:shared_preferences/shared_preferences.dart';
// import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
// import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

// class _StubAdapter implements HttpClientAdapter {
//   final Future<ResponseBody> Function(RequestOptions options) handler;

//   _StubAdapter(this.handler);

//   @override
//   void close({bool force = false}) {}

//   @override
//   Future<ResponseBody> fetch(
//     RequestOptions options,
//     Stream<List<int>>? requestStream,
//     Future<void>? cancelFuture,
//   ) =>
//       handler(options);
// }

// class _FakeProfileRepo extends ProfileRepo {
//   @override
//   Future<UserModel?> fetchUserProfile({int userId = 1}) async {
//     return const UserModel(
//       id: '1',
//       fullName: 'Test User',
//       email: 'test@example.com',
//       phoneNumber: '+91 9876543210',
//     );
//   }
// }

// class _FakeAddressRepo extends AddressRepo {
//   @override
//   Future<List<AddressModel>> fetchAddresses({int? userId}) async => [];
// }

// const Map<String, dynamic> _sampleHomePayload = {
//   'services': [
//     {
//       'id': 8,
//       'name': 'ride',
//       'display_name': 'Ride',
//       'description': 'Book a passenger vehicle',
//       'icon': 'car',
//       'is_active': true,
//       'vehicle_types': [
//         {
//           'id': 10,
//           'service': 8,
//           'name': 'Bike',
//           'description': 'Two-wheeler ride',
//           'icon': 'bike',
//           'is_active': true,
//         },
//         {
//           'id': 11,
//           'service': 8,
//           'name': 'Auto',
//           'description': 'Three-wheeler auto rickshaw',
//           'icon': 'auto',
//           'is_active': true,
//         },
//         {
//           'id': 12,
//           'service': 8,
//           'name': 'Car',
//           'description': 'Standard car ride',
//           'icon': 'car',
//           'is_active': true,
//         },
//         {
//           'id': 13,
//           'service': 8,
//           'name': 'Premium car',
//           'description': 'Premium car ride',
//           'icon': 'premium_car',
//           'is_active': true,
//         },
//       ],
//     },
//     {
//       'id': 9,
//       'name': 'goods',
//       'display_name': 'Consignments',
//       'description': 'Move goods locally',
//       'icon': 'box',
//       'is_active': true,
//       'vehicle_types': [
//         {
//           'id': 14,
//           'service': 9,
//           'name': 'Bike delivery',
//           'description': 'Two-wheeler for small goods delivery',
//           'icon': 'delivery_bike',
//           'is_active': true,
//         },
//         {
//           'id': 15,
//           'service': 9,
//           'name': 'Mini truck',
//           'description': 'Small truck for local goods',
//           'icon': 'mini_truck',
//           'is_active': true,
//         },
//         {
//           'id': 16,
//           'service': 9,
//           'name': 'Pickup truck',
//           'description': 'Pickup truck for local goods',
//           'icon': 'pickup_truck',
//           'is_active': true,
//         },
//         {
//           'id': 17,
//           'service': 9,
//           'name': 'Tata Ace',
//           'description': 'Tata Ace mini truck',
//           'icon': 'tata_ace',
//           'is_active': true,
//         },
//       ],
//     },
//     {
//       'id': 10,
//       'name': 'transport',
//       'display_name': 'Transport',
//       'description': 'Move goods between cities/districts/states',
//       'icon': 'truck',
//       'is_active': true,
//       'vehicle_types': [
//         {
//           'id': 18,
//           'service': 10,
//           'name': 'Small truck',
//           'description': 'Small commercial truck',
//           'icon': 'small_truck',
//           'is_active': true,
//         },
//         {
//           'id': 19,
//           'service': 10,
//           'name': 'Medium truck',
//           'description': 'Medium commercial truck',
//           'icon': 'medium_truck',
//           'is_active': true,
//         },
//         {
//           'id': 20,
//           'service': 10,
//           'name': 'Large truck',
//           'description': 'Large commercial truck',
//           'icon': 'large_truck',
//           'is_active': true,
//         },
//         {
//           'id': 21,
//           'service': 10,
//           'name': 'Container',
//           'description': 'Container truck',
//           'icon': 'container',
//           'is_active': true,
//         },
//         {
//           'id': 22,
//           'service': 10,
//           'name': 'Trailer',
//           'description': 'Trailer truck',
//           'icon': 'trailer',
//           'is_active': true,
//         },
//       ],
//     },
//   ],
// };

// Dio _createHomeStubDio([Map<String, dynamic>? overridePayload]) {
//   final dio = Dio();
//   dio.httpClientAdapter = _StubAdapter((options) async {
//     if (options.uri.path.endsWith('/home/')) {
//       return ResponseBody.fromString(
//         jsonEncode(overridePayload ?? _sampleHomePayload),
//         200,
//         headers: {
//           Headers.contentTypeHeader: [Headers.jsonContentType],
//         },
//       );
//     }
//     return ResponseBody.fromString(
//       '[]',
//       200,
//       headers: {
//         Headers.contentTypeHeader: [Headers.jsonContentType],
//       },
//     );
//   });
//   return dio;
// }

// void main() {
//   TestWidgetsFlutterBinding.ensureInitialized();

//   setUp(() {
//     SharedPreferences.setMockInitialValues({
//       sp_keys.keyUserId: '1',
//       sp_keys.keyUserName: 'Test User',
//     });
//     SharedPreferencesAsyncPlatform.instance =
//         InMemorySharedPreferencesAsync.empty();
//   });

//   test('HomeApiResponse parses /home/ display_name and vehicle_types', () {
//     final parsed = HomeApiResponse.fromJson(_sampleHomePayload);
//     expect(parsed.services.length, 3);
//     expect(parsed.services[0].displayName, 'Ride');
//     expect(parsed.services[0].vehicleTypes.map((v) => v.name).toList(),
//         ['Bike', 'Auto', 'Car', 'Premium car']);
//     expect(parsed.services[1].displayName, 'Goods');
//     expect(parsed.services[1].vehicleTypes.map((v) => v.name).toList(),
//         ['Bike delivery', 'Mini truck', 'Pickup truck', 'Tata Ace']);
//     expect(parsed.services[2].displayName, 'Transport');
//     expect(parsed.services[2].vehicleTypes.map((v) => v.name).toList(),
//         ['Small truck', 'Medium truck', 'Large truck', 'Container', 'Trailer']);
//   });

//   Widget buildTestApp({Map<String, dynamic>? homePayload}) {
//     final dashboardVm = DashboardViewModel(
//       repo: DashboardRepo(dio: _createHomeStubDio(homePayload)),
//     );
//     return MultiProvider(
//       providers: [
//         ChangeNotifierProvider<DashboardViewModel>.value(value: dashboardVm),
//         ChangeNotifierProvider(
//           create: (_) => ProfileViewModel(repo: _FakeProfileRepo()),
//         ),
//         ChangeNotifierProvider(create: (_) => AuthViewModel()),
//         ChangeNotifierProvider(
//           create: (_) => AddressViewModel(repo: _FakeAddressRepo()),
//         ),
//       ],
//       child: const MaterialApp(
//         home: HomeView(),
//       ),
//     );
//   }

//   testWidgets(
//       'HomeView shows service display_name from /home/ and opens Ride sub-categories',
//       (tester) async {
//     await tester.pumpWidget(buildTestApp());
//     await tester.pump(const Duration(milliseconds: 500));
//     await tester.pump(const Duration(milliseconds: 900));

//     expect(find.text('Ride'), findsOneWidget);
//     expect(find.text('Goods'), findsOneWidget);
//     expect(find.text('Transport'), findsOneWidget);
//     expect(find.text('Consignment'), findsNothing);
//     expect(find.text('Hire Truck'), findsNothing);

//     await tester.ensureVisible(find.text('Ride'));
//     await tester.tap(find.text('Ride'));
//     await tester.pump();
//     await tester.pump(const Duration(milliseconds: 400));

//     expect(find.byType(RideVehicleSelectionView), findsOneWidget);
//     expect(find.text('Bike'), findsOneWidget);
//     expect(find.text('Auto'), findsOneWidget);
//     expect(find.text('Car'), findsOneWidget);
//     expect(find.text('Premium car'), findsOneWidget);
//   });

//   testWidgets(
//       'Tapping Goods or Transport shows their respective sub-categories from /home/',
//       (tester) async {
//     await tester.pumpWidget(buildTestApp());
//     await tester.pump(const Duration(milliseconds: 500));
//     await tester.pump(const Duration(milliseconds: 900));

//     // Tap Goods
//     await tester.ensureVisible(find.text('Goods'));
//     await tester.tap(find.text('Goods'));
//     await tester.pump();
//     await tester.pump(const Duration(milliseconds: 400));

//     expect(find.byType(ServiceSubCategoriesView), findsOneWidget);
//     expect(find.text('Bike delivery'), findsOneWidget);
//     expect(find.text('Mini truck'), findsOneWidget);
//     expect(find.text('Pickup truck'), findsOneWidget);
//     expect(find.text('Tata Ace'), findsOneWidget);

//     // Go back to Home and tap Transport
//     await tester.tap(find.byIcon(Icons.arrow_back_ios_new_rounded));
//     await tester.pump();
//     await tester.pump(const Duration(milliseconds: 400));

//     await tester.ensureVisible(find.text('Transport'));
//     await tester.tap(find.text('Transport'));
//     await tester.pump();
//     await tester.pump(const Duration(milliseconds: 400));

//     expect(find.byType(ServiceSubCategoriesView), findsOneWidget);
//     expect(find.text('Small truck'), findsOneWidget);
//     expect(find.text('Medium truck'), findsOneWidget);
//     expect(find.text('Large truck'), findsOneWidget);
//     expect(find.text('Container'), findsOneWidget);
//     expect(find.text('Trailer'), findsOneWidget);
//   });
// }
