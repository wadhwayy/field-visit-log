import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../models/visit.dart';
import '../storage/visit_store.dart';
import '../sync/sync_client.dart';

class VisitController extends ChangeNotifier {
  VisitController({
    required VisitStore store,
    required SyncClient syncClient,
    this.baseRetryDelay = const Duration(seconds: 2),
    this.maxRetryDelay = const Duration(seconds: 32),
    DateTime Function()? now,
  }) : _store = store,
       _syncClient = syncClient,
       _now = now ?? DateTime.now;

  final VisitStore _store;
  final SyncClient _syncClient;
  final Duration baseRetryDelay;
  final Duration maxRetryDelay;
  final DateTime Function() _now;
  final Random _random = Random();

  List<Visit> _visits = [];
  bool _isOnline = true;
  bool _flakyMode = false;
  bool _isSyncing = false;
  bool _resyncRequested = false;
  bool _initialized = false;
  bool _disposed = false;
  Timer? _retryTimer;

  bool get initialized => _initialized;
  bool get isOnline => _isOnline;
  bool get flakyMode => _flakyMode;
  bool get isSyncing => _isSyncing;

  List<Visit> get allVisits => List.unmodifiable(_visits);

  List<Visit> get todaysVisits {
    final today = _now();
    final filtered = _visits.where((v) => v.isSameLocalDay(today)).toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return List.unmodifiable(filtered);
  }

  int get pendingCount => _visits.where((v) => v.needsSync).length;

  int get syncedTodayCount =>
      todaysVisits.where((v) => v.syncStatus == SyncStatus.synced).length;

  int get failedTodayCount =>
      todaysVisits.where((v) => v.syncStatus == SyncStatus.failed).length;

  Future<void> init({bool autoSync = true}) async {
    _isOnline = await _store.loadOnlinePreference();
    _syncClientState();

    final loaded = await _store.loadAll();
    var recovered = false;
    _visits = loaded.map((visit) {
      if (visit.syncStatus == SyncStatus.syncing) {
        recovered = true;
        return visit.copyWith(syncStatus: SyncStatus.pending);
      }
      return visit;
    }).toList()..sort((a, b) => b.createdAt.compareTo(a.createdAt));

    if (recovered) {
      await _store.saveAll(_visits);
    }

    _initialized = true;
    _safeNotify();

    if (autoSync && _isOnline && pendingCount > 0) {
      await syncPending(ignoreBackoff: true);
    }
  }

  Future<Visit> logVisit({
    required String shopName,
    required VisitOutcome outcome,
    required String note,
    String? photoBase64,
  }) async {
    final visit = Visit(
      id: _generateId(),
      shopName: shopName.trim(),
      outcome: outcome,
      note: note.trim(),
      photoBase64: photoBase64,
      createdAt: _now(),
      syncStatus: SyncStatus.pending,
    );

    _visits = [visit, ..._visits];
    // Write locally first so nothing is lost if the network drops or app exits.
    await _store.saveAll(_visits);
    _safeNotify();

    if (_isOnline) {
      unawaited(syncPending());
    }

    return visit;
  }

  Future<void> setOnline(bool online) async {
    if (_isOnline == online) return;
    _isOnline = online;
    _syncClientState();
    await _store.saveOnlinePreference(online);

    if (!online) {
      _retryTimer?.cancel();
      _retryTimer = null;
      _safeNotify();
      return;
    }

    _safeNotify();
    await syncPending(ignoreBackoff: true);
  }

  void setFlakyMode(bool flaky) {
    _flakyMode = flaky;
    _syncClientState();
    _safeNotify();
  }

  void failNextSync([int count = 1]) {
    final client = _syncClient;
    if (client is StubSyncClient) {
      client.remainingForcedFailures += count;
    }
  }

  Future<void> retryVisit(String visitId) async {
    final index = _visits.indexWhere((v) => v.id == visitId);
    if (index == -1) return;

    final current = _visits[index];
    if (!current.needsSync) return;

    _visits[index] = current.copyWith(
      syncStatus: SyncStatus.pending,
      clearNextRetryAt: true,
    );
    await _store.saveAll(_visits);
    _safeNotify();

    if (_isOnline) {
      await syncPending(ignoreBackoff: true);
    }
  }

