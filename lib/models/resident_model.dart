import 'package:cloud_firestore/cloud_firestore.dart';

class DepositPayment {
  final double amount;
  final DateTime date;
  final String receiptUrl;

  DepositPayment({
    required this.amount,
    required this.date,
    this.receiptUrl = '',
  });

  Map<String, dynamic> toMap() {
    return {
      'amount': amount,
      'date': Timestamp.fromDate(date),
      'receiptUrl': receiptUrl,
    };
  }

  factory DepositPayment.fromMap(Map<String, dynamic> map) {
    return DepositPayment(
      amount: map['amount'] != null ? (map['amount'] as num).toDouble() : 0.0,
      date: map['date'] != null
          ? (map['date'] as Timestamp).toDate()
          : DateTime.now(),
      receiptUrl: map['receiptUrl'] ?? '',
    );
  }
}

class ResidentHistoryItem {
  final String propertyId;
  final String propertyName;
  final String location;
  final DateTime startDate;
  final DateTime? endDate;

  ResidentHistoryItem({
    required this.propertyId,
    required this.propertyName,
    required this.location,
    required this.startDate,
    this.endDate,
  });

  Map<String, dynamic> toMap() {
    return {
      'propertyId': propertyId,
      'propertyName': propertyName,
      'location': location,
      'startDate': Timestamp.fromDate(startDate),
      'endDate': endDate != null ? Timestamp.fromDate(endDate!) : null,
    };
  }

  factory ResidentHistoryItem.fromMap(Map<String, dynamic> map) {
    DateTime parseDate(dynamic value) {
      if (value is Timestamp) return value.toDate();
      if (value is DateTime) return value;
      return DateTime.now();
    }

    final endDateRaw = map['endDate'];
    return ResidentHistoryItem(
      propertyId: map['propertyId'] ?? '',
      propertyName: map['propertyName'] ?? 'Desconocido',
      location: map['location'] ?? 'Sin ubicación',
      startDate: parseDate(map['startDate']),
      endDate: endDateRaw != null ? parseDate(endDateRaw) : null,
    );
  }
}

class ResidentModel {
  final String id;
  final String name;
  final String phone;
  final String idNumber;
  final String email;

  // Current unit assignment
  final String? currentPropertyId; // UnitModel.id
  final String? currentPropertyName; // UnitModel.name
  final String? currentLocationId; // LocationModel.id
  final String? currentLocationName; // LocationModel.name

  final bool isActive;
  final DateTime createdAt;
  final DateTime? updatedAt;
  final String notes;
  final List<ResidentHistoryItem> stayHistory;
  final double accountBalance;
  final double securityDepositTotal;
  final List<DepositPayment> securityDepositPayments;

  double get securityDepositPaid =>
      securityDepositPayments.fold(0.0, (total, item) => total + item.amount);

  ResidentModel({
    required this.id,
    required this.name,
    required this.phone,
    required this.idNumber,
    this.email = '',
    this.currentPropertyId,
    this.currentPropertyName,
    this.currentLocationId,
    this.currentLocationName,
    this.isActive = true,
    required this.createdAt,
    this.updatedAt,
    this.notes = '',
    this.stayHistory = const [],
    this.accountBalance = 0.0,
    this.securityDepositTotal = 0.0,
    this.securityDepositPayments = const [],
  });

  factory ResidentModel.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;

