enum OrderStatus {
  placed,
  confirmed,
  packed,
  outForDelivery,
  delivered,
  pending,
  cancelled,
}

class OrderTimelineStep {
  final String title;
  final String time;
  final bool isCompleted;
  final bool isCurrent;

  const OrderTimelineStep({
    required this.title,
    required this.time,
    required this.isCompleted,
    this.isCurrent = false,
  });
}

class OrderAddressDetails {
  final int id;
  final int user;
  final String addressType;
  final String addressLine1;
  final String addressLine2;
  final String landmark;
  final String city;
  final String state;
  final String postalCode;
  final String country;
  final double? latitude;
  final double? longitude;
  final bool isDefault;

  const OrderAddressDetails({
    required this.id,
    required this.user,
    this.addressType = 'home',
    required this.addressLine1,
    this.addressLine2 = '',
    this.landmark = '',
    required this.city,
    required this.state,
    required this.postalCode,
    this.country = 'India',
    this.latitude,
    this.longitude,
    this.isDefault = false,
  });

  String get fullAddress {
    final parts = [
      addressLine1,
      if (addressLine2.isNotEmpty) addressLine2,
      if (landmark.isNotEmpty) landmark,
      city,
      if (state.isNotEmpty) state,
      if (postalCode.isNotEmpty) postalCode,
    ];
    return parts.where((p) => p.trim().isNotEmpty).join(', ');
  }

  factory OrderAddressDetails.fromJson(Map<String, dynamic> json) {
    return OrderAddressDetails(
      id: int.tryParse(json['id']?.toString() ?? '') ?? 0,
      user: int.tryParse(json['user']?.toString() ?? '') ?? 0,
      addressType: json['address_type']?.toString() ?? 'home',
      addressLine1: json['address_line1']?.toString() ?? '',
      addressLine2: json['address_line2']?.toString() ?? '',
      landmark: json['landmark']?.toString() ?? '',
      city: json['city']?.toString() ?? '',
      state: json['state']?.toString() ?? '',
      postalCode: json['postal_code']?.toString() ?? '',
      country: json['country']?.toString() ?? 'India',
      latitude: double.tryParse(json['latitude']?.toString() ?? ''),
      longitude: double.tryParse(json['longitude']?.toString() ?? ''),
      isDefault: json['is_default'] == true,
    );
  }
}

class OrderItemModel {
  final int id;
  final int order;
  final int? productId;
  final String productName;
  final double unitPrice;
  final int quantity;
  final double totalPrice;
  final DateTime? createdAt;

  const OrderItemModel({
    required this.id,
    required this.order,
    this.productId,
    required this.productName,
    required this.unitPrice,
    required this.quantity,
    required this.totalPrice,
    this.createdAt,
  });

  factory OrderItemModel.fromJson(Map<String, dynamic> json) {
    return OrderItemModel(
      id: int.tryParse(json['id']?.toString() ?? '') ?? 0,
      order: int.tryParse(json['order']?.toString() ?? '') ?? 0,
      productId: int.tryParse(json['product']?.toString() ?? ''),
      productName: json['product_name']?.toString() ?? 'Item',
      unitPrice: double.tryParse(json['unit_price']?.toString() ?? '') ?? 0.0,
      quantity: int.tryParse(json['quantity']?.toString() ?? '') ?? 1,
      totalPrice: double.tryParse(json['total_price']?.toString() ?? '') ?? 0.0,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString())
          : null,
    );
  }
}

class OrderModel {
  final int? numericId;
  final int? userId;
  final String orderId;
  final String status;
  final String paymentStatus;
  final int? deliveryAddressId;
  final OrderAddressDetails? deliveryAddressDetails;
  final double subtotal;
  final double deliveryCharge;
  final double discountAmount;
  final double totalAmount;
  final String notes;
  final List<OrderItemModel> items;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  // Legacy compatibility fields
  final String? _legacyId;
  final double? _legacyDeliveryFee;
  final String? _legacyAddress;
  final String? _legacyPaymentMethod;
  final String? _legacyEstimatedDelivery;

  String get id => _legacyId ?? orderId;
  double get deliveryFee => _legacyDeliveryFee ?? deliveryCharge;
  String get address =>
      _legacyAddress ??
      (deliveryAddressDetails?.fullAddress.isNotEmpty == true
          ? deliveryAddressDetails!.fullAddress
          : 'Address provided upon dispatch');
  String get paymentMethod => _legacyPaymentMethod ?? paymentStatus.toUpperCase();
  String get estimatedDelivery => _legacyEstimatedDelivery ?? '1-2 Days';

