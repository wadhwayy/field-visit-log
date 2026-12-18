import 'package:shared_preferences/shared_preferences.dart';

import '../models/visit.dart';

abstract class VisitStore {
  Future<List<Visit>> loadAll();
  Future<void> saveAll(List<Visit> visits);
  Future<bool> loadOnlinePreference();
  Future<void> saveOnlinePreference(bool isOnline);
}

class SharedPreferencesVisitStore implements VisitStore {
  SharedPreferencesVisitStore(this._prefs);

  static const String _visitsKey = 'field_visit_log.visits.v1';
  static const String _onlineKey = 'field_visit_log.is_online.v1';

  final SharedPreferences _prefs;

  @override
  Future<List<Visit>> loadAll() async {
    final raw = _prefs.getString(_visitsKey);
    if (raw == null || raw.isEmpty) {
      return [];
    }
    try {
      return Visit.decodeList(raw);
    } catch (_) {
      return [];
    }
  }

  @override
  Future<void> saveAll(List<Visit> visits) async {
    await _prefs.setString(_visitsKey, Visit.encodeList(visits));
  }

  @override
  Future<bool> loadOnlinePreference() async {
    return _prefs.getBool(_onlineKey) ?? true;
  }

  @override
  Future<void> saveOnlinePreference(bool isOnline) async {
    await _prefs.setBool(_onlineKey, isOnline);
  }
}

class InMemoryVisitStore implements VisitStore {
  List<Visit> _visits = [];
  bool _isOnline = true;

  @override
  Future<List<Visit>> loadAll() async {
    return List<Visit>.from(_visits);
  }

  @override
  Future<void> saveAll(List<Visit> visits) async {
    _visits = List<Visit>.from(visits);
  }

  @override
  Future<bool> loadOnlinePreference() async => _isOnline;

  @override
  Future<void> saveOnlinePreference(bool isOnline) async {
    _isOnline = isOnline;
  }
}
