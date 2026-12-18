import 'package:field_visit_log/main.dart';
import 'package:field_visit_log/state/visit_controller.dart';
import 'package:field_visit_log/storage/visit_store.dart';
import 'package:field_visit_log/sync/sync_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'logs a visit offline, shows Pending status, and syncs when signal returns',
    (WidgetTester tester) async {
      final controller = VisitController(
        store: InMemoryVisitStore(),
        syncClient: StubSyncClient(simulatedLatency: Duration.zero),
      );
      await controller.init();
      await controller.setOnline(false);

      await tester.pumpWidget(FieldVisitApp(controller: controller));
      await tester.pumpAndSettle();

      expect(find.text("Today's Visits"), findsOneWidget);
      expect(find.text('No Signal'), findsOneWidget);
      expect(find.text('No shop visits logged today'), findsOneWidget);

      // Navigate to the Log Visit form.
      await tester.tap(find.text('Log Visit'));
      await tester.pumpAndSettle();

      expect(find.text('Log Shop Visit'), findsOneWidget);

      // Validate empty shop name fails gracefully.
      await tester.tap(find.byKey(const Key('save_visit_button')));
      await tester.pumpAndSettle();
      expect(find.text('Please enter the shop name'), findsOneWidget);

      // Fill out the visit form and select an outcome.
      await tester.enterText(
        find.byKey(const Key('shop_name_field')),
        'Green Valley Traders',
      );
      await tester.tap(find.text('Shop Closed'));
      await tester.enterText(
        find.byKey(const Key('note_field')),
        'Shutter down at 11:15, will try after lunch',
      );

      await tester.tap(find.byKey(const Key('save_visit_button')));
      await tester.pumpAndSettle();

      // Back on Today's Visits with the visit persisted locally as Pending.
      expect(find.text('Green Valley Traders'), findsOneWidget);
      expect(find.text('Shop Closed'), findsOneWidget);
      expect(find.text('Pending'), findsNWidgets(2)); // Summary label + badge
      expect(find.text('Synced'), findsNWidgets(1)); // Only summary label

      // Restore network signal and verify it syncs automatically.
      await tester.tap(find.text('No Signal'));
      await tester.pumpAndSettle();

      expect(find.text('Online'), findsOneWidget);
      expect(find.text('Pending'), findsNWidgets(1)); // Only summary label
      expect(find.text('Synced'), findsNWidgets(2)); // Summary label + badge

      controller.dispose();
    },
  );
}
