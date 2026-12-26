import 'dart:async';
import 'package:cooli/features/ecommerce/model/product_model.dart';
import 'package:cooli/features/ecommerce/model/cart_model.dart';
import 'package:cooli/features/ecommerce/model/order_model.dart';
import 'package:cooli/features/address/model/address_model.dart';
import 'package:cooli/features/ecommerce/repo/ecommerce_repo.dart';
import 'package:cooli/providers/view_model.dart';
import 'package:cooli/services/session_manager.dart';
import 'package:flutter/material.dart';

class EcommerceViewModel extends ViewModel {
  final EcommerceRepo _repo;

  EcommerceViewModel({EcommerceRepo? repo}) : _repo = repo ?? EcommerceRepo() {
    _liveCategories = _repo.getDefaultCategories();
    if (_liveCategories.isNotEmpty) {
      _selectedCategory = _liveCategories.first.name;
      _selectedCategoryId = _liveCategories.first.id;
    }
    loadProducts();
    loadCart();
  }

  List<ProductModel> _allProducts = [];
  List<ProductModel> _filteredProducts = [];
  List<ProductModel> get products => _filteredProducts;

  List<CategoryModel> _liveCategories = [];
  List<CategoryModel> get liveCategories => _liveCategories.isNotEmpty
      ? _liveCategories
      : _repo.getDefaultCategories();

  bool _isLoadingCategories = false;
  bool get isLoadingCategories => _isLoadingCategories;

  bool _isLoadingProducts = false;
  bool get isLoadingProducts => _isLoadingProducts;

  final Map<int, List<ProductModel>> _categoryCache = {};

  String _selectedCategory = 'Sand';
  String get selectedCategory => _selectedCategory;

  int? _selectedCategoryId = 1;
  int? get selectedCategoryId => _selectedCategoryId;

  List<String> get categories => _liveCategories.map((c) => c.name).toList();

  // Cart
  List<CartItemModel> _cartItems = [];
  List<CartItemModel> get cartItems => _cartItems;

  CartResponseModel? _cartResponse;
  CartResponseModel? get cartResponse => _cartResponse;

  bool _isLoadingCart = false;
  bool get isLoadingCart => _isLoadingCart;

  final Map<String, Timer> _qtyDebounceTimers = {};
  final Map<String, CartItemModel> _pendingQtyItems = {};
  final Map<String, int> _qtyRequestSeq = {};
  static const Duration _qtyDebounceDuration = Duration(milliseconds: 600);

  String _cartItemKey(CartItemModel item) =>
      '${item.id ?? item.productId ?? item.productName}';

  int get totalCartItems {
    if (_cartItems.isEmpty) return 0;
    return _cartItems.fold<int>(0, (sum, i) => sum + i.quantity);
  }

  int _productQuantity = 1;
  int get productQuantity => _productQuantity;

  // Checkout
  String _selectedPaymentMethod = 'Wallet';
  String get selectedPaymentMethod => _selectedPaymentMethod;

  int _checkoutStep = 3; // Step 3: Payment
  int get checkoutStep => _checkoutStep;

  // Delivery Address from Map (initially empty)
  String? _deliveryAddressTitle;
  String? _deliveryAddressSubtitle;
  String? _deliveryAddressFull;
  double? _deliveryLatitude;
  double? _deliveryLongitude;
  int? _deliveryAddressId;

  String? get deliveryAddressTitle => _deliveryAddressTitle;
  String? get deliveryAddressSubtitle => _deliveryAddressSubtitle;
  String? get deliveryAddressFull => _deliveryAddressFull;
  double? get deliveryLatitude => _deliveryLatitude;
  double? get deliveryLongitude => _deliveryLongitude;
  int? get deliveryAddressId => _deliveryAddressId;

  bool get hasDeliveryAddress =>
      _deliveryAddressTitle != null && _deliveryAddressTitle!.trim().isNotEmpty;

  OrderModel? _currentOrder;
  OrderModel? get currentOrder => _currentOrder;

  CartItemModel? _buyNowItem;
  CartItemModel? get buyNowItem => _buyNowItem;
  bool get isBuyNowMode => _buyNowItem != null;

  List<CartItemModel> get checkoutItems =>
      _buyNowItem != null ? [_buyNowItem!] : _cartItems;

  int get checkoutTotalItems =>
      _buyNowItem != null ? _buyNowItem!.quantity : totalCartItems;

