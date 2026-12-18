import 'package:field_visit_log/models/visit.dart';
import 'package:field_visit_log/state/visit_controller.dart';
import 'package:field_visit_log/storage/visit_store.dart';
import 'package:field_visit_log/sync/sync_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('Offline persistence and sync retry logic', () {
    test(
      'saves visits offline, persists across app restarts, and syncs when online',
      () async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();

        final firstClient = StubSyncClient(simulatedLatency: Duration.zero);
        final firstController = VisitController(
          store: SharedPreferencesVisitStore(prefs),
          syncClient: firstClient,
        );
        await firstController.init();
        await firstController.setOnline(false);

        final logged = await firstController.logVisit(
          shopName: 'Sunrise Groceries',
          outcome: VisitOutcome.orderPlaced,
          note: '2 cases cooking oil',
        );

        expect(firstController.todaysVisits.length, 1);
        expect(firstController.todaysVisits.first.syncStatus, SyncStatus.pending);
        expect(firstClient.uploadedVisits, isEmpty);
        firstController.dispose();

        // Simulate full app restart reading from the same persistent store.
        final secondClient = StubSyncClient(simulatedLatency: Duration.zero);
        final secondController = VisitController(
          store: SharedPreferencesVisitStore(prefs),
          syncClient: secondClient,
        );
        await secondController.init();

        expect(secondController.isOnline, isFalse);
        expect(secondController.todaysVisits.length, 1);
        expect(secondController.todaysVisits.first.id, logged.id);
        expect(
          secondController.todaysVisits.first.shopName,
          'Sunrise Groceries',
        );
        expect(
          secondController.todaysVisits.first.syncStatus,
          SyncStatus.pending,
        );

        // Signal returns -> pending visit syncs automatically.
        await secondController.setOnline(true);
        expect(
          secondController.todaysVisits.first.syncStatus,
          SyncStatus.synced,
        );
        expect(secondClient.uploadedVisits.containsKey(logged.id), isTrue);

        secondController.dispose();
      },
    );

    test(
      'retries transient sync failures with exponential backoff until synced',
      () async {
        final store = InMemoryVisitStore();
        final client = StubSyncClient(
          simulatedLatency: Duration.zero,
          remainingForcedFailures: 2,
        );
        final controller = VisitController(
          store: store,
          syncClient: client,
          baseRetryDelay: const Duration(milliseconds: 15),
          maxRetryDelay: const Duration(milliseconds: 60),
        );
        await controller.init();

        expect(controller.computeBackoff(1), const Duration(milliseconds: 15));
        expect(controller.computeBackoff(2), const Duration(milliseconds: 30));
        expect(controller.computeBackoff(3), const Duration(milliseconds: 60));
        expect(controller.computeBackoff(4), const Duration(milliseconds: 60));

        final visit = await controller.logVisit(
          shopName: 'Metro Corner Shop',
          outcome: VisitOutcome.followUp,
          note: 'Owner asked to call Friday',
        );

        // First attempt ran on logVisit and failed once -> retryCount == 1.
        await Future<void>.delayed(const Duration(milliseconds: 5));
        expect(controller.todaysVisits.first.syncStatus, SyncStatus.failed);
        expect(controller.todaysVisits.first.retryCount, 1);

        // Wait for automatic scheduled retries (15ms + 30ms + margin).
        await Future<void>.delayed(const Duration(milliseconds: 80));

        expect(controller.todaysVisits.first.syncStatus, SyncStatus.synced);
        expect(client.uploadAttempts, 3);
        expect(client.uploadedVisits.containsKey(visit.id), isTrue);

        controller.dispose();
      },
    );

    test(
      'recovers visits stuck in syncing state after an abrupt app crash',
      () async {
        final store = InMemoryVisitStore();
        final stuckVisit = Visit(
          id: 'stuck-1',
          shopName: 'Station Newsstand',
          outcome: VisitOutcome.noOrder,
          note: 'Stock full',
          createdAt: DateTime.now(),
          syncStatus: SyncStatus.syncing,
        );
        await store.saveAll([stuckVisit]);

        final client = StubSyncClient(simulatedLatency: Duration.zero);
        final controller = VisitController(store: store, syncClient: client);
        await controller.init();

        expect(controller.todaysVisits.first.syncStatus, SyncStatus.synced);
        expect(client.uploadedVisits.containsKey('stuck-1'), isTrue);

        controller.dispose();
      },
    );

    test('filters today visits to the current local day', () async {
      final now = DateTime(2026, 12, 18, 10, 30);
      final store = InMemoryVisitStore();
      await store.saveAll([
        Visit(
          id: 'yesterday',
          shopName: 'Old Visit Mart',
          outcome: VisitOutcome.shopClosed,
          note: '',
          createdAt: DateTime(2026, 12, 17, 18, 0),
          syncStatus: SyncStatus.synced,
        ),
        Visit(
          id: 'today',
          shopName: 'Today Fresh Store',
          outcome: VisitOutcome.orderPlaced,
          note: '',
          createdAt: DateTime(2026, 12, 18, 9, 15),
          syncStatus: SyncStatus.synced,
        ),
      ]);

      final controller = VisitController(
        store: store,
        syncClient: StubSyncClient(simulatedLatency: Duration.zero),
        now: () => now,
      );
      await controller.init();

      expect(controller.allVisits.length, 2);
      expect(controller.todaysVisits.length, 1);
      expect(controller.todaysVisits.first.id, 'today');

      controller.dispose();
    });
  });
}
