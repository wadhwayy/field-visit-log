import 'dart:math';

import '../models/visit.dart';

class SyncException implements Exception {
  const SyncException(this.message, {this.isOffline = false});

  final String message;
  final bool isOffline;

  @override
  String toString() => message;
}

abstract class SyncClient {
  Future<void> uploadVisit(Visit visit);
}

/// Local stub representing the backend `/api/visits` endpoint.
///
/// Supports offline simulation, forced failures, and flaky packet drops,
/// and deduplicates uploads by `visit.id` so retries are idempotent.
class StubSyncClient implements SyncClient {
  StubSyncClient({
    this.isOnline = true,
    this.flakyMode = false,
    this.remainingForcedFailures = 0,
    this.simulatedLatency = const Duration(milliseconds: 300),
    Random? random,
  }) : _random = random ?? Random();

  bool isOnline;
  bool flakyMode;
  int remainingForcedFailures;
  final Duration simulatedLatency;
  final Random _random;

  final Map<String, Visit> _serverStore = {};

  Map<String, Visit> get uploadedVisits => Map.unmodifiable(_serverStore);

  int uploadAttempts = 0;

  @override
  Future<void> uploadVisit(Visit visit) async {
    uploadAttempts += 1;

    if (simulatedLatency > Duration.zero) {
      await Future<void>.delayed(simulatedLatency);
    }

    if (!isOnline) {
      throw const SyncException('No network signal', isOffline: true);
    }

    if (remainingForcedFailures > 0) {
      remainingForcedFailures -= 1;
      throw const SyncException('Server temporarily unavailable (503)');
    }

    if (flakyMode && _random.nextBool()) {
      throw const SyncException('Connection dropped mid-request');
    }

    // Idempotent upsert keyed by client-generated visit ID.
    _serverStore[visit.id] = visit;
  }
}