  double get subtotal {
    if (_cartItems.isNotEmpty) {
      return _cartItems.fold(0.0, (sum, item) => sum + item.totalPrice);
    }
    return _cartResponse?.totalAmount ?? 0.0;
  }

  double get deliveryFee => _cartItems.isEmpty ? 0.0 : 250.0;
  double get totalAmount => subtotal + deliveryFee;

  double get checkoutSubtotal =>
      _buyNowItem != null ? _buyNowItem!.totalPrice : subtotal;
  double get checkoutDeliveryFee => checkoutItems.isEmpty ? 0.0 : 250.0;
  double get checkoutTotalAmount => checkoutSubtotal + checkoutDeliveryFee;

  void startBuyNow(ProductModel product, {int quantity = 1}) {
    final prodId = int.tryParse(product.id);
    _buyNowItem = CartItemModel(
      productId: prodId,
      productName: product.title,
      productImage: product.imageUrl,
      unitPrice: product.price,
      quantity: quantity,
      itemTotalPrice: product.price * quantity,
      product: product,
    );
    notifyListeners();
  }

  void clearBuyNow() {
    if (_buyNowItem != null) {
      _buyNowItem = null;
      notifyListeners();
    }
  }

  Future<void> loadCart({int? userId}) async {
    _isLoadingCart = true;
    notifyListeners();
    try {
      final resolvedUserId =
          userId ?? await SessionManager().getLoggedInUserId();
      if (resolvedUserId == null) {
        _cartResponse = null;
        _cartItems = [];
        return;
      }
      final response = await _repo.fetchCart(userId: resolvedUserId);
      if (response != null) {
        _cartResponse = response;
        _cartItems = response.items.where((i) => i.quantity > 0).toList();
      }
    } catch (e) {
      debugPrint('[EcommerceViewModel] loadCart error: $e');
    } finally {
      _isLoadingCart = false;
      notifyListeners();
    }
  }

  Future<void> loadCategories() async {
    _isLoadingCategories = true;
    notifyListeners();
    try {
      final cats = await _repo.fetchCategories();
      if (cats.isNotEmpty) {
        _liveCategories = cats;
        if (_selectedCategoryId == null ||
            !_liveCategories.any((c) => c.id == _selectedCategoryId)) {
          final first = _liveCategories.first;
          _selectedCategory = first.name;
          _selectedCategoryId = first.id;
          filterCategory(first.name, categoryId: first.id);
        }
      }
    } catch (e) {
      debugPrint('[EcommerceViewModel] loadCategories error: $e');
    } finally {
      _isLoadingCategories = false;
      notifyListeners();
    }
  }

  void loadProducts() async {
    _isLoadingProducts = true;
    _isLoadingCategories = true;
    _allProducts = _repo.getProducts();
    _filteredProducts = List.from(_allProducts);
    _liveCategories = _repo.getDefaultCategories();
    if (_selectedCategoryId == null && _liveCategories.isNotEmpty) {
      _selectedCategory = _liveCategories.first.name;
      _selectedCategoryId = _liveCategories.first.id;
    }
    notifyListeners();

    try {
      final cats = await _repo.fetchCategories();
      if (cats.isNotEmpty) {
        _liveCategories = cats;
        if (_selectedCategoryId == null ||
            !_liveCategories.any((c) => c.id == _selectedCategoryId)) {
          _selectedCategory = _liveCategories.first.name;
          _selectedCategoryId = _liveCategories.first.id;
        }
      }
    } catch (e) {
      debugPrint('[EcommerceViewModel] loadCategories error: $e');
    } finally {
      _isLoadingCategories = false;
      notifyListeners();
    }

    try {
      final live = await _repo.fetchProducts(categoryId: _selectedCategoryId);
      if (live.isNotEmpty) {
        if (_selectedCategoryId != null) {
          _categoryCache[_selectedCategoryId!] = live;
        }
        _filteredProducts = List.from(live);
      }
    } catch (e) {
      debugPrint('[EcommerceViewModel] loadProducts error: $e');
    } finally {
      _isLoadingProducts = false;
      notifyListeners();
    }
  }

