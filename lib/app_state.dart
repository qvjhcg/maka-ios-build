import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api_base.dart';

/// 全局应用状态：登录态、当前用户、站点信息。
class AppState extends ChangeNotifier {
  AppState(this.api);

  final Api api;
  Map<String, dynamic>? user;
  Map<String, dynamic> site = {};
  int unreadDM = 0;

  /// 刷新私信未读总数（会话项 unread 字段求和）。
  Future<void> refreshUnreadDM() async {
    try {
      final d = await api.get('/api/dm/conversations');
      final items = (d is Map && d['items'] is List) ? d['items'] as List : const [];
      int sum = 0;
      for (final c in items) {
        if (c is Map) {
          final u = c['unread'];
          if (u is num) sum += u.round();
        }
      }
      if (unreadDM != sum) {
        unreadDM = sum;
        notifyListeners();
      }
    } catch (_) {}
  }

  bool get loggedIn => user != null;
  bool get isAdmin {
    final u = user;
    if (u == null) return false;
    return u['id'] == 10000000 || u['role'] == 'admin';
  }

  Future<void> loadSite() async {
    try {
      final d = await api.get('/api/site/status');
      if (d is Map<String, dynamic>) {
        site = d;
        notifyListeners();
      }
    } catch (_) {}
  }

  Future<void> loadMe() async {
    try {
      final d = await api.get('/api/auth/me');
      if (d is Map && d['user'] is Map) {
        user = Map<String, dynamic>.from(d['user'] as Map);
        notifyListeners();
      }
    } catch (_) {}
  }

  Future<void> login(String account, String password) async {
    final d = await api.post('/api/auth/login', {
      'account': account,
      'password': password,
    });
    api.token = d['token'] as String?;
    user = Map<String, dynamic>.from(d['user'] as Map);
    notifyListeners();
  }

  Future<void> logout() async {
    try {
      await api.post('/api/auth/logout');
    } catch (_) {}
    api.token = null;
    user = null;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('maka_auth');
    } catch (_) {}
    notifyListeners();
  }
}
