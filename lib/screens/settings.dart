import 'package:flutter/material.dart';

import '../app_state.dart';

/// 设置页：个人账户 + 隐私设置 + 密保 + 检查更新。
class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key, required this.app});
  final AppState app;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  final _name = TextEditingController();
  final _question = TextEditingController();
  final _answer = TextEditingController();
  bool activated = false;
  String questionText = '';
  Map<String, dynamic> privacy = {};
  bool loading = true;

  @override
  void initState() {
    super.initState();
    _name.text = widget.app.user?['display_name']?.toString() ?? '';
    _load();
  }

  Future<void> _load() async {
    try {
      final d = await widget.app.api.get('/api/auth/security-status');
      final p = await widget.app.api.get('/api/me/privacy');
      if (mounted) {
        setState(() {
          activated = d is Map && d['activated'] == true;
          questionText = d is Map ? (d['question']?.toString() ?? '') : '';
          privacy = p is Map && p['privacy'] is Map
              ? Map<String, dynamic>.from(p['privacy'] as Map)
              : {};
          loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> _saveProfile() async {
    try {
      await widget.app.api.put('/api/me/profile', {'display_name': _name.text.trim()});
      await widget.app.loadMe();
      _snack('资料已更新');
    } catch (e) {
      _snack(e.toString());
    }
  }

  Future<void> _saveSecurity() async {
    if (_question.text.trim().isEmpty || _answer.text.trim().isEmpty) {
      _snack('请填写密保问题和答案');
      return;
    }
    try {
      await widget.app.api.post('/api/auth/security-question', {
        'question': _question.text.trim(),
        'answer': _answer.text.trim(),
      });
      _question.clear();
      _answer.clear();
      _load();
      _snack('密保问题已保存');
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

  Future<void> _checkUpdate() async {
    try {
      final d = await widget.app.api.get('/downloads/version.json');
      if (!mounted) return;
      final latest = d is Map ? (d['version']?.toString() ?? '') : '';
      final build = d is Map ? (d['build'] is int ? d['build'] as int : 0) : 0;
      final url = d is Map ? (d['url']?.toString() ?? '') : '';
      showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('检查更新'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('当前版本：0.5.0（build 16）'),
              const SizedBox(height: 8),
              Text('最新版本：$latest（build $build）'),
              const SizedBox(height: 8),
              Text('下载：${widget.app.api.fullUrl(url)}',
                  style: const TextStyle(fontSize: 12)),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('关闭')),
          ],
        ),
      );
    } catch (e) {
      _snack('检查更新失败：$e');
    }
  }

  void _snack(String msg) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final u = widget.app.user ?? const <String, dynamic>{};
    return Scaffold(
      appBar: AppBar(title: const Text('设置')),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Card(
                  child: ListTile(
                    leading: CircleAvatar(
                      radius: 22,
                      backgroundImage: u['avatar'] != null && u['avatar'].toString().isNotEmpty
                          ? NetworkImage(widget.app.api.fullUrl(u['avatar'].toString()))
                          : null,
                      child: u['avatar'] == null || u['avatar'].toString().isEmpty
                          ? Text((u['display_name']?.toString() ?? '?').substring(0, 1))
                          : null,
                    ),
                    title: Text(u['display_name']?.toString() ?? '',
                        style: const TextStyle(fontWeight: FontWeight.bold)),
                    subtitle: Text(
                        '#${u['id'] ?? ''}${u['custom_id'] != null && u['custom_id'].toString().isNotEmpty ? ' @${u['custom_id']}' : ''} · 积分 ${u['points'] ?? 0}'),
                  ),
                ),
                const SizedBox(height: 12),
                const Text('个人资料', style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                TextField(
                  controller: _name,
                  decoration: const InputDecoration(
                      labelText: '昵称', border: OutlineInputBorder()),
                ),
                const SizedBox(height: 8),
                FilledButton(onPressed: _saveProfile, child: const Text('保存资料')),
                const SizedBox(height: 24),
                const Text('隐私设置', style: TextStyle(fontWeight: FontWeight.bold)),
                SwitchListTile(
                  title: const Text('允许陌生人提及我'),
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
                const SizedBox(height: 16),
                const Text('密保问题', style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                Text(activated
                    ? '已设置：$questionText'
                    : '尚未设置。设置后忘记密码时可通过密保问题找回。'),
                const SizedBox(height: 8),
                TextField(
                  controller: _question,
                  decoration: const InputDecoration(
                      labelText: '密保问题（例如：你最喜欢的一首歌？）',
                      border: OutlineInputBorder()),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _answer,
                  obscureText: true,
                  decoration: const InputDecoration(
                      labelText: '密保答案', border: OutlineInputBorder()),
                ),
                const SizedBox(height: 8),
                FilledButton(
                    onPressed: _saveSecurity,
                    child: Text(activated ? '修改密保' : '设置密保')),
                const SizedBox(height: 24),
                const Text('关于', style: TextStyle(fontWeight: FontWeight.bold)),
                ListTile(
                  dense: true,
                  leading: const Icon(Icons.system_update_alt),
                  title: const Text('检查更新'),
                  trailing: const Text('0.5.0'),
                  onTap: _checkUpdate,
                ),
                const SizedBox(height: 8),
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