  Future<void> filterCategory(String category, {int? categoryId}) async {
    int? effectiveId = categoryId;
    if (effectiveId == null) {
      final matches = _liveCategories.where(
        (c) => c.name.toLowerCase() == category.toLowerCase(),
      );
      if (matches.isNotEmpty) {
        effectiveId = matches.first.id;
      } else if (_liveCategories.isNotEmpty) {
        effectiveId = _liveCategories.first.id;
      }
    }

    _selectedCategory = category;
    _selectedCategoryId = effectiveId;

    // Specific category selected: show cached list if available immediately
    if (effectiveId != null && _categoryCache.containsKey(effectiveId)) {
      _filteredProducts = List.from(_categoryCache[effectiveId]!);
      _isLoadingProducts = false;
      notifyListeners();
    } else {
      _isLoadingProducts = true;
      notifyListeners();
    }

    try {
      // Call API: GET https://coolie.pythonanywhere.com/api/products/?category_id=$categoryId
      final liveCategoryProducts =
          await _repo.fetchProducts(categoryId: effectiveId);
      if (effectiveId != null) {
        _categoryCache[effectiveId] = liveCategoryProducts;
      }
      if (_selectedCategoryId == effectiveId) {
        _filteredProducts = List.from(liveCategoryProducts);
      }
    } catch (e) {
      debugPrint('[EcommerceViewModel] filterCategory $effectiveId error: $e');
    } finally {
      if (_selectedCategoryId == effectiveId) {
        _isLoadingProducts = false;
      }
      notifyListeners();
    }
  }

  void searchProducts(String query, {bool withinSelectedCategory = false}) {
    final q = query.trim().toLowerCase();
    final List<ProductModel>? categoryItems = (_selectedCategoryId != null &&
            _categoryCache.containsKey(_selectedCategoryId!))
        ? _categoryCache[_selectedCategoryId!]
        : null;

    if (q.isEmpty) {
      if (categoryItems != null) {
        _filteredProducts = List.from(categoryItems);
      } else {
        _filteredProducts = List.from(_allProducts);
      }
      notifyListeners();
      return;
    }

    final List<ProductModel> source;
    if (withinSelectedCategory) {
      if (categoryItems != null) {
        source = categoryItems;
      } else {
        final selectedLower = _selectedCategory.trim().toLowerCase();
        source = _allProducts
            .where((p) => p.category.toLowerCase() == selectedLower)
            .toList();
      }
    } else {
      source = _allProducts.isNotEmpty ? _allProducts : _filteredProducts;
    }

    _filteredProducts = source.where((p) {
      if (withinSelectedCategory) {
        return p.title.toLowerCase().contains(q);
      }
      return p.title.toLowerCase().contains(q) ||
          p.category.toLowerCase().contains(q);
    }).toList();
    notifyListeners();
  }

  void setProductQuantity(int quantity) {
    if (quantity >= 1) {
      _productQuantity = quantity;
      notifyListeners();
    }
  }

  Future<bool> addToCart(ProductModel product, {int quantity = 1}) async {
    final prodId = int.tryParse(product.id);
    if (prodId == null || prodId <= 0) {
      debugPrint('[EcommerceViewModel] addToCart invalid product id: ${product.id}');
      return false;
    }

    final userId = await SessionManager().getLoggedInUserId() ??
        await SessionManager().getUserId(fallback: 1);

    final existingIndex = _cartItems.indexWhere(
      (item) =>
          item.productId?.toString() == product.id ||
          item.product.id == product.id,
    );
    int? prevQuantity;
    double? prevItemTotal;
    CartItemModel? addedTempItem;
    if (existingIndex >= 0) {
      prevQuantity = _cartItems[existingIndex].quantity;
      prevItemTotal = _cartItems[existingIndex].itemTotalPrice;
      _cartItems[existingIndex].quantity += quantity;
      _cartItems[existingIndex].itemTotalPrice =
          _cartItems[existingIndex].unitPrice *
              _cartItems[existingIndex].quantity;
    } else {
      addedTempItem = CartItemModel(
        productId: prodId,
        productName: product.title,
        productImage: product.imageUrl,
        unitPrice: product.price,
        quantity: quantity,
        itemTotalPrice: product.price * quantity,
        product: product,
      );
      _cartItems.add(addedTempItem);
    }
    notifyListeners();

    void revertOptimistic() {
      if (existingIndex >= 0 &&
          existingIndex < _cartItems.length &&
          prevQuantity != null) {
        _cartItems[existingIndex].quantity = prevQuantity;
        _cartItems[existingIndex].itemTotalPrice = prevItemTotal;
      } else if (addedTempItem != null) {
        _cartItems.remove(addedTempItem);
      }
      notifyListeners();
    }

    try {
      final added = await _repo.addToCart(
        userId: userId,
        productId: prodId,
        quantity: quantity,
      );
      if (!added) {
        revertOptimistic();
        return false;
      }
      // Refresh cart directly from backend API: /cart/?user_id=$userId
      await loadCart(userId: userId);
      return true;
    } catch (e) {
      debugPrint('[EcommerceViewModel] addToCart API sync error: $e');
      revertOptimistic();
      return false;
    }
  }