  int get trackingStage {
    final normalized =
        status.toLowerCase().trim().replaceAll('-', '_').replaceAll(' ', '_');
    if (normalized == 'delivered' || normalized == 'completed') {
      return 4;
    }
    if (normalized == 'out_for_delivery' ||
        normalized == 'shipped' ||
        normalized == 'dispatched' ||
        normalized == 'in_transit') {
      return 3;
    }
    if (normalized == 'processing' ||
        normalized == 'confirmed' ||
        normalized == 'packed' ||
        normalized == 'in_progress' ||
        normalized == 'accepted') {
      return 2;
    }
    return 1;
  }

  String _formatStepTime(DateTime? dt, {required String fallback}) {
    if (dt == null) return fallback;
    final local = dt.toLocal();
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final hour12 = local.hour % 12 == 0 ? 12 : local.hour % 12;
    final amPm = local.hour >= 12 ? 'PM' : 'AM';
    final minute = local.minute.toString().padLeft(2, '0');
    return '${local.day} ${months[local.month - 1]}, $hour12:$minute $amPm';
  }

  List<OrderTimelineStep> get steps {
    final stage = trackingStage;
    return [
      OrderTimelineStep(
        title: 'Order Placed',
        time: _formatStepTime(createdAt, fallback: 'Placed'),
        isCompleted: true,
      ),
      OrderTimelineStep(
        title: 'Processing',
        time: stage > 2
            ? 'Completed'
            : stage == 2
                ? _formatStepTime(updatedAt, fallback: 'In Progress')
                : 'Pending',
        isCompleted: stage >= 2,
      ),
      OrderTimelineStep(
        title: 'Out for Delivery',
        time: stage > 3
            ? 'Completed'
            : stage == 3
                ? _formatStepTime(updatedAt, fallback: 'On the way')
                : 'Pending',
        isCompleted: stage >= 3,
      ),
      OrderTimelineStep(
        title: 'Delivered',
        time: stage >= 4
            ? _formatStepTime(updatedAt, fallback: 'Delivered')
            : 'Pending',
        isCompleted: stage >= 4,
      ),
    ];
  }

  const OrderModel({
    this.numericId,
    this.userId,
    String? orderId,
    String? id,
    this.status = 'pending',
    this.paymentStatus = 'paid',
    this.deliveryAddressId,
    this.deliveryAddressDetails,
    required this.subtotal,
    double? deliveryFee,
    this.deliveryCharge = 50.0,
    this.discountAmount = 0.0,
    required this.totalAmount,
    this.notes = '',
    this.items = const [],
    this.createdAt,
    this.updatedAt,
    String? address,
    String? paymentMethod,
    String? estimatedDelivery,
    List<OrderTimelineStep>? steps,
  })  : orderId = orderId ?? id ?? 'ORD-001',
        _legacyId = id,
        _legacyDeliveryFee = deliveryFee,
        _legacyAddress = address,
        _legacyPaymentMethod = paymentMethod,
        _legacyEstimatedDelivery = estimatedDelivery;

  factory OrderModel.fromJson(Map<String, dynamic> json) {
    final rawId = int.tryParse(json['id']?.toString() ?? '');
    final rawUser = int.tryParse(json['user']?.toString() ?? '');
    final orderId =
        json['order_id']?.toString() ?? 'ORD-${json['id'] ?? '2026-001'}';
    final status = json['status']?.toString().toLowerCase() ?? 'pending';
    final paymentStatus =
        json['payment_status']?.toString().toLowerCase() ?? 'paid';
    final deliveryAddressId =
        int.tryParse(json['delivery_address']?.toString() ?? '');

    OrderAddressDetails? addressDetails;
    if (json['delivery_address_details'] is Map<String, dynamic>) {
      addressDetails = OrderAddressDetails.fromJson(
          json['delivery_address_details'] as Map<String, dynamic>);
    } else if (json['delivery_address_details'] is Map) {
      addressDetails = OrderAddressDetails.fromJson(
          Map<String, dynamic>.from(json['delivery_address_details'] as Map));
    }

    final subtotal = double.tryParse(json['subtotal']?.toString() ?? '') ?? 0.0;
    final deliveryCharge =
        double.tryParse(json['delivery_charge']?.toString() ?? '') ?? 50.0;
    final discountAmount =
        double.tryParse(json['discount_amount']?.toString() ?? '') ?? 0.0;
    final totalAmount =
        double.tryParse(json['total_amount']?.toString() ?? '') ??
            (subtotal + deliveryCharge - discountAmount);
    final notes = json['notes']?.toString() ?? '';

    final items = <OrderItemModel>[];
    if (json['items'] is List) {
      for (final it in (json['items'] as List)) {
        if (it is Map<String, dynamic>) {
          items.add(OrderItemModel.fromJson(it));
        } else if (it is Map) {
          items.add(OrderItemModel.fromJson(Map<String, dynamic>.from(it)));
        }
      }
    }

    DateTime? createdAt;
    if (json['created_at'] != null) {
      createdAt = DateTime.tryParse(json['created_at'].toString());
    }

    DateTime? updatedAt;
    if (json['updated_at'] != null) {
      updatedAt = DateTime.tryParse(json['updated_at'].toString());
    }

    return OrderModel(
      numericId: rawId,
      userId: rawUser,
      orderId: orderId,
      status: status,
      paymentStatus: paymentStatus,
      deliveryAddressId: deliveryAddressId,
      deliveryAddressDetails: addressDetails,
      subtotal: subtotal,
      deliveryCharge: deliveryCharge,
      discountAmount: discountAmount,
      totalAmount: totalAmount,
      notes: notes,
      items: items,
      createdAt: createdAt,
      updatedAt: updatedAt,
    );
  }
}

