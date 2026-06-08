enum PendingMutationType { create, update, patch, delete }

class PendingSyncMutation {
  final String documentPath;
  final PendingMutationType type;
  final Map<String, dynamic>? data;
  final int? expectedSyncVersion;

  const PendingSyncMutation({
    required this.documentPath,
    required this.type,
    this.data,
    this.expectedSyncVersion,
  });

  factory PendingSyncMutation.create({
    required String documentPath,
    required Map<String, dynamic> data,
  }) {
    return PendingSyncMutation(
      documentPath: documentPath,
      type: PendingMutationType.create,
      data: data,
      expectedSyncVersion: 0,
    );
  }

  factory PendingSyncMutation.update({
    required String documentPath,
    required Map<String, dynamic> data,
    required int expectedSyncVersion,
  }) {
    return PendingSyncMutation(
      documentPath: documentPath,
      type: PendingMutationType.update,
      data: data,
      expectedSyncVersion: expectedSyncVersion,
    );
  }

  factory PendingSyncMutation.patch({
    required String documentPath,
    required Map<String, dynamic> data,
    int? expectedSyncVersion,
  }) {
    return PendingSyncMutation(
      documentPath: documentPath,
      type: PendingMutationType.patch,
      data: data,
      expectedSyncVersion: expectedSyncVersion,
    );
  }

  factory PendingSyncMutation.delete({
    required String documentPath,
    required int expectedSyncVersion,
  }) {
    return PendingSyncMutation(
      documentPath: documentPath,
      type: PendingMutationType.delete,
      expectedSyncVersion: expectedSyncVersion,
    );
  }

  Map<String, dynamic> toJson(Object? Function(Object? value) encodeValue) {
    return {
      'documentPath': documentPath,
      'type': type.name,
      'data': encodeValue(data),
      'expectedSyncVersion': expectedSyncVersion,
    };
  }

  factory PendingSyncMutation.fromJson(
    Map<String, dynamic> json,
    Object? Function(Object? value) decodeValue,
  ) {
    return PendingSyncMutation(
      documentPath: json['documentPath']?.toString() ?? '',
      type: PendingMutationType.values.byName(
        json['type']?.toString() ?? PendingMutationType.update.name,
      ),
      data: (decodeValue(json['data']) as Map?)?.cast<String, dynamic>(),
      expectedSyncVersion: (json['expectedSyncVersion'] as num?)?.toInt(),
    );
  }
}

class PendingSyncBatch {
  final String id;
  final String description;
  final int createdAtMillis;
  final List<PendingSyncMutation> mutations;
  final List<String> postCommitStorageDeleteUrls;

  const PendingSyncBatch({
    required this.id,
    required this.description,
    required this.createdAtMillis,
    required this.mutations,
    this.postCommitStorageDeleteUrls = const [],
  });

  Map<String, dynamic> toJson(Object? Function(Object? value) encodeValue) {
    return {
      'id': id,
      'description': description,
      'createdAtMillis': createdAtMillis,
      'mutations': mutations
          .map((mutation) => mutation.toJson(encodeValue))
          .toList(),
      'postCommitStorageDeleteUrls': postCommitStorageDeleteUrls,
    };
  }

  factory PendingSyncBatch.fromJson(
    Map<String, dynamic> json,
    Object? Function(Object? value) decodeValue,
  ) {
    final rawMutations = json['mutations'] as List<dynamic>? ?? const [];
    return PendingSyncBatch(
      id: json['id']?.toString() ?? '',
      description: json['description']?.toString() ?? 'Sin descripción',
      createdAtMillis:
          (json['createdAtMillis'] as num?)?.toInt() ??
          DateTime.now().millisecondsSinceEpoch,
      mutations: rawMutations
          .whereType<Map>()
          .map(
            (item) => PendingSyncMutation.fromJson(
              item.cast<String, dynamic>(),
              decodeValue,
            ),
          )
          .toList(),
      postCommitStorageDeleteUrls:
          (json['postCommitStorageDeleteUrls'] as List<dynamic>? ?? const [])
              .map((item) => item.toString())
              .where((item) => item.trim().isNotEmpty)
              .toList(),
    );
  }
}

class SyncSubmissionResult {
  final bool appliedImmediately;
  final bool queuedOffline;

  const SyncSubmissionResult._({
    required this.appliedImmediately,
    required this.queuedOffline,
  });

  const SyncSubmissionResult.applied()
    : this._(appliedImmediately: true, queuedOffline: false);

  const SyncSubmissionResult.queued()
    : this._(appliedImmediately: false, queuedOffline: true);
}

class PendingDocumentState {
  final String path;
  final bool exists;
  final Map<String, dynamic>? data;
  final int syncVersion;

  const PendingDocumentState({
    required this.path,
    required this.exists,
    required this.data,
    required this.syncVersion,
  });
}

class SyncConflictException implements Exception {
  final String message;

  const SyncConflictException(this.message);

  @override
  String toString() => message;
}
