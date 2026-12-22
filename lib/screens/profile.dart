import 'package:flutter/material.dart';

import '../app_state.dart';

/// 个人账户信息页（复刻：头像/昵称/识别码/积分/头衔/隐私设置/签到/积分明细/退出）。
class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key, required this.app});
  final AppState app;

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  Map<String, dynamic>? me;
  Map<String, dynamic> privacy = {};
  Map<String, dynamic> checkin = {};
  List<dynamic> points = [];
  bool loading = true;
  String? error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final r = await widget.app.api.get('/api/auth/me');
      me = r is Map && r['user'] is Map
          ? Map<String, dynamic>.from(r['user'] as Map)
          : null;
      final p = await widget.app.api.get('/api/me/privacy');
      privacy = p is Map && p['privacy'] is Map
          ? Map<String, dynamic>.from(p['privacy'] as Map)
          : {};
      final c = await widget.app.api.get('/api/checkin/status');
      checkin = c is Map ? Map<String, dynamic>.from(c) : {};
      final h = await widget.app.api.get('/api/points/history');
      points = (h is Map && h['items'] is List) ? h['items'] as List : const [];
      if (mounted) setState(() => loading = false);
    } catch (e) {
      setState(() {
        error = e.toString();
        loading = false;
      });
    }
  }

  Future<void> _checkin() async {
    try {
      final d = await widget.app.api.post('/api/checkin');
      _snack('签到成功！获得 ${d['points']} 积分，已连签 ${d['streak']} 天');
      _load();
    } catch (e) {
      _snack(e.toString());
    }
  }

  Future<void> _togglePrivacy(String key, bool v) async {
    final next = Map<String, dynamic>.from(privacy)..[key] = v;
    try {
      await widget.app.api.put('/api/me/privacy', next);
      setState(() => privacy = next);
      _snack('已保存');
    } catch (e) {
      _snack(e.toString());
    }
  }

  void _snack(String m) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final u = me ?? const <String, dynamic>{};
    return Scaffold(
      appBar: AppBar(title: const Text('个人账户')),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : error != null
              ? Center(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text('加载失败：$error'),
                    FilledButton(onPressed: _load, child: const Text('重试')),
                  ]),
                )
              : ListView(
                  padding: const EdgeInsets.all(12),
                  children: [
                    Card(
                      child: ListTile(
                        leading: CircleAvatar(
                          radius: 26,
                          backgroundImage: u['avatar'] != null &&
                                  u['avatar'].toString().isNotEmpty
                              ? NetworkImage(widget.app.api.fullUrl(u['avatar'].toString()))
                              : null,
                          child: u['avatar'] == null ||
                                  u['avatar'].toString().isEmpty
                              ? Text((u['display_name']?.toString() ?? '?').substring(0, 1))
                              : null,
                        ),
                        title: Text(u['display_name']?.toString() ?? '',
                            style: const TextStyle(fontWeight: FontWeight.bold)),
                        subtitle: Text(
                            '#${u['id'] ?? ''}${u['custom_id'] != null && u['custom_id'].toString().isNotEmpty ? ' @${u['custom_id']}' : ''}\n'
                            '积分：${u['points'] ?? 0}${u['official_title'] != null && u['official_title'].toString().isNotEmpty ? ' · ${u['official_title']}' : ''}'),
                        isThreeLine: true,
                      ),
                    ),
                    Card(
                      child: ListTile(
                        leading: const Icon(Icons.event_available),
                        title: Text(checkin['checked_today'] == true
                            ? '今日已签到 · 已连签 ${checkin['streak'] ?? 0} 天'
                            : '今日未签到'),
                        trailing: checkin['checked_today'] == true
                            ? null
                            : FilledButton.tonal(
                                onPressed: _checkin, child: const Text('签到')),
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text('隐私设置', style: TextStyle(fontWeight: FontWeight.bold)),
                    SwitchListTile(
                      title: const Text('允许陌生人撤回/提及我'),
                      value: privacy['allow_stranger_mention'] == true,
                      onChanged: (v) => _togglePrivacy('allow_stranger_mention', v),
                    ),
                    SwitchListTile(
                      title: const Text('允许陌生人加好友'),
                      value: privacy['allow_stranger_friend'] == true,
                      onChanged: (v) => _togglePrivacy('allow_stranger_friend', v),
                    ),
                    SwitchListTile(
                      title: const Text('私信需要确认'),
                      value: privacy['dm_confirm'] == true,
                      onChanged: (v) => _togglePrivacy('dm_confirm', v),
                    ),
                    SwitchListTile(
                      title: const Text('好友申请自动通过'),
                      value: privacy['friend_auto_accept'] == true,
                      onChanged: (v) => _togglePrivacy('friend_auto_accept', v),
                    ),
                    const SizedBox(height: 8),
                    const Text('积分明细', style: TextStyle(fontWeight: FontWeight.bold)),
                    for (final p in points)
                      ListTile(
                        dense: true,
                        title: Text((p['reason'] ?? '').toString()),
                        trailing: Text(
                          '${(p['delta'] ?? 0) > 0 ? '+' : ''}${p['delta'] ?? 0}',
                          style: TextStyle(
                              color: (p['delta'] ?? 0) >= 0
                                  ? Colors.green
                                  : Colors.red),
                        ),
                      ),
                    if (points.isEmpty)
                      const Padding(
                          padding: EdgeInsets.all(8), child: Text('暂无积分记录')),
                    const SizedBox(height: 16),
                    OutlinedButton.icon(
                      onPressed: () async {
                        await widget.app.logout();
                        if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
                      },
                      icon: const Icon(Icons.logout),
                      label: const Text('退出登录'),
                    ),
                  ],
                ),
    );
  }
}
