import 'dart:async';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../app_state.dart';
import '../widgets/voice_bubble.dart';
import 'voice.dart';
import 'dm_start.dart';
import 'chatgroup.dart';

/// 私信页：私信会话 + 群聊（两栏切换）。小社区聊天室不在这里。
class DmPage extends StatefulWidget {
  const DmPage({super.key, required this.app});
  final AppState app;

  @override
  State<DmPage> createState() => _DmPageState();
}

class _DmPageState extends State<DmPage> with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  int tab = 0; // 0=私信 1=群聊
  List<dynamic> conversations = [];
  List<dynamic> chats = [];
  List<dynamic> dmRequests = [];
  bool loading = true;
  String? error;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
    _load();
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final d = await widget.app.api.get('/api/dm/conversations');
      conversations =
          (d is Map && d['items'] is List) ? List<dynamic>.from(d['items'] as List) : [];
      try {
        final c = await widget.app.api.get('/api/chats');
        chats = (c is Map && c['items'] is List) ? List<dynamic>.from(c['items'] as List) : [];
      } catch (_) {}
      try {
        final r = await widget.app.api.get('/api/dm/requests');
        dmRequests = (r is Map && r['items'] is List) ? List<dynamic>.from(r['items'] as List) : [];
      } catch (_) {}
      if (mounted) setState(() => loading = false);
      // 同步全局未读角标
      int sum = 0;
      for (final c in conversations) {
        if (c is Map && c['unread'] is num) sum += (c['unread'] as num).round();
      }
      if (widget.app.unreadDM != sum) {
        widget.app.unreadDM = sum;
        widget.app.notifyListeners();
      }
    } catch (e) {
      setState(() {
        error = e.toString();
        loading = false;
      });
    }
  }

  Future<void> _newChat() async {
    final name = TextEditingController();
    final num = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('创建群聊'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: name,
              decoration: const InputDecoration(
                  labelText: '群聊名称', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: num,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                  labelText: '群号（可选，数字）', border: OutlineInputBorder()),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true), child: const Text('创建')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await widget.app.api.post('/api/chats', {
        'name': name.text.trim(),
        'number': int.tryParse(num.text.trim()),
      });
      _load();
    } catch (e) {
      _snack(e.toString());
    }
  }

  void _snack(String msg) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    }
  }

  /// 取名字首字，空昵称兜底为「?」，避免空字符串 substring 崩溃。
  String _initial(String? s) {
    final t = (s ?? '').trim();
    return t.isEmpty ? '?' : t.substring(0, 1);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // 关闭 M3 表面染色与滚动阴影叠加，避免与外层 Scaffold 叠出"阴影笼罩"。
      backgroundColor: Theme.of(context).colorScheme.surface,
      appBar: AppBar(
        elevation: 0,
        scrolledUnderElevation: 0,
        shadowColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        title: Text(tab == 0 ? '私信' : '群聊'),
        actions: [
          if (tab == 0)
            IconButton(
              tooltip: '发起私信',
              icon: const Icon(Icons.edit_outlined),
              onPressed: () {
                Navigator.of(context)
                    .push(MaterialPageRoute(builder: (_) => StartDmPage(app: widget.app)))
                    .then((_) => _load());
              },
            ),
          if (tab == 1)
            IconButton(
              tooltip: '创建群聊',
              icon: const Icon(Icons.group_add_outlined),
              onPressed: _newChat,
            ),
          IconButton(
            tooltip: '刷新',
            icon: const Icon(Icons.refresh),
            onPressed: _load,
          ),
        ],
        bottom: TabBar(
          controller: _tabs,
          onTap: (i) => setState(() => tab = i),
          tabs: const [
            Tab(text: '私信'),
            Tab(text: '群聊'),
          ],
        ),
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : error != null
              ? Center(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text('加载失败：$error'),
                    FilledButton(onPressed: _load, child: const Text('重试')),
                  ]),
                )
              : tab == 0
                  ? _buildDmList()
                  : _buildChatList(),
    );
  }

  Widget _buildDmList() {
    final children = <Widget>[];
    if (dmRequests.isNotEmpty) {
      children.add(const Padding(
        padding: EdgeInsets.fromLTRB(12, 8, 12, 0),
        child: Text('私信申请', style: TextStyle(fontWeight: FontWeight.bold)),
      ));
      for (final r in dmRequests) {
        final from = r['from'] is Map ? r['from'] as Map : const {};
        children.add(ListTile(
          dense: true,
          leading: const Icon(Icons.mark_email_unread_outlined),
          title: Text((from['display_name'] ?? '用户').toString()),
          subtitle: Text((r['last_message'] ?? '').toString()),
          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
            IconButton(
              icon: const Icon(Icons.check, color: Colors.green),
              onPressed: () async {
                try {
                  await widget.app.api.post('/api/dm/requests/${from['id']}/accept');
                  _load();
                } catch (e) {
                  _snack(e.toString());
                }
              },
            ),
            IconButton(
              icon: const Icon(Icons.close, color: Colors.red),
              onPressed: () async {
                try {
                  await widget.app.api.post('/api/dm/requests/${from['id']}/ignore');
                  _load();
                } catch (e) {
                  _snack(e.toString());
                }
              },
            ),
          ]),
        ));
      }
    }
    if (conversations.isEmpty) {
      children.add(const Padding(
        padding: EdgeInsets.all(32),
        child: Center(child: Text('还没有私信会话')),
      ));
    }
    for (final c in conversations) {
      final conv = c as Map<String, dynamic>;
      final peer = conv['peer'] is Map ? conv['peer'] as Map<String, dynamic> : <String, dynamic>{};
      final last = conv['last'] is Map ? conv['last'] as Map<String, dynamic> : <String, dynamic>{};
      final t = last['type']?.toString() ?? 'text';
      final preview = t == 'image'
          ? '[图片]'
          : t == 'voice'
              ? '[语音] ${last['duration'] ?? 0}s'
              : t == 'video'
                  ? '[视频]'
                  : (last['content']?.toString() ?? '');
      children.add(ListTile(
        leading: CircleAvatar(
          backgroundImage: peer['avatar'] != null && peer['avatar'].toString().isNotEmpty
              ? NetworkImage(widget.app.api.fullUrl(peer['avatar'].toString()))
              : null,
          child: peer['avatar'] == null || peer['avatar'].toString().isEmpty
              ? Text(_initial(peer['display_name']?.toString()))
              : null,
        ),
        title: Row(children: [
          Text(peer['display_name']?.toString() ?? '用户',
              style: const TextStyle(fontWeight: FontWeight.w600)),
          if (peer['official_badge'] == true || peer['official_title'] != null && peer['official_title'] != '')
            Padding(
              padding: const EdgeInsets.only(left: 4),
              child: _Badge(text: (peer['official_title']?.toString() ?? '官方')),
            ),
        ]),
        subtitle: Text(preview, maxLines: 1, overflow: TextOverflow.ellipsis),
        trailing: (conv['unread'] is num && (conv['unread'] as num) > 0)
            ? Badge(
                label: Text(conv['unread'] > 99
                    ? '99+'
                    : '${(conv['unread'] as num).round()}'),
              )
            : null,
        onTap: () {
          final uid = peer['id'] as int? ?? 0;
          Navigator.of(context)
              .push(MaterialPageRoute(
                  builder: (_) => DmChatPage(
                        app: widget.app,
                        uid: uid,
                        name: peer['display_name']?.toString(),
                      )))
              .then((_) {
            _load();
            widget.app.refreshUnreadDM();
          });
        },
      ));
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(children: children),
    );
  }

  Future<void> _joinByNumber() async {
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('凭群号加入'),
        content: TextField(
          controller: ctrl,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
              labelText: '群号', border: OutlineInputBorder()),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true), child: const Text('加入')),
        ],
      ),
    );
    if (ok != true || ctrl.text.trim().isEmpty) return;
    try {
      await widget.app.api.post(
          '/api/chats/join-by-number', {'group_id': int.parse(ctrl.text.trim())});
      _snack('已加入群聊');
      _load();
    } catch (e) {
      _snack(e.toString());
    }
  }

  Widget _buildChatList() {
    if (chats.isEmpty) {
      return RefreshIndicator(
        onRefresh: _load,
        child: ListView(children: const [
          SizedBox(height: 120),
          Center(child: Text('还没有群聊，点右上角创建')),
        ]),
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(8),
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(children: [
              Text('我的群聊（${chats.length}）',
                  style: const TextStyle(fontWeight: FontWeight.bold)),
              const Spacer(),
              TextButton.icon(
                onPressed: _joinByNumber,
                icon: const Icon(Icons.login, size: 18),
                label: const Text('凭群号加入'),
              ),
            ]),
          ),
          for (final c0 in chats)
            _chatTile(c0 as Map<String, dynamic>),
        ],
      ),
    );
  }

  Widget _chatTile(Map<String, dynamic> c) {
    return ListTile(
            leading: CircleAvatar(
              child: Text(_initial(c['name']?.toString())),
            ),
            title: Text(c['name']?.toString() ?? '群聊',
                style: const TextStyle(fontWeight: FontWeight.w600)),
            subtitle: Text('${c['member_count'] ?? 0} 人 · 群号 ${c['id'] ?? '-'}'),
            onTap: () {
              Navigator.of(context)
                  .push(MaterialPageRoute(
                      builder: (_) => ChatGroupPage(
                            app: widget.app,
                            chatId: c['id'] as int,
                            name: c['name']?.toString() ?? '群聊',
                          )))
                  .then((_) => _load());
            },
          );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.text});
  final String text;
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(
        color: Colors.amber.withOpacity(0.2),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: Colors.amber.withOpacity(0.6)),
      ),
      child: Text(text, style: const TextStyle(fontSize: 10, color: Colors.orange)),
    );
  }
}