  Future<void> syncPending({bool ignoreBackoff = false}) async {
    if (!_isOnline) {
      return;
    }

    if (_isSyncing) {
      _resyncRequested = true;
      return;
    }

    _retryTimer?.cancel();
    _retryTimer = null;
    _isSyncing = true;
    _safeNotify();

    try {
      do {
        _resyncRequested = false;

        // Sync oldest pending visits first so server order matches field order.
        final queueIds = _visits
            .where((v) => v.needsSync)
            .toList()
            .reversed
            .map((v) => v.id)
            .toList();

        for (final id in queueIds) {
          if (_disposed || !_isOnline) break;

          final index = _visits.indexWhere((v) => v.id == id);
          if (index == -1) continue;

          final visit = _visits[index];
          if (!visit.needsSync) continue;

          if (!ignoreBackoff &&
              visit.nextRetryAt != null &&
              visit.nextRetryAt!.isAfter(_now())) {
            continue;
          }

          _visits[index] = visit.copyWith(
            syncStatus: SyncStatus.syncing,
            clearLastError: true,
          );
          await _store.saveAll(_visits);
          _safeNotify();

          try {
            await _syncClient.uploadVisit(_visits[index]);
            if (_disposed) return;

            final doneIndex = _visits.indexWhere((v) => v.id == id);
            if (doneIndex != -1) {
              _visits[doneIndex] = _visits[doneIndex].copyWith(
                syncStatus: SyncStatus.synced,
                syncedAt: _now(),
                clearLastError: true,
                clearNextRetryAt: true,
              );
              await _store.saveAll(_visits);
              _safeNotify();
            }
          } catch (error) {
            if (_disposed) return;

            final failIndex = _visits.indexWhere((v) => v.id == id);
            if (failIndex == -1) continue;

            final failedVisit = _visits[failIndex];
            final isOfflineError = error is SyncException && error.isOffline;

            if (isOfflineError || !_isOnline) {
              // Network dropped mid-flight: return cleanly to pending without
              // penalizing retry count while offline.
              _visits[failIndex] = failedVisit.copyWith(
                syncStatus: SyncStatus.pending,
                lastError: error.toString(),
                clearNextRetryAt: true,
              );
              await _store.saveAll(_visits);
              _safeNotify();
              break;
            }

            final nextRetryCount = failedVisit.retryCount + 1;
            final delay = computeBackoff(nextRetryCount);
            _visits[failIndex] = failedVisit.copyWith(
              syncStatus: SyncStatus.failed,
              retryCount: nextRetryCount,
              lastError: error.toString(),
              nextRetryAt: _now().add(delay),
            );
            await _store.saveAll(_visits);
            _safeNotify();
          }
        }
      } while (_resyncRequested && _isOnline && !_disposed);
    } finally {
      _isSyncing = false;
      _safeNotify();
      _scheduleNextRetryIfNeeded();
    }
  }

  Duration computeBackoff(int retryCount) {
    final exponent = min(max(retryCount - 1, 0), 5);
    final millis = baseRetryDelay.inMilliseconds * (1 << exponent);
    final clamped = min(millis, maxRetryDelay.inMilliseconds);
    return Duration(milliseconds: clamped);
  }

  void _scheduleNextRetryIfNeeded() {
    if (_disposed || !_isOnline) return;

    DateTime? earliestRetry;
    for (final visit in _visits) {
      if (visit.syncStatus == SyncStatus.failed && visit.nextRetryAt != null) {
        if (earliestRetry == null ||
            visit.nextRetryAt!.isBefore(earliestRetry)) {
          earliestRetry = visit.nextRetryAt;
        }
      }
    }

    if (earliestRetry == null) return;

    final wait = earliestRetry.difference(_now());
    final effectiveWait = wait.isNegative ? Duration.zero : wait;

    _retryTimer?.cancel();
    _retryTimer = Timer(effectiveWait, () {
      if (!_disposed && _isOnline) {
        unawaited(syncPending());
      }
    });
  }

  void _syncClientState() {
    final client = _syncClient;
    if (client is StubSyncClient) {
      client.isOnline = _isOnline;
      client.flakyMode = _flakyMode;
    }
  }

  String _generateId() {
    final micros = _now().microsecondsSinceEpoch.toRadixString(16);
    final rand = _random.nextInt(0xFFFFFF).toRadixString(16).padLeft(6, '0');
    return 'visit_${micros}_$rand';
  }

  void _safeNotify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _retryTimer?.cancel();
    _retryTimer = null;
    super.dispose();
  }
}
