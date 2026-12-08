class BlackbuckBidModel {
  final String id;
  final String transporterName;
  final double rating;
  final int reviewsCount;
  final String price;
  final String vehicleType;
  final String eta;
  final String imagePath;
  final String driverName;
  final String driverPhone;
  final String truckNumber;
  final String insuranceStatus;
  final int tripsCompleted;
  final String status;

  const BlackbuckBidModel({
    required this.id,
    required this.transporterName,
    required this.rating,
    required this.reviewsCount,
    required this.price,
    required this.vehicleType,
    required this.eta,
    required this.imagePath,
    required this.driverName,
    required this.driverPhone,
    required this.truckNumber,
    this.insuranceStatus = 'Verified & Insured',
    this.tripsCompleted = 0,
    this.status = 'pending',
  });

  factory BlackbuckBidModel.fromJson(Map<String, dynamic> json) {
    final rawAmount = json['bid_amount']?.toString() ?? '0';
    final parsedAmt = double.tryParse(rawAmount);
    final formattedPrice = parsedAmt != null
        ? '₹${parsedAmt.toStringAsFixed(0).replaceAllMapped(RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'), (m) => '${m[1]},')}'
        : '₹$rawAmount';

    final truckType = json['truck_type']?.toString() ?? '';
    final lowerType = truckType.toLowerCase();
    String imagePath = 'assets/images/dash_blackbuck_clean.png';
    if (lowerType.contains('container')) {
      imagePath = 'assets/images/splash_truck_clean.png';
    } else if (lowerType.contains('tipper')) {
      imagePath = 'assets/images/lorry_3d.png';
    } else if (lowerType.contains('flatbed') || lowerType.contains('trailer')) {
      imagePath = 'assets/images/truck_3d.png';
    } else if (lowerType.contains('open')) {
      imagePath = 'assets/images/cooli_truck_exact.png';
    }

    final etaHours = json['eta_hours'];
    final etaStr = etaHours != null && etaHours.toString().isNotEmpty
        ? 'ETA: ${etaHours}h'
        : '';

    return BlackbuckBidModel(
      id: json['id']?.toString() ?? '',
      transporterName: json['transporter_name']?.toString() ?? '',
      rating: double.tryParse(json['transporter_rating']?.toString() ?? '') ?? 0.0,
      reviewsCount: int.tryParse(json['transporter_rating_count']?.toString() ?? '') ?? 0,
      price: formattedPrice,
      vehicleType: truckType,
      eta: etaStr,
      imagePath: imagePath,
      driverName: json['driver_name']?.toString() ?? '',
      driverPhone: json['driver_mobile_number']?.toString() ?? '',
      truckNumber: json['truck_number']?.toString() ?? '',
      tripsCompleted: int.tryParse(json['trips_completed']?.toString() ?? '') ?? 0,
      status: json['status']?.toString() ?? 'pending',
    );
  }
}