  Future<void> updateCartItemQuantity(CartItemModel item, int delta) async {
    final int newQuantity = item.quantity + delta;
    final key = _cartItemKey(item);

    if (newQuantity <= 0) {
      _qtyDebounceTimers.remove(key)?.cancel();
      _pendingQtyItems.remove(key);
      await removeCartItem(item);
      return;
    }

    // Update UI immediately without firing an API call on every rapid tap
    item.quantity = newQuantity;
    item.itemTotalPrice = item.unitPrice * newQuantity;
    notifyListeners();

    _qtyDebounceTimers.remove(key)?.cancel();
    _pendingQtyItems[key] = item;
    _qtyDebounceTimers[key] = Timer(_qtyDebounceDuration, () {
      _commitQuantityUpdate(key);
    });
  }

  Future<bool> _commitQuantityUpdate(String key) async {
    _qtyDebounceTimers.remove(key)?.cancel();
    final item = _pendingQtyItems.remove(key);
    if (item == null) return true;

    final int targetQty = item.quantity;
    final int seq = (_qtyRequestSeq[key] ?? 0) + 1;
    _qtyRequestSeq[key] = seq;

    try {
      if (item.id != null && item.id! > 0) {
        final success = await _repo.updateCartItemQuantity(
          itemId: item.id!,
          quantity: targetQty,
        );
        debugPrint(
            '[EcommerceViewModel] debounced updateCartItemQuantity ($targetQty) PUT success: $success');
      } else {
        final userId = await SessionManager().getUserId(fallback: 1);
        final prodId = item.productId ?? int.tryParse(item.product.id) ?? 1;
        await _repo.addToCart(
          userId: userId,
          productId: prodId,
          quantity: targetQty,
        );
      }
      // Only refresh from server if user is not still tapping
      if (_qtyDebounceTimers.isEmpty && _qtyRequestSeq[key] == seq) {
        await loadCart();
      }
      return true;
    } catch (e) {
      debugPrint('[EcommerceViewModel] _commitQuantityUpdate API error: $e');
      return false;
    }
  }

  Future<void> flushPendingQuantityUpdates() async {
    if (_pendingQtyItems.isEmpty) return;
    final keys = _pendingQtyItems.keys.toList();
    for (final key in keys) {
      await _commitQuantityUpdate(key);
    }
  }

  Future<bool> setCartItemQuantity(CartItemModel item, int newQuantity) async {
    final key = _cartItemKey(item);
    _qtyDebounceTimers.remove(key)?.cancel();
    _pendingQtyItems.remove(key);

    if (newQuantity <= 0) {
      await removeCartItem(item);
      return true;
    }

    item.quantity = newQuantity;
    item.itemTotalPrice = item.unitPrice * newQuantity;
    notifyListeners();

    _pendingQtyItems[key] = item;
    return _commitQuantityUpdate(key);
  }

  Future<void> removeCartItem(CartItemModel item) async {
    final key = _cartItemKey(item);
    _qtyDebounceTimers.remove(key)?.cancel();
    _pendingQtyItems.remove(key);
    try {
      if (item.id != null && item.id! > 0) {
        await _repo.removeCartItem(itemId: item.id!);
      }
      _cartItems.remove(item);
      if (_cartItems.isEmpty) {
        _cartResponse = null;
      }
      notifyListeners();
      if (item.id != null && item.id! > 0) {
        await loadCart();
      }
    } catch (e) {
      debugPrint('[EcommerceViewModel] removeCartItem error: $e');
      _cartItems.remove(item);
      if (_cartItems.isEmpty) {
        _cartResponse = null;
      }
      notifyListeners();
    }
  }

  @override
  void dispose() {
    for (final timer in _qtyDebounceTimers.values) {
      timer.cancel();
    }
    _qtyDebounceTimers.clear();
    _pendingQtyItems.clear();
    super.dispose();
  }

