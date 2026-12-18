import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'screens/today_visits_screen.dart';
import 'state/visit_controller.dart';
import 'storage/visit_store.dart';
import 'sync/sync_client.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  final controller = VisitController(
    store: SharedPreferencesVisitStore(prefs),
    syncClient: StubSyncClient(),
  );
  unawaited(controller.init());

  runApp(FieldVisitApp(controller: controller));
}

class FieldVisitApp extends StatelessWidget {
  const FieldVisitApp({super.key, required this.controller});

  final VisitController controller;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Field Visit Log',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF1B5E20)),
        useMaterial3: true,
      ),
      home: TodayVisitsScreen(controller: controller),
    );
  }
}
