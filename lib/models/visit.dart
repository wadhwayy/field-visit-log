import 'dart:convert';

enum VisitOutcome {
  orderPlaced('Order Placed'),
  noOrder('No Order'),
  shopClosed('Shop Closed'),
  followUp('Follow-up Needed');

  const VisitOutcome(this.label);
  final String label;

  static VisitOutcome fromName(String? value) {
    return VisitOutcome.values.firstWhere(
      (e) => e.name == value,
      orElse: () => VisitOutcome.noOrder,
    );
  }
}

enum SyncStatus {
  pending('Pending'),
  syncing('Syncing'),
  synced('Synced'),
  failed('Retry needed');

  const SyncStatus(this.label);
  final String label;

  static SyncStatus fromName(String? value) {
    return SyncStatus.values.firstWhere(
      (e) => e.name == value,
      orElse: () => SyncStatus.pending,
    );
  }
}

class Visit {
  const Visit({
    required this.id,
    required this.shopName,
    required this.outcome,
    required this.note,
    required this.createdAt,
    required this.syncStatus,
    this.photoBase64,
    this.retryCount = 0,
    this.lastError,
    this.syncedAt,
    this.nextRetryAt,
  });

  final String id;
  final String shopName;
  final VisitOutcome outcome;
  final String note;
  final String? photoBase64;
  final DateTime createdAt;
  final SyncStatus syncStatus;
  final int retryCount;
  final String? lastError;
  final DateTime? syncedAt;
  final DateTime? nextRetryAt;

  bool get needsSync => syncStatus != SyncStatus.synced;

  bool isSameLocalDay(DateTime reference) {
    final localCreated = createdAt.toLocal();
    final localRef = reference.toLocal();
    return localCreated.year == localRef.year &&
        localCreated.month == localRef.month &&
        localCreated.day == localRef.day;
  }

  Visit copyWith({
    String? id,
    String? shopName,
    VisitOutcome? outcome,
    String? note,
    String? photoBase64,
    bool clearPhoto = false,
    DateTime? createdAt,
    SyncStatus? syncStatus,
    int? retryCount,
    String? lastError,
    bool clearLastError = false,
    DateTime? syncedAt,
    bool clearSyncedAt = false,
    DateTime? nextRetryAt,
    bool clearNextRetryAt = false,
  }) {
    return Visit(
      id: id ?? this.id,
      shopName: shopName ?? this.shopName,
      outcome: outcome ?? this.outcome,
      note: note ?? this.note,
      photoBase64: clearPhoto ? null : (photoBase64 ?? this.photoBase64),
      createdAt: createdAt ?? this.createdAt,
      syncStatus: syncStatus ?? this.syncStatus,
      retryCount: retryCount ?? this.retryCount,
      lastError: clearLastError ? null : (lastError ?? this.lastError),
      syncedAt: clearSyncedAt ? null : (syncedAt ?? this.syncedAt),
      nextRetryAt: clearNextRetryAt ? null : (nextRetryAt ?? this.nextRetryAt),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'shopName': shopName,
      'outcome': outcome.name,
      'note': note,
      'photoBase64': photoBase64,
      'createdAt': createdAt.toIso8601String(),
      'syncStatus': syncStatus.name,
      'retryCount': retryCount,
      'lastError': lastError,
      'syncedAt': syncedAt?.toIso8601String(),
      'nextRetryAt': nextRetryAt?.toIso8601String(),
    };
  }

  factory Visit.fromJson(Map<String, dynamic> json) {
    return Visit(
      id: json['id'] as String,
      shopName: json['shopName'] as String,
      outcome: VisitOutcome.fromName(json['outcome'] as String?),
      note: (json['note'] as String?) ?? '',
      photoBase64: json['photoBase64'] as String?,
      createdAt: DateTime.parse(json['createdAt'] as String),
      syncStatus: SyncStatus.fromName(json['syncStatus'] as String?),
      retryCount: (json['retryCount'] as int?) ?? 0,
      lastError: json['lastError'] as String?,
      syncedAt: json['syncedAt'] != null
          ? DateTime.parse(json['syncedAt'] as String)
          : null,
      nextRetryAt: json['nextRetryAt'] != null
          ? DateTime.parse(json['nextRetryAt'] as String)
          : null,
    );
  }

  static String encodeList(List<Visit> visits) {
    return jsonEncode(visits.map((v) => v.toJson()).toList());
  }

  static List<Visit> decodeList(String raw) {
    final decoded = jsonDecode(raw) as List<dynamic>;
    return decoded
        .map((item) => Visit.fromJson(item as Map<String, dynamic>))
        .toList();
  }
}
