import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';

import '../app_state.dart';
import 'voice.dart';

/// 群聊内部页：消息 + 成员管理 + 邀请 + 退出。
class ChatGroupPage extends StatefulWidget {
  const ChatGroupPage({super.key, required this.app, required this.chatId, required this.name});
  final AppState app;
  final int chatId;
  final String name;

  @override
  State<ChatGroupPage> createState() => _ChatGroupPageState();
}

class _ChatGroupPageState extends State<ChatGroupPage> {
  List<dynamic> messages = [];
  List<dynamic> members = [];
  Map<String, dynamic>? info;
  final _input = TextEditingController();
  bool loading = true;
  String? error;

  @override
  void initState() {
    super.initState();
    _loadAll();
  }

  Future<void> _loadAll() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final m = await widget.app.api.get('/api/chats/${widget.chatId}/messages');
      setState(() {
        messages = (m is Map && m['items'] is List) ? List<dynamic>.from(m['items'] as List) : [];
      });
      try {
        final d = await widget.app.api.get('/api/chats/${widget.chatId}');
        final infoMap = (d is Map && d['group'] is Map)
            ? Map<String, dynamic>.from(d['group'] as Map)
            : (d is Map && d['chat'] is Map
                ? Map<String, dynamic>.from(d['chat'] as Map)
                : (d is Map ? Map<String, dynamic>.from(d) : null));
        final memList = (d is Map && d['members'] is List)
            ? List<dynamic>.from(d['members'] as List)
            : const <dynamic>[];
        if (mounted) {
          setState(() {
            info = infoMap;
            members = memList;
          });
        }
      } catch (_) {}
      if (mounted) setState(() => loading = false);
    } catch (e) {
      setState(() {
        error = e.toString();
        loading = false;
      });
    }
  }

  Future<void> _load() async {
    try {
      final d = await widget.app.api.get('/api/chats/${widget.chatId}/messages');
      setState(() {
        messages = (d is Map && d['items'] is List) ? List<dynamic>.from(d['items'] as List) : [];
      });
    } catch (_) {}
  }

  Future<void> _send() async {
    if (_input.text.trim().isEmpty) return;
    try {
      await widget.app.api
          .post('/api/chats/${widget.chatId}/messages', {'content': _input.text.trim()});
      _input.clear();
      _load();
    } catch (e) {
      _snack(e.toString());
    }
  }

  Future<void> _sendImage() async {
    try {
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
      final url = (data is Map ? (data['url'] ?? '') : '').toString();
      if (url.isEmpty) throw Exception('上传失败');
      await widget.app.api.post(
        '/api/chats/${widget.chatId}/messages',
        {'content': url, 'type': 'image'},
      );
      _load();
    } catch (e) {
      _snack('发送图片失败：$e');
    }
  }

  bool get _isOwner {
    final me = widget.app.user?['id'];
    return info != null && info!['owner_id'] == me;
  }

  Future<void> _invite() async {
    // 先搜索用户，再邀请
    final ctrl = TextEditingController();
    List<dynamic> users = [];
    bool searching = false;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('邀请成员'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(children: [
                Expanded(
                  child: TextField(
                    controller: ctrl,
                    decoration: const InputDecoration(
                        hintText: '搜索用户（昵称/ID）', border: OutlineInputBorder()),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.search),
                  onPressed: () async {
                    if (ctrl.text.trim().isEmpty) return;
                    setLocal(() => searching = true);
                    try {
                      final d = await widget.app.api
                          .get('/api/search/users?q=${Uri.encodeComponent(ctrl.text.trim())}');
                      setLocal(() {
                        users = (d is Map && d['items'] is List) ? d['items'] as List : const [];
                        searching = false;
                      });
                    } catch (e) {
                      setLocal(() => searching = false);
                    }
                  },
                ),
              ]),
              if (searching) const LinearProgressIndicator(),
              SizedBox(
                width: 320,
                height: 240,
                child: ListView(
                  children: [
                    for (final u in users)
                      ListTile(
                        dense: true,
                        title: Text((u['display_name'] ?? '').toString()),
                        subtitle: Text('#${u['id']}'),
                        trailing: TextButton(
                          onPressed: () async {
                            try {
                              await widget.app.api.post(
                                  '/api/chats/${widget.chatId}/invite', {'user_ids': [u['id']]});
                              Navigator.pop(ctx);
                              _snack('已邀请');
                              _loadAll();
                            } catch (e) {
                              _snack(e.toString());
                            }
                          },
                          child: const Text('邀请'),
                        ),
                      ),
                    if (!searching && users.isEmpty)
                      const Padding(
                        padding: EdgeInsets.all(16),
                        child: Text('输入关键词搜索用户'),
                      ),
                  ],
                ),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('关闭')),
          ],
        ),
      ),
    );
  }

  Future<void> _kick(dynamic m) async {
    final uid = m['user_id'] ?? m['id'];
    if (uid == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('移出成员「${m['display_name'] ?? m['user']?['display_name'] ?? ''}」？'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('移出')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await widget.app.api.post('/api/chats/${widget.chatId}/kick/$uid');
      _snack('已移出');
      _loadAll();
    } catch (e) {
      _snack(e.toString());
    }
  }

  Future<void> _leave() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('退出群聊？'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('退出')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await widget.app.api.post('/api/chats/${widget.chatId}/leave');
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      _snack(e.toString());
    }
  }

  Widget _buildContent(Map<String, dynamic> m) {
    final t = m['type']?.toString() ?? 'text';
    final content = m['content']?.toString() ?? '';
    final url = content.startsWith('http')
        ? content
        : '${widget.app.api.baseUrl}$content';
    if (t == 'image' || content.toLowerCase().endsWith('.jpg') ||
        content.toLowerCase().endsWith('.png') ||
        content.toLowerCase().endsWith('.jpeg') ||
        content.toLowerCase().endsWith('.webp')) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Image.network(
          url,
          width: 180,
          errorBuilder: (_, __, ___) => Container(
            width: 180,
            height: 120,
            color: Colors.black12,
            child: const Icon(Icons.broken_image),
          ),
        ),
      );
    }
    if (t == 'voice') {
      return Row(mainAxisSize: MainAxisSize.min, children: [
        const Icon(Icons.volume_up, size: 18),
        const SizedBox(width: 6),
        Text('${m['duration'] ?? 0} 秒语音'),
      ]);
    }
    return Text(content);
  }

  void _snack(String m) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
    }
  }

  void _showMembers() {
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: Row(children: [
                Text('成员（${members.length}）',
                    style: const TextStyle(fontWeight: FontWeight.bold)),
                const Spacer(),
                if (_isOwner)
                  FilledButton.tonalIcon(
                    onPressed: () {
                      Navigator.pop(ctx);
                      _invite();
                    },
                    icon: const Icon(Icons.person_add, size: 18),
                    label: const Text('邀请'),
                  ),
              ]),
            ),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 320),
              child: ListView(
                children: [
                  for (final m in members)
                    ListTile(
                      dense: true,
                      leading: const Icon(Icons.person),
                      title: Text((m['display_name'] ?? m['user']?['display_name'] ?? '')
                          .toString()),
                      subtitle: Text((m['role'] ?? '').toString()),
                      trailing: (_isOwner && m['user_id'] != info?['owner_id'])
                          ? IconButton(
                              icon: const Icon(Icons.remove_circle_outline, color: Colors.red),
                              onPressed: () {
                                Navigator.pop(ctx);
                                _kick(m);
                              },
                            )
                          : null,
                    ),
                  if (members.isEmpty)
                    const Padding(padding: EdgeInsets.all(16), child: Text('暂无成员信息')),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final me = widget.app.user?['id'];
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.name),
        actions: [
          IconButton(
            tooltip: '成员',
            icon: const Icon(Icons.people_outline),
            onPressed: _showMembers,
          ),
          PopupMenuButton<String>(
            onSelected: (v) {
              if (v == 'invite') _invite();
              if (v == 'leave') _leave();
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'invite', child: Text('邀请成员')),
              PopupMenuItem(value: 'leave', child: Text('退出群聊')),
            ],
          ),
        ],
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : error != null
              ? Center(child: Text('加载失败：$error'))
              : Column(
                  children: [
                    Expanded(
                      child: ListView.builder(
                        padding: const EdgeInsets.all(12),
                        itemCount: messages.length,
                        itemBuilder: (_, i) {
                          final m = messages[i] as Map<String, dynamic>;
                          final fromMe = m['user_id'] == me || m['from_id'] == me;
                          return Align(
                            alignment: fromMe ? Alignment.centerRight : Alignment.centerLeft,
                            child: Container(
                              margin: const EdgeInsets.symmetric(vertical: 4),
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: fromMe
                                    ? Colors.indigo.withOpacity(0.15)
                                    : Colors.grey.withOpacity(0.15),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if (!fromMe)
                                    Text((m['display_name'] ?? '').toString(),
                                        style: const TextStyle(
                                            fontSize: 10, color: Colors.grey)),
                                  _buildContent(m),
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
                                    await widget.app.api.post(
                                      '/api/chats/${widget.chatId}/messages',
                                      {'content': url, 'type': 'voice', 'duration': dur},
                                    );
                                    _load();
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
                                onPressed: _sendImage,
                              ),
                              Expanded(
                                child: TextField(
                                  controller: _input,
                                  decoration: const InputDecoration(
                                    hintText: '输入消息…',
                                    border: OutlineInputBorder(),
                                    isDense: true,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              FilledButton(onPressed: _send, child: const Text('发送')),
                            ]),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
    );
  }
}
