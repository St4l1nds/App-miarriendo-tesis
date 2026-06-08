import 'package:cloud_firestore/cloud_firestore.dart';

class SharedAccessConfig {
  static const int maxAuthorizedAccounts = 5;

  final String ownerUid;
  final String ownerEmail;
  final List<String> authorizedEmails;
  final List<String> authorizedUids;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  const SharedAccessConfig({
    required this.ownerUid,
    required this.ownerEmail,
    required this.authorizedEmails,
    required this.authorizedUids,
    this.createdAt,
    this.updatedAt,
  });

  bool isOwner(String? uid) => uid != null && uid == ownerUid;

  bool isAuthorizedEmail(String? email) {
    if (email == null || email.trim().isEmpty) return false;
    return authorizedEmails.contains(email.trim().toLowerCase());
  }

  bool isAuthorizedUid(String? uid) {
    if (uid == null || uid.trim().isEmpty) return false;
    return authorizedUids.contains(uid.trim());
  }

  int get accountCount => authorizedEmails.length;
  int get availableSlots => maxAuthorizedAccounts - accountCount;

  factory SharedAccessConfig.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>? ?? <String, dynamic>{};

    return SharedAccessConfig(
      ownerUid: data['ownerUid']?.toString() ?? '',
      ownerEmail: data['ownerEmail']?.toString().trim().toLowerCase() ?? '',
      authorizedEmails:
          (data['authorizedEmails'] as List<dynamic>? ?? const <dynamic>[])
              .map((item) => item.toString().trim().toLowerCase())
              .where((item) => item.isNotEmpty)
              .toSet()
              .toList()
            ..sort(),
      authorizedUids:
          (data['authorizedUids'] as List<dynamic>? ?? const <dynamic>[])
              .map((item) => item.toString().trim())
              .where((item) => item.isNotEmpty)
              .toSet()
              .toList()
            ..sort(),
      createdAt: data['createdAt'] is Timestamp
          ? (data['createdAt'] as Timestamp).toDate()
          : null,
      updatedAt: data['updatedAt'] is Timestamp
          ? (data['updatedAt'] as Timestamp).toDate()
          : null,
    );
  }
}