    return ResidentModel(
      id: doc.id,
      name: data['name'] ?? '',
      phone: data['phone'] ?? '',
      idNumber: data['idNumber'] ?? data['cedula'] ?? 'Sin ID',
      email: data['email'] ?? '',
      currentPropertyId: data['currentPropertyId'],
      currentPropertyName: data['currentPropertyName'],
      currentLocationId: data['currentLocationId'],
      currentLocationName: data['currentLocationName'],
      isActive: data['isActive'] ?? true,
      notes: data['notes'] ?? '',
      createdAt: data['createdAt'] is Timestamp
          ? (data['createdAt'] as Timestamp).toDate()
          : DateTime.now(),
      updatedAt: data['updatedAt'] is Timestamp
          ? (data['updatedAt'] as Timestamp).toDate()
          : null,
      stayHistory:
          (data['stayHistory'] as List<dynamic>?)
              ?.map(
                (item) =>
                    ResidentHistoryItem.fromMap(item as Map<String, dynamic>),
              )
              .toList() ??
          [],
      accountBalance: data['accountBalance'] != null
          ? (data['accountBalance'] as num).toDouble()
          : 0.0,
      securityDepositTotal: data['securityDepositTotal'] != null
          ? (data['securityDepositTotal'] as num).toDouble()
          : 0.0,
      securityDepositPayments:
          (data['securityDepositPayments'] as List<dynamic>?)
              ?.map(
                (item) => DepositPayment.fromMap(item as Map<String, dynamic>),
              )
              .toList() ??
          [],
    );
  }

  factory ResidentModel.fromMap(Map<String, dynamic> data, String documentId) {
    DateTime? parseDate(dynamic value) {
      if (value is Timestamp) return value.toDate();
      if (value is DateTime) return value;
      return null;
    }

    return ResidentModel(
      id: documentId,
      name: data['name'] ?? '',
      phone: data['phone'] ?? '',
      idNumber: data['idNumber'] ?? data['cedula'] ?? 'Sin ID',
      email: data['email'] ?? '',
      currentPropertyId: data['currentPropertyId'],
      currentPropertyName: data['currentPropertyName'],
      currentLocationId: data['currentLocationId'],
      currentLocationName: data['currentLocationName'],
      isActive: data['isActive'] ?? true,
      notes: data['notes'] ?? '',
      createdAt: parseDate(data['createdAt']) ?? DateTime.now(),
      updatedAt: parseDate(data['updatedAt']),
      stayHistory:
          (data['stayHistory'] as List<dynamic>?)
              ?.map(
                (item) =>
                    ResidentHistoryItem.fromMap(item as Map<String, dynamic>),
              )
              .toList() ??
          [],
      accountBalance: data['accountBalance'] != null
          ? (data['accountBalance'] as num).toDouble()
          : 0.0,
      securityDepositTotal: data['securityDepositTotal'] != null
          ? (data['securityDepositTotal'] as num).toDouble()
          : 0.0,
      securityDepositPayments:
          (data['securityDepositPayments'] as List<dynamic>?)
              ?.map(
                (item) => DepositPayment.fromMap(item as Map<String, dynamic>),
              )
              .toList() ??
          [],
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'name': name,
      'phone': phone,
      'idNumber': idNumber,
      'email': email,
      'currentPropertyId': currentPropertyId,
      'currentPropertyName': currentPropertyName,
      'currentLocationId': currentLocationId,
      'currentLocationName': currentLocationName,
      'isActive': isActive,
      'notes': notes,
      'createdAt': Timestamp.fromDate(createdAt),
      'updatedAt': updatedAt != null ? Timestamp.fromDate(updatedAt!) : null,
      'stayHistory': stayHistory.map((item) => item.toMap()).toList(),
      'accountBalance': accountBalance,
      'securityDepositTotal': securityDepositTotal,
      'securityDepositPayments': securityDepositPayments
          .map((item) => item.toMap())
          .toList(),
    };
  }

  ResidentModel copyWith({
    String? id,
    String? name,
    String? phone,
    String? idNumber,
    String? email,
    String? currentPropertyId,
    String? currentPropertyName,
    String? currentLocationId,
    String? currentLocationName,
    bool? isActive,
    DateTime? createdAt,
    DateTime? updatedAt,
    String? notes,
    List<ResidentHistoryItem>? stayHistory,
    double? accountBalance,
    double? securityDepositTotal,
    List<DepositPayment>? securityDepositPayments,
  }) {
    return ResidentModel(
      id: id ?? this.id,
      name: name ?? this.name,
      phone: phone ?? this.phone,
      idNumber: idNumber ?? this.idNumber,
      email: email ?? this.email,
      currentPropertyId: currentPropertyId ?? this.currentPropertyId,
      currentPropertyName: currentPropertyName ?? this.currentPropertyName,
      currentLocationId: currentLocationId ?? this.currentLocationId,
      currentLocationName: currentLocationName ?? this.currentLocationName,
      isActive: isActive ?? this.isActive,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      notes: notes ?? this.notes,
      stayHistory: stayHistory ?? this.stayHistory,
      accountBalance: accountBalance ?? this.accountBalance,
      securityDepositTotal: securityDepositTotal ?? this.securityDepositTotal,
      securityDepositPayments:
          securityDepositPayments ?? this.securityDepositPayments,
    );
  }

  /// Returns a copy with all unit/location assignment cleared.
  ResidentModel clearCurrentUnit() {
    return ResidentModel(
      id: id,
      name: name,
      phone: phone,
      idNumber: idNumber,
      email: email,
      currentPropertyId: null,
      currentPropertyName: null,
      currentLocationId: null,
      currentLocationName: null,
      isActive: isActive,
      createdAt: createdAt,
      updatedAt: updatedAt,
      notes: notes,
      stayHistory: stayHistory,
      accountBalance: accountBalance,
      securityDepositTotal: securityDepositTotal,
      securityDepositPayments: securityDepositPayments,
    );
  }
}
