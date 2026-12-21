import 'dart:convert';
import 'dart:typed_data';

import 'package:cooli/features/address/model/address_model.dart';
import 'package:cooli/features/address/repo/address_repo.dart';
import 'package:cooli/features/address/view/saved_addresses_view.dart';
import 'package:cooli/features/address/view_model/address_view_model.dart';
import 'package:cooli/utils/urls.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _RecordingAdapter implements HttpClientAdapter {
  RequestOptions? lastRequest;
  int statusCode = 200;
  Object responseBody = const {};

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    lastRequest = options;
    return ResponseBody.fromString(
      jsonEncode(responseBody),
      statusCode,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

class _FakeAddressRepo extends AddressRepo {
  List<AddressModel> items;
  int? updatedId;
  String? updatedType;
  String? updatedLandmark;
  bool? updatedIsDefault;
  bool shouldSucceed;

  _FakeAddressRepo(this.items, {this.shouldSucceed = true});

  @override
  Future<List<AddressModel>> fetchAddresses({int? userId}) async {
    return List<AddressModel>.from(items);
  }

  @override
  Future<({bool success, AddressModel? address, String message})>
      updateAddress({
    required int addressId,
    required String addressType,
    required String landmark,
    required bool isDefault,
  }) async {
    updatedId = addressId;
    updatedType = addressType;
    updatedLandmark = landmark;
    updatedIsDefault = isDefault;
    if (!shouldSucceed) {
      return (
        success: false,
        address: null,
        message: 'Failed to update address',
      );
    }
    final idx = items.indexWhere((a) => a.id == addressId);
    AddressModel? updated;
    if (idx != -1) {
      updated = items[idx].copyWith(
        addressType: addressType,
        landmark: landmark,
        isDefault: isDefault,
      );
      items[idx] = updated;
    }
    return (
      success: true,
      address: updated,
      message: 'Address updated successfully',
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('AddressModel office type', () {
    test('displays Office label and business icon', () {
      const addr = AddressModel(
        id: 7,
        user: 1,
        addressType: 'office',
        addressLine1: 'Infopark Phase 1',
        city: 'Kochi',
        state: 'Kerala',
        postalCode: '682042',
      );

      expect(addr.typeDisplay, 'Office');
      expect(addr.typeIcon, Icons.business_rounded);
      expect(addr.typeColor, const Color(0xFFD97706));
    });
  });

  group('AddressRepo.updateAddress', () {
    test('sends PUT to /addresses/{id}/ with expected body', () async {
      final adapter = _RecordingAdapter()
        ..statusCode = 200
        ..responseBody = {
          'id': 42,
          'user': 1,
          'address_type': 'office',
          'address_line1': 'Infopark Phase 1',
          'landmark': 'Opposite Infopark Gate 1',
          'city': 'Kochi',
          'state': 'Kerala',
          'postal_code': '682042',
          'is_default': false,
        };
      final dio = Dio()..httpClientAdapter = adapter;
      final repo = AddressRepo(dio: dio);

      final result = await repo.updateAddress(
        addressId: 42,
        addressType: 'office',
        landmark: 'Opposite Infopark Gate 1',
        isDefault: false,
      );

      expect(result.success, isTrue);
      expect(result.address?.addressType, 'office');
      expect(result.address?.landmark, 'Opposite Infopark Gate 1');
      expect(result.address?.isDefault, isFalse);

      final req = adapter.lastRequest!;
      expect(req.method, 'PUT');
      expect(req.path, '${urlAddresses}42/');
      expect(req.data, {
        'address_type': 'office',
        'landmark': 'Opposite Infopark Gate 1',
        'is_default': false,
      });
    });
  });

  group('SavedAddressesView edit flow', () {
    testWidgets('opens edit sheet and submits updated fields', (tester) async {
      final fakeRepo = _FakeAddressRepo([
        const AddressModel(
          id: 12,
          user: 1,
          addressType: 'home',
          addressLine1: '12 MG Road',
          landmark: 'Old Landmark',
          city: 'Kochi',
          state: 'Kerala',
          postalCode: '682016',
          isDefault: true,
        ),
      ]);
      final vm = AddressViewModel(repo: fakeRepo);

      await tester.pumpWidget(
        ChangeNotifierProvider<AddressViewModel>.value(
          value: vm,
          child: const MaterialApp(
            home: SavedAddressesView(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Tap Edit button on the address card
      final editButton = find.byTooltip('Edit Address');
      expect(editButton, findsOneWidget);
      await tester.tap(editButton);
      await tester.pumpAndSettle();

      // Verify sheet opened
      expect(find.text('Edit Address'), findsOneWidget);
      expect(find.text('Office'), findsOneWidget);

      // Select Office
      await tester.tap(find.text('Office'));
      await tester.pumpAndSettle();

      // Update Landmark
      final landmarkField = find.byType(TextFormField);
      await tester.enterText(landmarkField, 'Opposite Infopark Gate 1');

      // Toggle default off
      final defaultSwitch = find.byType(Switch);
      await tester.tap(defaultSwitch);
      await tester.pumpAndSettle();

      // Save Changes
      await tester.tap(find.text('Save Changes'));
      await tester.pumpAndSettle();

      expect(fakeRepo.updatedId, 12);
      expect(fakeRepo.updatedType, 'office');
      expect(fakeRepo.updatedLandmark, 'Opposite Infopark Gate 1');
      expect(fakeRepo.updatedIsDefault, isFalse);

      // Card updates to reflect Office and new landmark
      expect(find.text('Office'), findsOneWidget);
      expect(find.text('Landmark: Opposite Infopark Gate 1'), findsOneWidget);
      expect(find.text('DEFAULT'), findsNothing);
    });
  });

  group('AddressViewModel single default enforcement', () {
    test('setting another address as default clears previous default',
        () async {
      final fakeRepo = _FakeAddressRepo([
        const AddressModel(
          id: 1,
          user: 1,
          addressType: 'home',
          addressLine1: 'First Address',
          landmark: 'Near Park',
          city: 'Kochi',
          state: 'Kerala',
          postalCode: '682016',
          isDefault: true,
        ),
        const AddressModel(
          id: 2,
          user: 1,
          addressType: 'office',
          addressLine1: 'Second Address',
          landmark: 'Infopark',
          city: 'Kochi',
          state: 'Kerala',
          postalCode: '682042',
          isDefault: false,
        ),
      ]);
      final vm = AddressViewModel(repo: fakeRepo);
      await vm.fetchAddresses();

      final result = await vm.updateAddress(
        addressId: 2,
        addressType: 'office',
        landmark: 'Infopark',
        isDefault: true,
      );

      expect(result.success, isTrue);
      final defaults = vm.addresses.where((a) => a.isDefault).toList();
      expect(defaults.length, 1);
      expect(defaults.first.id, 2);
      expect(vm.addresses.firstWhere((a) => a.id == 1).isDefault, isFalse);
    });

    test('fetchAddresses normalizes multiple server defaults to one', () async {
      final fakeRepo = _FakeAddressRepo([
        const AddressModel(
          id: 1,
          user: 1,
          addressType: 'home',
          addressLine1: 'First Address',
          city: 'Kochi',
          state: 'Kerala',
          postalCode: '682016',
          isDefault: true,
        ),
        const AddressModel(
          id: 2,
          user: 1,
          addressType: 'office',
          addressLine1: 'Second Address',
          city: 'Kochi',
          state: 'Kerala',
          postalCode: '682042',
          isDefault: true,
        ),
      ]);
      final vm = AddressViewModel(repo: fakeRepo);
      await vm.fetchAddresses(preferredDefaultId: 2);

      final defaults = vm.addresses.where((a) => a.isDefault).toList();
      expect(defaults.length, 1);
      expect(defaults.first.id, 2);
    });
  });
}