  Future<void> setDeliveryAddress({
    required String title,
    String? subtitle,
    double? latitude,
    double? longitude,
    int? addressId,
  }) async {
    _deliveryAddressTitle = title;
    _deliveryAddressSubtitle = subtitle;
    _deliveryAddressFull = (subtitle != null && subtitle.trim().isNotEmpty)
        ? '$title, $subtitle'
        : title;
    _deliveryLatitude = latitude;
    _deliveryLongitude = longitude;
    if (addressId != null) {
      _deliveryAddressId = addressId;
      notifyListeners();
      return;
    }
    notifyListeners();

    // Auto-sync address to backend /api/addresses/
    try {
      final userId = await SessionManager().getUserId(fallback: 1);
      final newId = await _repo.createAddress(
        userId: userId,
        addressLine1: _deliveryAddressFull ?? title,
        latitude: latitude,
        longitude: longitude,
      );
      if (newId != null) {
        _deliveryAddressId = newId;
        notifyListeners();
      }
    } catch (e) {
      debugPrint('[EcommerceViewModel] setDeliveryAddress API sync error: $e');
    }
  }

  void selectSavedAddress(AddressModel address) {
    _deliveryAddressTitle = address.addressLine1;
    _deliveryAddressSubtitle = address.formattedAddress != address.addressLine1
        ? '${address.city}, ${address.state} - ${address.postalCode}'
        : null;
    _deliveryAddressFull = address.formattedAddress;
    _deliveryLatitude = address.latitude;
    _deliveryLongitude = address.longitude;
    _deliveryAddressId = address.id;
    notifyListeners();
  }

  void clearDeliveryAddress() {
    _deliveryAddressTitle = null;
    _deliveryAddressSubtitle = null;
    _deliveryAddressFull = null;
    _deliveryLatitude = null;
    _deliveryLongitude = null;
    _deliveryAddressId = null;
    notifyListeners();
  }

  bool _isPlacingOrder = false;
  bool get isPlacingOrder => _isPlacingOrder;

  Future<bool> placeOrder({int? addressId, String? paymentMethod}) async {
    _isPlacingOrder = true;
    notifyListeners();
    try {
      final userId = await SessionManager().getUserId(fallback: 1);
      final effectiveAddressId = addressId ?? _deliveryAddressId ?? 1;
      final method = paymentMethod ?? _selectedPaymentMethod;

      if (_buyNowItem != null) {
        final buyNow = _buyNowItem!;
        final buyNowProdId =
            buyNow.productId ?? int.tryParse(buyNow.product.id);
        if (buyNowProdId == null || buyNowProdId <= 0) {
          return false;
        }

        await flushPendingQuantityUpdates();

        // Snapshot existing server cart items so we can restore them after Buy Now
        final existingCart = await _repo.fetchCart(userId: userId);
        final savedCartItems = (existingCart?.items ?? const <CartItemModel>[])
            .where((item) => item.quantity > 0)
            .toList();

        OrderModel? createdOrder;
        try {
          // Temporarily clear server cart so POST /orders/ only includes the Buy Now item
          for (final item in savedCartItems) {
            if (item.id != null && item.id! > 0) {
              await _repo.removeCartItem(itemId: item.id!);
            }
          }

          final addedBuyNow = await _repo.addToCart(
            userId: userId,
            productId: buyNowProdId,
            quantity: buyNow.quantity,
          );

          if (addedBuyNow) {
            createdOrder = await _repo.createOrder(
              userId: userId,
              addressId: effectiveAddressId,
              paymentMethod: method,
            );
          }

          // If order creation failed, remove the temporary Buy Now item before restoring cart
          if (createdOrder == null) {
            final tempCart = await _repo.fetchCart(userId: userId);
            for (final item in tempCart?.items ?? const <CartItemModel>[]) {
              if (item.id != null && item.id! > 0) {
                await _repo.removeCartItem(itemId: item.id!);
              }
            }
          }
        } finally {
          // Restore the user's original cart items
          for (final item in savedCartItems) {
            final prodId = item.productId ?? int.tryParse(item.product.id);
            if (prodId != null && prodId > 0) {
              await _repo.addToCart(
                userId: userId,
                productId: prodId,
                quantity: item.quantity,
              );
            }
          }
          await loadCart(userId: userId);
        }

        if (createdOrder != null) {
          _buyNowItem = null;
          _currentOrder = createdOrder;
          final fetchedOrders =
              await fetchUserOrders(userId: userId, silent: true);
          if (fetchedOrders.isNotEmpty) {
            final matched = fetchedOrders.where((o) =>
                (createdOrder!.numericId != null &&
                    o.numericId == createdOrder.numericId) ||
                o.orderId == createdOrder!.orderId);
            _currentOrder = matched.isNotEmpty
                ? matched.first
                : (createdOrder.numericId == null
                    ? fetchedOrders.first
                    : createdOrder);
          }
          return true;
        }
        return false;
      }

      final createdOrder = await _repo.createOrder(
        userId: userId,
        addressId: effectiveAddressId,
        paymentMethod: method,
      );
      if (createdOrder != null) {
        _currentOrder = createdOrder;
        _cartItems.clear();
        _cartResponse = null;
        final fetchedOrders =
            await fetchUserOrders(userId: userId, silent: true);
        if (fetchedOrders.isNotEmpty) {
          final matched = fetchedOrders.where((o) =>
              (createdOrder.numericId != null &&
                  o.numericId == createdOrder.numericId) ||
              o.orderId == createdOrder.orderId);
          _currentOrder = matched.isNotEmpty
              ? matched.first
              : (createdOrder.numericId == null
                  ? fetchedOrders.first
                  : createdOrder);
        }
        await loadCart();
        return true;
      }
      return false;
    } catch (e) {
      debugPrint('[EcommerceViewModel] placeOrder error: $e');
      return false;
    } finally {
      _isPlacingOrder = false;
      notifyListeners();
    }
  }

