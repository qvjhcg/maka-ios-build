import 'package:flutter/material.dart';

import '../app_state.dart';

/// 漂流瓶：扔瓶子 / 捞瓶子 / 我的瓶子 / 回复（匿名笔聊）。
class BottlesPage extends StatefulWidget {
  const BottlesPage({super.key, required this.app});
  final AppState app;

  @override
  State<BottlesPage> createState() => _BottlesPageState();
}

class _BottlesPageState extends State<BottlesPage> {
  List<dynamic> thrown = [];
  List<dynamic> picked = [];
  Map<String, dynamic>? pickedNow;
  bool loading = true;
  String? error;
  bool picking = false;

  static const moods = ['普通', '开心', '难过', '愤怒', '祈祷', '神秘'];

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
      final d = await widget.app.api.get('/api/bottles/mine');
      setState(() {
        thrown = (d is Map && d['thrown'] is List) ? List<dynamic>.from(d['thrown'] as List) : [];
        picked = (d is Map && d['picked'] is List) ? List<dynamic>.from(d['picked'] as List) : [];
        loading = false;
      });
    } catch (e) {
      setState(() {
        error = e.toString();
        loading = false;
      });
    }
  }

  Future<void> _pick() async {
    if (picking) return;
    setState(() => picking = true);
    try {
      final d = await widget.app.api.post('/api/bottles/pick');
      final bottle = (d is Map && d['bottle'] is Map)
          ? Map<String, dynamic>.from(d['bottle'] as Map)
          : (d is Map ? Map<String, dynamic>.from(d) : null);
      setState(() => pickedNow = bottle);
    } catch (e) {
      _snack(e.toString());
    } finally {
      if (mounted) setState(() => picking = false);
    }
  }

  Future<void> _throw() async {
    final ctrl = TextEditingController();
    String mood = moods.first;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('扔一个瓶子'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: ctrl,
                maxLines: 4,
                decoration: const InputDecoration(
                    hintText: '写点什么再扔吧', border: OutlineInputBorder()),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                value: mood,
                decoration: const InputDecoration(labelText: '此刻的心情'),
                items: moods
                    .map((m) => DropdownMenuItem(value: m, child: Text(m)))
                    .toList(),
                onChanged: (v) => setLocal(() => mood = v ?? moods.first),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('关闭')),
            FilledButton(
                onPressed: () => Navigator.pop(ctx, true), child: const Text('扔进大海')),
          ],
        ),
      ),
    );
    if (ok != true || ctrl.text.trim().isEmpty) return;
    try {
      await widget.app.api.post('/api/bottles', {'content': ctrl.text.trim(), 'mood': mood});
      _snack('瓶子已扔入大海');
      _load();
    } catch (e) {
      _snack(e.toString());
    }
  }

  /// 与某个瓶子对话（回复 + 查看回复）。
  Future<void> _openReplies(int bottleId) async {
    final ctrl = TextEditingController();
    List<dynamic> replies = [];
    bool loadingReplies = true;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) {
          Future<void> loadReplies() async {
            try {
              final d = await widget.app.api.get('/api/bottles/$bottleId/replies');
              setLocal(() {
                replies = (d is Map && d['items'] is List) ? d['items'] as List : const [];
                loadingReplies = false;
              });
            } catch (e) {
              setLocal(() => loadingReplies = false);
              _snack(e.toString());
            }
          }

          if (loadingReplies) {
            Future.microtask(loadReplies);
          }

          return AlertDialog(
            title: const Text('瓶子对话'),
            content: SizedBox(
              width: 360,
              height: 360,
              child: Column(
                children: [
                  Expanded(
                    child: ListView(
                      children: [
                        if (loadingReplies)
                          const Center(child: Padding(
                            padding: EdgeInsets.all(16),
                            child: CircularProgressIndicator(),
                          )),
                        if (!loadingReplies && replies.isEmpty)
                          const Padding(
                            padding: EdgeInsets.all(16),
                            child: Text('还没有回复'),
                          ),
                        for (final r in replies)
                          ListTile(
                            dense: true,
                            title: Text((r['content'] ?? '').toString()),
                            subtitle: Text(
                                '${r['role'] ?? ''}${r['mine'] == true ? '（我）' : ''}'),
                          ),
                      ],
                    ),
                  ),
                  const Divider(),
                  Row(children: [
                    Expanded(
                      child: TextField(
                        controller: ctrl,
                        decoration: const InputDecoration(
                            hintText: '回复对方', border: OutlineInputBorder(), isDense: true),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: () async {
                        if (ctrl.text.trim().isEmpty) return;
                        try {
                          await widget.app.api
                              .post('/api/bottles/$bottleId/reply', {'content': ctrl.text.trim()});
                          ctrl.clear();
                          await loadReplies();
                        } catch (e) {
                          _snack(e.toString());
                        }
                      },
                      child: const Text('发送'),
                    ),
                  ]),
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('关闭')),
            ],
          );
        },
      ),
    );
  }

  Future<void> _keepPicked({required bool keep}) async {
    final b = pickedNow;
    if (b == null) return;
    try {
      await widget.app.api.post('/api/bottles/${b['id']}/keep', {'keep': keep});
      setState(() => pickedNow = null);
      _snack(keep ? '已留下这个瓶子' : '已扔回大海');
      _load();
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
    return Scaffold(
      appBar: AppBar(
        title: const Text('漂流瓶'),
        actions: [
          IconButton(
            tooltip: '捞一个瓶子',
            onPressed: picking ? null : _pick,
            icon: picking
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.waves),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _throw,
        icon: const Icon(Icons.add),
        label: const Text('扔瓶子'),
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
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(10, 10, 10, 96),
                    children: [
                      if (pickedNow != null)
                        Card(
                          color: Colors.indigo.withOpacity(0.06),
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(children: [
                                  const Icon(Icons.waves, size: 18),
                                  const SizedBox(width: 6),
                                  Text(pickedNow!['mood']?.toString() ?? '',
                                      style: const TextStyle(fontWeight: FontWeight.bold)),
                                ]),
                                const SizedBox(height: 8),
                                Text(pickedNow!['content']?.toString() ?? ''),
                                const SizedBox(height: 8),
                                Wrap(
                                  spacing: 8,
                                  children: [
                                    OutlinedButton(
                                      onPressed: () => _keepPicked(keep: true),
                                      child: const Text('留下'),
                                    ),
                                    OutlinedButton(
                                      onPressed: () => _openReplies(pickedNow!['id'] as int),
                                      child: const Text('回复'),
                                    ),
                                    OutlinedButton(
                                      onPressed: () => _keepPicked(keep: false),
                                      child: const Text('扔回大海'),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      const SizedBox(height: 8),
                      const Text('我扔出的', style: TextStyle(fontWeight: FontWeight.bold)),
                      for (final b in thrown)
                        ListTile(
                          dense: true,
                          title: Text(b['content']?.toString() ?? ''),
                          subtitle: Text('${b['mood'] ?? '普通'} · ${b['status'] ?? ''}'),
                          trailing: IconButton(
                            tooltip: '查看回复',
                            icon: const Icon(Icons.chat_bubble_outline, size: 18),
                            onPressed: () => _openReplies(b['id'] as int),
                          ),
                        ),
                      if (thrown.isEmpty)
                        const Padding(
                            padding: EdgeInsets.all(12), child: Text('还没有扔过瓶子')),
                      const SizedBox(height: 8),
                      const Text('我捞到的', style: TextStyle(fontWeight: FontWeight.bold)),
                      for (final b in picked)
                        ListTile(
                          dense: true,
                          title: Text(b['content']?.toString() ?? ''),
                          subtitle: Text(b['mood']?.toString() ?? ''),
                          trailing: IconButton(
                            tooltip: '查看回复',
                            icon: const Icon(Icons.chat_bubble_outline, size: 18),
                            onPressed: () => _openReplies(b['id'] as int),
                          ),
                        ),
                      if (picked.isEmpty)
                        const Padding(
                            padding: EdgeInsets.all(12), child: Text('还没有捞到过瓶子')),
                    ],
                  ),
                ),
    );
  }
}
