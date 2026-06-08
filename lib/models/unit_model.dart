import 'package:cloud_firestore/cloud_firestore.dart';

class UnitModel {
  final String id;
  final String locationId;
  final String locationName;
  final String name;
  final String? description;
  final double price;
  final int paymentDueDay;
  final int orderIndex;
  final String? currentResidentId;
  final String? currentResidentName;

  bool get isOccupied =>
      currentResidentId != null && currentResidentId!.isNotEmpty;
  bool get isAvailable => !isOccupied;

  const UnitModel({
    required this.id,
    required this.locationId,
    required this.locationName,
    required this.name,
    this.description,
    this.price = 0.0,
    this.paymentDueDay = 1,
    this.orderIndex = 0,
    this.currentResidentId,
    this.currentResidentName,
  });

  factory UnitModel.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    return UnitModel(
      id: doc.id,
      locationId: data['locationId']?.toString() ?? '',
      locationName: data['locationName']?.toString() ?? '',
      name: data['name']?.toString() ?? 'Sin Nombre',
      description: data['description']?.toString(),
      price: (data['price'] as num?)?.toDouble() ?? 0.0,
      paymentDueDay: (data['paymentDueDay'] as num?)?.toInt() ?? 1,
      orderIndex: (data['orderIndex'] as num?)?.toInt() ?? 999,
      currentResidentId: data['currentResidentId']?.toString(),
      currentResidentName: data['currentResidentName']?.toString(),
    );
  }

  factory UnitModel.fromMap(Map<String, dynamic> data, String documentId) {
    return UnitModel(
      id: documentId,
      locationId: data['locationId']?.toString() ?? '',
      locationName: data['locationName']?.toString() ?? '',
      name: data['name']?.toString() ?? 'Sin Nombre',
      description: data['description']?.toString(),
      price: (data['price'] as num?)?.toDouble() ?? 0.0,
      paymentDueDay: (data['paymentDueDay'] as num?)?.toInt() ?? 1,
      orderIndex: (data['orderIndex'] as num?)?.toInt() ?? 999,
      currentResidentId: data['currentResidentId']?.toString(),
      currentResidentName: data['currentResidentName']?.toString(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'locationId': locationId,
      'locationName': locationName,
      'name': name,
      'description': description,
      'price': price,
      'paymentDueDay': paymentDueDay,
      'orderIndex': orderIndex,
      'currentResidentId': currentResidentId,
      'currentResidentName': currentResidentName,
    };
  }

  UnitModel copyWith({
    String? id,
    String? locationId,
    String? locationName,
    String? name,
    String? description,
    double? price,
    int? paymentDueDay,
    int? orderIndex,
    String? currentResidentId,
    String? currentResidentName,
  }) {
    return UnitModel(
      id: id ?? this.id,
      locationId: locationId ?? this.locationId,
      locationName: locationName ?? this.locationName,
      name: name ?? this.name,
      description: description ?? this.description,
      price: price ?? this.price,
      paymentDueDay: paymentDueDay ?? this.paymentDueDay,
      orderIndex: orderIndex ?? this.orderIndex,
      currentResidentId: currentResidentId ?? this.currentResidentId,
      currentResidentName: currentResidentName ?? this.currentResidentName,
    );
  }

  /// Returns copy with resident cleared (occupancy cleared).
  UnitModel clearResident() {
    return UnitModel(
      id: id,
      locationId: locationId,
      locationName: locationName,
      name: name,
      description: description,
      price: price,
      paymentDueDay: paymentDueDay,
      orderIndex: orderIndex,
      currentResidentId: null,
      currentResidentName: null,
    );
  }
}
