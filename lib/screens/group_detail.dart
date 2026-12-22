import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';

import '../app_state.dart';
import '../widgets/voice_bubble.dart';
import 'voice.dart';

/// 小社区内部页（动态 / 群聊聊天室 / 成员 / 申请审批 / 加入退出 / 群主设置）。
class GroupDetailPage extends StatefulWidget {
  const GroupDetailPage({super.key, required this.app, required this.groupId});
  final AppState app;
  final int groupId;

  @override
  State<GroupDetailPage> createState() => _GroupDetailPageState();
}

class _GroupDetailPageState extends State<GroupDetailPage>
    with SingleTickerProviderStateMixin {
  Map<String, dynamic>? group;
  List<dynamic> members = [];
  List<dynamic> requests = [];
  List<dynamic> posts = [];
  bool loading = true;
  String? error;
  late TabController _tabs;
  Timer? _chatTimer;

  // 聊天室
  final List<dynamic> chatMessages = [];
  final _chatInput = TextEditingController();
  bool _chatLoading = false;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 4, vsync: this);
    _load();
    _chatTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (mounted && _tabs.index == 1) _loadChat(silent: true);
    });
  }

  @override
  void dispose() {
    _chatTimer?.cancel();
    _tabs.dispose();
    _chatInput.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final d = await widget.app.api.get('/api/groups/${widget.groupId}');
      final g = d is Map ? Map<String, dynamic>.from(d) : <String, dynamic>{};
      group = g['group'] is Map ? Map<String, dynamic>.from(g['group'] as Map) : null;
      members = (g['members'] is List) ? List<dynamic>.from(g['members'] as List) : [];
      final role = group?['my_role']?.toString() ?? '';
      if (role == 'owner' || role == 'admin') {
        try {
          final r = await widget.app.api.get('/api/groups/${widget.groupId}/requests');
          requests = (r is Map && r['items'] is List)
              ? List<dynamic>.from(r['items'] as List)
              : [];
        } catch (_) {}
      }
      try {
        final p = await widget.app
            .api
            .get('/api/feed?group_id=${widget.groupId}&limit=10');
        posts = (p is Map && p['items'] is List)
            ? List<dynamic>.from(p['items'] as List)
            : [];
      } catch (_) {}
      if (mounted) setState(() => loading = false);
    } catch (e) {
      setState(() {
        error = e.toString();
        loading = false;
      });
    }
  }

  // 后端 /api/groups/{id} 返回 group.my_role（有值即已加入：owner/admin/member），
  // Web 端以 !!my_role 判断成员。旧代码误用不存在的 is_member 字段，导致已加入
  // 仍被判为未加入 → 反复提示"申请加入"、聊天室被锁。
  bool get _isMember {
    final role = group?['my_role']?.toString() ?? '';
    if (role.isNotEmpty) return true;
    if (group?['is_member'] == true || group?['is_member'] == 1) return true;
    // 兜底：members 数组里含当前用户也算成员
    final me = widget.app.user?['id'];
    if (me != null) {
      for (final m in members) {
        if (m is Map && (m['id'] == me || m['user_id'] == me)) return true;
      }
    }
    return false;
  }

  bool get _isOwner =>
      group?['my_role']?.toString() == 'owner' ||
      widget.app.user?['id'] == group?['owner_id'];

  Future<void> _join() async {
    try {
      await widget.app.api.post('/api/groups/${widget.groupId}/join');
      _snack('已申请加入');
      _load();
    } catch (e) {
      _snack(e.toString());
    }
  }

  Future<void> _approve(int uid, bool accept) async {
    try {
      await widget.app.api
          .post('/api/groups/${widget.groupId}/requests/$uid', {'approve': accept});
      _snack(accept ? '已通过' : '已拒绝');
      _load();
    } catch (e) {
      _snack(e.toString());
    }
  }

  Future<void> _leave() async {
    try {
      await widget.app.api.post('/api/groups/${widget.groupId}/leave');
      _snack('已退出');
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      _snack(e.toString());
    }
  }

  Future<void> _settings() async {
    final g = group;
    if (g == null) return;
    bool joinApproval = g['join_approval'] == true || g['join_approval'] == 1;
    bool postsPublic = !(g['posts_public'] == false || g['posts_public'] == 0);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text('${g['name'] ?? ''} · 设置'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('加入需要审核'),
                value: joinApproval,
                onChanged: (v) => setLocal(() => joinApproval = v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('群动态公开（关闭则仅成员可见）'),
                value: postsPublic,
                onChanged: (v) => setLocal(() => postsPublic = v),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('保存')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    try {
      await widget.app.api.put('/api/groups/${widget.groupId}/settings', {
        'join_approval': joinApproval,
        'posts_public': postsPublic,
      });
      _snack('设置已保存');
      _load();
    } catch (e) {
      _snack(e.toString());
    }
  }

  Future<void> _postToGroup() async {
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('在小社区发动态'),
        content: TextField(
          controller: ctrl,
          maxLines: 4,
          decoration: const InputDecoration(
              hintText: '分享点什么到小社区吧', border: OutlineInputBorder()),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('发布')),
        ],
      ),
    );
    if (ok != true || ctrl.text.trim().isEmpty) return;
    try {
      await widget.app.api.post('/api/posts', {
        'content': ctrl.text.trim(),
        'images': [],
        'visibility': 'public',
        'group_id': widget.groupId,
      });
      _snack('已发布');
      _load();
    } catch (e) {
      _snack(e.toString());
    }
  }

  // ---------- 聊天室 ----------
  Future<void> _loadChat({bool silent = false}) async {
    if (!silent) setState(() => _chatLoading = true);
    try {
      final d = await widget.app.api.get('/api/groups/${widget.groupId}/chat');
      final items = (d is Map && d['items'] is List)
          ? List<dynamic>.from(d['items'] as List)
          : <dynamic>[];
      if (mounted) setState(() => chatMessages
        ..clear()
        ..addAll(items));
    } catch (_) {
    } finally {
      if (mounted && !silent) setState(() => _chatLoading = false);
    }
  }

  Future<void> _sendChat() async {
    final text = _chatInput.text.trim();
    if (text.isEmpty) return;
    try {
      await widget.app.api.post('/api/groups/${widget.groupId}/chat', {'content': text});
      _chatInput.clear();
      _loadChat(silent: true);
    } catch (e) {
      _snack(e.toString());
    }
  }

  Future<void> _sendChatMedia({required bool image}) async {
    try {
      String url;
      if (image) {
        final picker = ImagePicker();
        final XFile? picked = await picker.pickImage(
          source: ImageSource.gallery,
          maxWidth: 1600,
          imageQuality: 85,
        );
        if (picked == null) return;
        final req = http.MultipartRequest(
          'POST',
          Uri.parse('${widget.app.api.baseUrl}/api/upload/media'),
        );
        req.headers['Authorization'] = 'Bearer ${widget.app.api.token}';
        req.files.add(await http.MultipartFile.fromPath('file', picked.path));
        final res = await req.send();
        final body = await res.stream.bytesToString();
        final data = jsonDecode(body);
        url = (data is Map ? (data['url'] ?? '') : '').toString();
        if (url.isEmpty) throw Exception('上传失败');
      } else {
        // 语音由 VoiceRecorderButton 上传后回调，这里不直接用
        return;
      }
      await widget.app.api
          .post('/api/groups/${widget.groupId}/chat', {'content': url, 'type': 'image'});
      _loadChat(silent: true);
    } catch (e) {
      _snack('发送失败：$e');
    }
  }

  Widget _chatContent(Map<String, dynamic> m) {
    final t = m['type']?.toString() ?? 'text';
    final content = m['content']?.toString() ?? '';
    final url = content.startsWith('http') ? content : '${widget.app.api.baseUrl}$content';
    if (t == 'image') {
      return ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Image.network(url,
            width: 180,
            errorBuilder: (_, __, ___) => Container(
                width: 180,
                height: 120,
                color: Colors.black12,
                child: const Icon(Icons.broken_image))),
      );
    }
    if (t == 'voice') {
      return VoiceBubble(
        url: url,
        duration: (m['duration'] is num) ? (m['duration'] as num).round() : 0,
      );
    }
    return Text(content);
  }

  Widget _buildChatTab() {
    final me = widget.app.user?['id'];
    if (!_isMember) {
      return Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.lock_outline, size: 40, color: Colors.grey),
          const SizedBox(height: 8),
          const Text('加入小社区后才能参与群聊'),
          const SizedBox(height: 12),
          FilledButton(onPressed: _join, child: const Text('申请加入')),
        ]),
      );
    }
    return Column(
      children: [
        Expanded(
          child: _chatLoading && chatMessages.isEmpty
              ? const Center(child: CircularProgressIndicator())
              : ListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: chatMessages.length,
                  itemBuilder: (_, i) {
                    final m = chatMessages[i] as Map<String, dynamic>;
                    final fromMe = m['user_id'] == me ||
                        m['from_id'] == me ||
                        m['is_mine'] == true;
                    return Align(
                      alignment: fromMe ? Alignment.centerRight : Alignment.centerLeft,
                      child: Container(
                        margin: const EdgeInsets.symmetric(vertical: 4),
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: fromMe
                              ? const Color(0xFFE8EAF6)
                              : const Color(0xFFEDEDED),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (!fromMe)
                              Text((m['display_name'] ?? m['author']?['display_name'] ?? '')
                                  .toString(),
                                  style: const TextStyle(
                                      fontSize: 10, color: Colors.grey)),
                            _chatContent(m),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: VoiceRecorderButton(
                    app: widget.app,
                    small: true,
                    onSend: (url, dur) async {
                      try {
                        await widget.app.api.post('/api/groups/${widget.groupId}/chat',
                            {'content': url, 'type': 'voice', 'duration': dur});
                        _loadChat(silent: true);
                      } catch (e) {
                        _snack(e.toString());
                      }
                    },
                  ),
                ),
                const SizedBox(height: 8),
                Row(children: [
                  IconButton(
                    tooltip: '发送图片',
                    icon: const Icon(Icons.image_outlined),
                    onPressed: () => _sendChatMedia(image: true),
                  ),
                  Expanded(
                    child: TextField(
                      controller: _chatInput,
                      decoration: const InputDecoration(
                        hintText: '输入消息…',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      onSubmitted: (_) => _sendChat(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(onPressed: _sendChat, child: const Text('发送')),
                ]),
              ],
            ),
          ),
        ),
      ],
    );
  }

  void _snack(String m) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final g = group;
    return Scaffold(
      appBar: AppBar(
        title: Text(g?['name']?.toString() ?? '小社区'),
        bottom: TabBar(
          controller: _tabs,
          tabs: const [
            Tab(text: '动态'),
            Tab(text: '群聊'),
            Tab(text: '成员'),
            Tab(text: '管理'),
          ],
        ),
        actions: [
          if (_isOwner)
            IconButton(
                tooltip: '设置',
                icon: const Icon(Icons.settings_outlined),
                onPressed: _settings),
        ],
      ),
      floatingActionButton: (_isMember && _tabs.index == 0)
          ? FloatingActionButton.extended(
              onPressed: _postToGroup,
              icon: const Icon(Icons.edit_outlined),
              label: const Text('发动态'),
            )
          : null,
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : error != null
              ? Center(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text('加载失败：$error'),
                    FilledButton(onPressed: _load, child: const Text('重试')),
                  ]),
                )
              : TabBarView(
                  controller: _tabs,
                  children: [
                    _buildFeedTab(),
                    _buildChatTab(),
                    _buildMembersTab(),
                    _buildManageTab(),
                  ],
                ),
    );
  }

  Widget _buildFeedTab() {
    final g = group;
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    Expanded(
                      child: Text(g?['name']?.toString() ?? '',
                          style: const TextStyle(
                              fontSize: 18, fontWeight: FontWeight.bold)),
                    ),
                    if (g?['posts_public'] == false || g?['posts_public'] == 0)
                      _Tag(text: '私密', color: Colors.purple),
                    if (g?['join_approval'] == true || g?['join_approval'] == 1)
                      Padding(
                        padding: const EdgeInsets.only(left: 4),
                        child: _Tag(text: '需审核', color: Colors.orange),
                      ),
                  ]),
                  const SizedBox(height: 6),
                  Text(g?['description']?.toString() ?? '暂无简介'),
                  const SizedBox(height: 8),
                  Text('${g?['member_count'] ?? members.length} 位成员',
                      style: const TextStyle(fontSize: 12, color: Colors.grey)),
                  const SizedBox(height: 8),
                  Row(children: [
                    if (!_isMember)
                      FilledButton(onPressed: _join, child: const Text('加入')),
                    if (_isMember)
                      OutlinedButton(onPressed: _leave, child: const Text('退出')),
                  ]),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          const Text('动态', style: TextStyle(fontWeight: FontWeight.bold)),
          if (posts.isEmpty)
            const Padding(
              padding: EdgeInsets.all(12),
              child: Text('小社区还没有动态'),
            ),
          for (final p in posts)
            Card(
              margin: const EdgeInsets.only(top: 8),
              child: ListTile(
                title: Text((p['content'] ?? '').toString(),
                    maxLines: 3, overflow: TextOverflow.ellipsis),
                subtitle: Text(
                    '${p['author']?['display_name'] ?? ''} · ${p['like_count'] ?? 0} 赞 ${p['comment_count'] ?? 0} 评论'),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildMembersTab() {
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Text('成员（${members.length}）',
            style: const TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 6),
        for (final m in members)
          ListTile(
            dense: true,
            leading: CircleAvatar(
              radius: 14,
              child: Text((m['display_name']?.toString() ?? '?').substring(0, 1)),
            ),
            title: Text(m['display_name']?.toString() ?? ''),
            subtitle: Text(m['role']?.toString() ?? ''),
          ),
      ],
    );
  }

  Widget _buildManageTab() {
    if (!_isOwner && group?['my_role']?.toString() != 'admin') {
      return const Center(child: Text('仅群主/管理员可管理'));
    }
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        const Text('入群申请',
            style: const TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 6),
        if (requests.isEmpty)
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text('暂无申请'),
          ),
        for (final r in requests)
          ListTile(
            dense: true,
            title: Text((r['display_name'] ??
                    r['user']?['display_name'] ??
                    '用户')
                .toString()),
            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
              IconButton(
                icon: const Icon(Icons.check, color: Colors.green),
                onPressed: () =>
                    _approve((r['id'] ?? r['user_id']) as int, true),
              ),
              IconButton(
                icon: const Icon(Icons.close, color: Colors.red),
                onPressed: () =>
                    _approve((r['id'] ?? r['user_id']) as int, false),
              ),
            ]),
          ),
        const SizedBox(height: 16),
        OutlinedButton.icon(
          icon: const Icon(Icons.settings_outlined),
          label: const Text('社区设置'),
          onPressed: _settings,
        ),
      ],
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag({required this.text, required this.color});
  final String text;
  final Color color;
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: color.withOpacity(0.5)),
      ),
      child: Text(text, style: TextStyle(fontSize: 10, color: color)),
    );
  }
}