class OrderTrackingStepModel {
  final String key;
  final String status;
  final String date;
  final String time;
  final bool completed;

  const OrderTrackingStepModel({
    required this.key,
    required this.status,
    required this.date,
    required this.time,
    required this.completed,
  });

  factory OrderTrackingStepModel.fromJson(Map<String, dynamic> json) {
    return OrderTrackingStepModel(
      key: json['key']?.toString() ?? '',
      status: json['status']?.toString() ?? '',
      date: json['date']?.toString() ?? '',
      time: json['time']?.toString() ?? '',
      completed: json['completed'] == true,
    );
  }

  String get formattedDateTime {
    final d = date.trim();
    final t = time.trim();
    if (d.isNotEmpty && t.isNotEmpty) return '$d, $t';
    if (d.isNotEmpty) return d;
    if (t.isNotEmpty) return t;
    return 'Pending';
  }
}

class OrderTrackingModel {
  final String orderId;
  final int? id;
  final String currentStatus;
  final String status;
  final String statusDisplay;
  final String paymentStatus;
  final String paymentStatusDisplay;
  final List<OrderTrackingStepModel> statusHistory;
  final String expectedDelivery;
  final String expectedDeliveryTime;
  final double totalAmount;

  const OrderTrackingModel({
    required this.orderId,
    this.id,
    required this.currentStatus,
    required this.status,
    required this.statusDisplay,
    required this.paymentStatus,
    required this.paymentStatusDisplay,
    required this.statusHistory,
    required this.expectedDelivery,
    required this.expectedDeliveryTime,
    required this.totalAmount,
  });

  factory OrderTrackingModel.fromJson(Map<String, dynamic> json) {
    final history = <OrderTrackingStepModel>[];
    if (json['status_history'] is List) {
      for (final item in json['status_history'] as List) {
        if (item is Map) {
          history.add(
            OrderTrackingStepModel.fromJson(Map<String, dynamic>.from(item)),
          );
        }
      }
    }

    return OrderTrackingModel(
      orderId: json['order_id']?.toString() ?? '',
      id: int.tryParse(json['id']?.toString() ?? ''),
      currentStatus: (json['current_status'] ?? json['status'] ?? '')
          .toString()
          .toLowerCase(),
      status: json['status']?.toString().toLowerCase() ?? '',
      statusDisplay: json['status_display']?.toString() ?? '',
      paymentStatus: json['payment_status']?.toString().toLowerCase() ?? '',
      paymentStatusDisplay: json['payment_status_display']?.toString() ?? '',
      statusHistory: history,
      expectedDelivery: json['expected_delivery']?.toString() ?? '',
      expectedDeliveryTime: json['expected_delivery_time']?.toString() ?? '',
      totalAmount:
          double.tryParse(json['total_amount']?.toString() ?? '') ?? 0.0,
    );
  }

  List<OrderTimelineStep> toTimelineSteps() {
    final normalizedCurrent = currentStatus.trim().toLowerCase();
    return statusHistory.map((item) {
      final isCurrent = !item.completed &&
          item.key.trim().toLowerCase() == normalizedCurrent;
      return OrderTimelineStep(
        title: item.status,
        time: item.formattedDateTime,
        isCompleted: item.completed,
        isCurrent: isCurrent,
      );
    }).toList();
  }

  String get formattedEstimatedDelivery {
    final d = expectedDelivery.trim();
    final t = expectedDeliveryTime.trim();
    if (d.isNotEmpty && t.isNotEmpty) return '$d, $t';
    if (d.isNotEmpty) return d;
    if (t.isNotEmpty) return t;
    return '1-2 Days';
  }
}
