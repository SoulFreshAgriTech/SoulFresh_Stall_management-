import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';

class AppUser {
  AppUser(this.id, this.name, this.username, this.role);

  final int id;
  final String name;
  final String username;
  final String role;

  bool get isMainAdmin => role == 'MAIN_ADMIN';
}

/// The logged-in user. Widgets listen to it to switch between login and app.
class Session extends ChangeNotifier {
  AppUser? user;
  String? notice;

  bool get isMainAdmin => user?.isMainAdmin ?? false;

  Future<void> restore() async {
    api.onExpired =
        () => logout(message: 'Your login has expired. Log in again.');
    try {
      final prefs = await SharedPreferences.getInstance();
      final server = prefs.getString('server');
      if (server != null && server.isNotEmpty) api.baseUrl = server;
      final saved = prefs.getString('session');
      if (saved != null) _apply(jsonDecode(saved) as Map<String, dynamic>);
    } catch (_) {
      user = null;
      api.token = null;
    }
  }

  void _apply(Map<String, dynamic> data) {
    api.token = data['access_token'] as String;
    user = AppUser(
      data['user_id'] as int,
      data['name'] as String,
      data['username'] as String,
      data['role'] as String,
    );
  }

  Future<void> login(String username, String password) async {
    final data = await api
        .post('/auth/login', {'username': username, 'password': password});
    _apply(data);
    notice = null;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('session', jsonEncode(data));
  }

  Future<void> logout({String? message}) async {
    api.token = null;
    user = null;
    notice = message;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('session');
  }

  Future<void> setServer(String url) async {
    api.baseUrl = url;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('server', url);
  }
}

final session = Session();