class DmChatPage extends StatefulWidget {
  const DmChatPage({super.key, required this.app, required this.uid, this.name});
  final AppState app;
  final int uid;
  final String? name;

  @override
  State<DmChatPage> createState() => _DmChatPageState();
}

class _DmChatPageState extends State<DmChatPage> {
  final List<dynamic> messages = [];
  final ScrollController _scroll = ScrollController();
  Timer? _pollTimer;
  final _input = TextEditingController();
  bool loading = true; // 首次加载
  bool loadingMore = false;
  bool sending = false;
  bool hasMore = true;
  String? error;
  int _seq = 0;
  bool _jumpToBottom = false;

  @override
  void initState() {
    super.initState();
    _jumpToBottom = true;
    _load(initial: true);
    _scroll.addListener(_onScroll);
    // 定时刷新：每 4 秒检查是否有新消息（对方发来的）
    _pollTimer = Timer.periodic(const Duration(seconds: 4), (_) {
      if (mounted && !loading) _refreshNew();
    });
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _scroll.removeListener(_onScroll);
    _scroll.dispose();
    _input.dispose();
    super.dispose();
  }

  void _onScroll() {
    // 滚到顶部时加载更早的消息
    if (_scroll.hasClients && _scroll.offset <= 80 && hasMore && !loadingMore && !loading) {
      _loadMore();
    }
  }