  void setPaymentMethod(String method) {
    _selectedPaymentMethod = method;
    notifyListeners();
  }

  void setCheckoutStep(int step) {
    _checkoutStep = step;
    notifyListeners();
  }

  // --- Orders State Management ---
  List<OrderModel> _orders = [];
  List<OrderModel> get orders => _orders;

  bool _isLoadingOrders = false;
  bool get isLoadingOrders => _isLoadingOrders;

  String _orderFilter = 'All'; // 'All', 'Pending', 'In Transit', 'Completed'
  String get orderFilter => _orderFilter;

  List<OrderModel> get filteredOrders {
    if (_orderFilter == 'Pending') {
      return _orders.where((o) {
        final s = o.status.toLowerCase().trim();
        return s == 'pending' ||
            s == 'placed' ||
            s == 'confirmed' ||
            s == 'processing';
      }).toList();
    } else if (_orderFilter == 'In Transit') {
      return _orders.where((o) {
        final s = o.status.toLowerCase().trim();
        return s == 'in_transit' ||
            s == 'in transit' ||
            s == 'shipped' ||
            s == 'dispatched' ||
            s == 'packed' ||
            s == 'out_for_delivery' ||
            s == 'out for delivery';
      }).toList();
    } else if (_orderFilter == 'Completed') {
      return _orders.where((o) {
        final s = o.status.toLowerCase().trim();
        return s == 'delivered' || s == 'completed';
      }).toList();
    }
    return _orders;
  }

  void setOrderFilter(String filter) {
    _orderFilter = filter;
    notifyListeners();
  }

  Future<List<OrderModel>> fetchUserOrders({
    int? userId,
    bool silent = false,
  }) async {
    if (!silent) {
      _isLoadingOrders = true;
      notifyListeners();
    }

    try {
      final targetUserId =
          userId ?? await SessionManager().getLoggedInUserId() ?? 1;
      final fetched = await _repo.fetchOrders(userId: targetUserId);
      _orders = fetched;
      if (_currentOrder != null && fetched.isNotEmpty) {
        final matched = fetched.where((o) =>
            (_currentOrder!.numericId != null &&
                o.numericId == _currentOrder!.numericId) ||
            o.orderId == _currentOrder!.orderId);
        if (matched.isNotEmpty) {
          _currentOrder = matched.first;
        }
      }
      return fetched;
    } catch (e) {
      debugPrint('[EcommerceViewModel] fetchUserOrders error: $e');
      return [];
    } finally {
      if (!silent) {
        _isLoadingOrders = false;
      }
      notifyListeners();
    }
  }

  OrderTrackingModel? _trackedOrder;
  OrderTrackingModel? get trackedOrder => _trackedOrder;

  bool _isLoadingTracking = false;
  bool get isLoadingTracking => _isLoadingTracking;

  Future<OrderTrackingModel?> trackOrder({
    required String orderId,
    bool silent = false,
  }) async {
    if (!silent) {
      _isLoadingTracking = true;
      notifyListeners();
    }
    try {
      final result = await _repo.trackOrder(orderId: orderId);
      if (result != null) {
        _trackedOrder = result;
      }
      return result;
    } catch (e) {
      debugPrint('[EcommerceViewModel] trackOrder error: $e');
      return null;
    } finally {
      if (!silent) {
        _isLoadingTracking = false;
      }
      notifyListeners();
    }
  }
}
