import 'package:flutter/foundation.dart';
import 'package:cooli/features/address/model/address_model.dart';
import 'package:cooli/features/address/repo/address_repo.dart';
import 'package:cooli/providers/view_model.dart';
import 'package:cooli/services/session_manager.dart';

class AddressViewModel extends ViewModel {
  final AddressRepo _repo;

  AddressViewModel({AddressRepo? repo}) : _repo = repo ?? AddressRepo() {
    fetchAddresses();
  }

  List<AddressModel> _addresses = [];
  List<AddressModel> get addresses => _addresses;

  bool _isLoading = false;
  @override
  bool get isLoading => _isLoading;

  bool _isSaving = false;
  bool get isSaving => _isSaving;

  String _activeFilter = 'All'; // 'All', 'Home', 'Work', 'Other'
  String get activeFilter => _activeFilter;

  AddressModel? _selectedAddress;
  AddressModel? get selectedAddress => _selectedAddress;

  AddressModel? get defaultAddress {
    try {
      return _addresses.firstWhere((a) => a.isDefault);
    } catch (_) {
      return _addresses.isNotEmpty ? _addresses.first : null;
    }
  }

  List<AddressModel> get filteredAddresses {
    if (_activeFilter == 'Home') {
      return _addresses.where((a) => a.addressType == 'home').toList();
    } else if (_activeFilter == 'Work' || _activeFilter == 'Office') {
      return _addresses
          .where((a) => a.addressType == 'work' || a.addressType == 'office')
          .toList();
    } else if (_activeFilter == 'Other') {
      return _addresses.where((a) => a.addressType == 'other').toList();
    }
    return _addresses;
  }

  void setFilter(String filter) {
    _activeFilter = filter;
    notifyListeners();
  }

  void selectAddress(AddressModel? address) {
    _selectedAddress = address;
    notifyListeners();
  }

  List<AddressModel> _enforceSingleDefault(
    List<AddressModel> list, {
    int? preferredDefaultId,
  }) {
    final defaults = list.where((a) => a.isDefault).toList();
    if (defaults.length <= 1) return list;

    final int keepId = (preferredDefaultId != null &&
            defaults.any((a) => a.id == preferredDefaultId))
        ? preferredDefaultId
        : defaults.first.id;

    return list
        .map((a) => a.isDefault && a.id != keepId
            ? a.copyWith(isDefault: false)
            : a)
        .toList();
  }

  Future<void> _clearOtherDefaults(
    List<AddressModel> previousDefaults, {
    int? exceptId,
  }) async {
    final toClear = previousDefaults
        .where((a) => a.isDefault && a.id != exceptId)
        .toList();
    if (toClear.isEmpty) return;

    await Future.wait(
      toClear.map(
        (addr) => _repo.updateAddress(
          addressId: addr.id,
          addressType: addr.addressType,
          landmark: addr.landmark,
          isDefault: false,
        ),
      ),
    );
  }

  Future<void> fetchAddresses({
    int? userId,
    int? preferredDefaultId,
  }) async {
    _isLoading = true;
    notifyListeners();

    try {
      final targetUserId =
          userId ?? await SessionManager().getLoggedInUserId() ?? 1;
      final list = await _repo.fetchAddresses(userId: targetUserId);
      _addresses = _enforceSingleDefault(
        list,
        preferredDefaultId: preferredDefaultId,
      );
      if (_selectedAddress == null && _addresses.isNotEmpty) {
        _selectedAddress = defaultAddress;
      }
    } catch (e) {
      debugPrint('[AddressViewModel] fetchAddresses error: $e');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<({bool success, String message, AddressModel? address})>
      createAddress({
    required String addressLine1,
    String addressLine2 = '',
    String landmark = '',
    required String city,
    required String state,
    required String postalCode,
    String country = 'India',
    String addressType = 'home',
    double? latitude,
    double? longitude,
    bool isDefault = false,
  }) async {
    _isSaving = true;
    notifyListeners();

    try {
      final targetUserId = await SessionManager().getLoggedInUserId() ?? 1;
      final previousDefaults =
          _addresses.where((a) => a.isDefault).toList();
      final result = await _repo.createAddress(
        userId: targetUserId,
        addressLine1: addressLine1,
        addressLine2: addressLine2,
        landmark: landmark,
        city: city,
        state: state,
        postalCode: postalCode,
        country: country,
        addressType: addressType,
        latitude: latitude,
        longitude: longitude,
        isDefault: isDefault,
      );

      if (result.success) {
        if (isDefault) {
          await _clearOtherDefaults(
            previousDefaults,
            exceptId: result.address?.id,
          );
        }
        // Refresh full address list so all views get updated instantly
        await fetchAddresses(
          userId: targetUserId,
          preferredDefaultId: isDefault ? result.address?.id : null,
        );
      }
      return result;
    } catch (e) {
      debugPrint('[AddressViewModel] createAddress error: $e');
      return (
        success: false,
        message: 'Error saving address: $e',
        address: null,
      );
    } finally {
      _isSaving = false;
      notifyListeners();
    }
  }

  Future<({bool success, String message, AddressModel? address})>
      updateAddress({
    required int addressId,
    required String addressType,
    required String landmark,
    required bool isDefault,
  }) async {
    _isSaving = true;
    notifyListeners();

    try {
      final targetUserId = await SessionManager().getLoggedInUserId() ?? 1;
      final previousDefaults =
          _addresses.where((a) => a.isDefault && a.id != addressId).toList();
      final result = await _repo.updateAddress(
        addressId: addressId,
        addressType: addressType,
        landmark: landmark,
        isDefault: isDefault,
      );

      if (result.success) {
        if (isDefault) {
          await _clearOtherDefaults(previousDefaults, exceptId: addressId);
        }
        await fetchAddresses(
          userId: targetUserId,
          preferredDefaultId: isDefault ? addressId : null,
        );
        if (_selectedAddress?.id == addressId) {
          try {
            _selectedAddress =
                _addresses.firstWhere((a) => a.id == addressId);
          } catch (_) {}
        }
      }
      return result;
    } catch (e) {
      debugPrint('[AddressViewModel] updateAddress error: $e');
      return (
        success: false,
        message: 'Error updating address: $e',
        address: null,
      );
    } finally {
      _isSaving = false;
      notifyListeners();
    }
  }

  Future<({bool success, String message})> deleteAddress(int id) async {
    try {
      final result = await _repo.deleteAddress(id);
      if (result.success || result.notFound) {
        _addresses.removeWhere((a) => a.id == id);
        if (_selectedAddress?.id == id) {
          _selectedAddress = defaultAddress;
        }
        notifyListeners();
        return (
          success: true,
          message: result.notFound
              ? 'Address was already deleted from server'
              : result.message,
        );
      }
      return (success: false, message: result.message);
    } catch (e) {
      debugPrint('[AddressViewModel] deleteAddress error: $e');
      return (success: false, message: 'Failed to delete address: $e');
    }
  }
}