  Future<void> _load({bool initial = false, int? before}) async {
    if (initial) {
      setState(() {
        loading = true;
        error = null;
      });
    }
    try {
      final q = before != null ? '?before=$before' : '';
      final d = await widget.app.api.get('/api/dm/with/${widget.uid}$q');
      final items = (d is Map && d['items'] is List)
          ? List<dynamic>.from(d['items'] as List)
          : <dynamic>[];
      if (!mounted) return;
      setState(() {
        if (initial) {
          messages
            ..clear()
            ..addAll(items);
          hasMore = items.length >= 50;
        } else {
          messages.insertAll(0, items);
          if (items.length < 50) hasMore = false;
        }
        loading = false;
      });
      if (initial && messages.isNotEmpty && _jumpToBottom) {
        // 首次进入滚到底部
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        error = e.toString();
        loading = false;
      });
    }
  }

  /// 静默刷新最新消息（不重载整页、不跳滚动位置）。
  Future<void> _refreshNew() async {
    try {
      final d = await widget.app.api.get('/api/dm/with/${widget.uid}');
      final items = (d is Map && d['items'] is List)
          ? List<dynamic>.from(d['items'] as List)
          : <dynamic>[];
      if (!mounted || items.isEmpty) return;
      final hadPending = messages.any((m) => m is Map && m['_pending'] == true);
      // 合并：保留本地 pending 的，补上服务端新的（id 更大的）
      final ids = messages.where((m) => m is Map && m['id'] != null).map((m) => m['id']).toSet();
      final newOnes = items.where((m) => !ids.contains(m['id'])).toList();
      if (newOnes.isEmpty) return;
      final atBottom = !_scroll.hasClients ||
          _scroll.position.pixels >= _scroll.position.maxScrollExtent - 60;
      setState(() {
        // 把服务端最新放在 pending 之前
        if (hadPending) {
          final pendings = messages.where((m) => m is Map && m['_pending'] == true).toList();
          messages.removeWhere((m) => m is Map && m['_pending'] == true);
          messages.addAll(newOnes);
          messages.addAll(pendings);
        } else {
          messages.addAll(newOnes);
        }
      });
      if (atBottom) _scrollToBottomSoon();
    } catch (_) {}
  }

  Future<void> _loadMore() async {
    if (loadingMore || messages.isEmpty) return;
    final firstId = messages.first is Map
        ? (messages.first as Map)['id'] as int?
        : null;
    if (firstId == null) return;
    setState(() => loadingMore = true);
    try {
      final d = await widget.app.api.get('/api/dm/with/${widget.uid}?before=$firstId');
      final items = (d is Map && d['items'] is List)
          ? List<dynamic>.from(d['items'] as List)
          : <dynamic>[];
      if (!mounted) return;
      setState(() {
        if (items.isEmpty) {
          hasMore = false;
        } else {
          messages.insertAll(0, items);
          if (items.length < 50) hasMore = false;
        }
        loadingMore = false;
      });
    } catch (_) {
      if (mounted) setState(() => loadingMore = false);
    }
  }

  void _appendMessageFromServer(Map<String, dynamic> json, {int? localId}) {
    if (localId != null) {
      final idx = messages.indexWhere((m) => m is Map && m['_localId'] == localId);
      if (idx >= 0) {
        final merged = Map<String, dynamic>.from(json);
        merged['_localId'] = localId;
        messages[idx] = merged;
        return;
      }
    }
    if (json['id'] != null &&
        messages.any((m) => m is Map && m['id'] == json['id'])) {
      return;
    }
    messages.add(json);
  }

  Future<void> _sendText() async {
    final text = _input.text.trim();
    if (text.isEmpty || sending) return;
    final me = widget.app.user?['id'];
    final localId = --_seq;
    final optimistic = <String, dynamic>{
      'id': localId,
      'from_id': me,
      'to_id': widget.uid,
      'content': text,
      'type': 'text',
      'created_at': DateTime.now().millisecondsSinceEpoch,
      '_localId': localId,
      '_pending': true,
    };
    setState(() {
      messages.add(optimistic);
      sending = true;
    });
    _input.clear();
    _scrollToBottomSoon();
    try {
      final d = await widget.app.api.post('/api/dm', {
        'to_id': widget.uid,
        'content': text,
      });
      if (!mounted) return;
      final json = (d is Map && d['message'] is Map)
          ? Map<String, dynamic>.from(d['message'] as Map)
          : (d is Map ? Map<String, dynamic>.from(d) : <String, dynamic>{});
      setState(() {
        _appendMessageFromServer(json, localId: localId);
        sending = false;
      });
      _scrollToBottomSoon();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        messages.removeWhere((m) => m is Map && m['_localId'] == localId);
        sending = false;
      });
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
      setState(() => sending = true);
      final url = await widget.app.api.uploadMedia(picked.path);
      // 上传成功后作为 image 类型消息发送
      await widget.app.api.post('/api/dm', {
        'to_id': widget.uid,
        'content': url,
        'type': 'image',
      });
      if (mounted) {
        setState(() => sending = false);
        await _load(initial: true);
      }
    } catch (e) {
      if (mounted) setState(() => sending = false);
      _snack('发送图片失败：$e');
    }
  }

  void _scrollToBottomSoon() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(_scroll.position.maxScrollExtent,
            duration: const Duration(milliseconds: 120), curve: Curves.easeOut);
      }
    });
  }

  void _snack(String m) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
    }
  }

  Widget _bubble(Map<String, dynamic> m, {bool mine = false}) {
    final t = m['type']?.toString() ?? 'text';
    final content = m['content']?.toString() ?? '';
    final url = widget.app.api.fullUrl(content);
    if (t == 'image') {
      return ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Image.network(url,
            width: 180,
            errorBuilder: (_, __, ___) => Container(
                  width: 180,
                  height: 120,
                  color: Colors.black12,
                  child: const Icon(Icons.broken_image),
                )),
      );
    }
    if (t == 'voice') {
      return VoiceBubble(
        url: url,
        duration: (m['duration'] is num) ? (m['duration'] as num).round() : 0,
        mine: mine,
      );
    }
    if (t == 'video') return const Text('[视频]');
    return Text(content);
  }

  @override
  Widget build(BuildContext context) {
    final me = widget.app.user?['id'];
    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.surface,
      appBar: AppBar(
        elevation: 0,
        scrolledUnderElevation: 0,
        shadowColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        title: Text(widget.name ?? '私信'),
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : error != null
              ? Center(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text('加载失败：$error'),
                    FilledButton(onPressed: () => _load(initial: true), child: const Text('重试')),
                  ]),
                )
              : Column(
                  children: [
                    Expanded(
                      child: ListView.builder(
                            controller: _scroll,
                            padding: const EdgeInsets.all(12),
                            itemCount: messages.length + (loadingMore ? 1 : 0),
                            itemBuilder: (_, i) {
                              if (i == 0 && loadingMore) {
                                return const Padding(
                                  padding: EdgeInsets.all(8),
                                  child: Center(
                                      child: SizedBox(
                                          width: 20,
                                          height: 20,
                                          child: CircularProgressIndicator(strokeWidth: 2))),
                                );
                              }
                              final m = messages[i - (loadingMore ? 1 : 0)]
                                  as Map<String, dynamic>;
                              final pending = m['_pending'] == true;
                              final fromMe = m['from_id'] == me || m['is_mine'] == true;
                              return Align(
                                alignment: fromMe
                                    ? Alignment.centerRight
                                    : Alignment.centerLeft,
                                child: Container(
                                  margin: const EdgeInsets.symmetric(vertical: 4),
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                    color: fromMe
                                        ? const Color(0xFFE8EAF6)
                                        : const Color(0xFFEDEDED),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      _bubble(m, mine: fromMe),
                                      if (pending)
                                        const Padding(
                                          padding: EdgeInsets.only(left: 6),
                                          child: Icon(Icons.access_time, size: 12),
                                        ),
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
                            VoiceRecorderButton(
                              app: widget.app,
                              onSend: (url, dur) async {
                                try {
                                  await widget.app.api.post('/api/dm', {
                                    'to_id': widget.uid,
                                    'content': url,
                                    'type': 'voice',
                                    'duration': dur,
                                  });
                                  await _load(initial: true);
                                } catch (e) {
                                  _snack(e.toString());
                                }
                              },
                            ),
                            const SizedBox(height: 8),
                            Row(children: [
                              IconButton(
                                tooltip: '发送图片',
                                icon: const Icon(Icons.image_outlined),
                                onPressed: sending ? null : _sendImage,
                              ),
                              Expanded(
                                child: TextField(
                                  controller: _input,
                                  textInputAction: TextInputAction.send,
                                  onSubmitted: (_) => _sendText(),
                                  decoration: const InputDecoration(
                                    hintText: '输入消息…',
                                    border: OutlineInputBorder(),
                                    isDense: true,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              FilledButton(
                                  onPressed: _sendText, child: const Text('发送')),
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