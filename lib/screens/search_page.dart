import 'package:flutter/material.dart';

import '../app_state.dart';
import 'post_detail.dart';
import 'user_profile.dart';
import 'group_detail.dart';
import 'chatgroup.dart';

/// 搜索页（对齐 Web 版：/api/search 返回 users/posts/groups/announcements/activities 五类）。
class SearchPage extends StatefulWidget {
  const SearchPage({super.key, required this.app, this.initialQuery});
  final AppState app;
  final String? initialQuery;

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  final _ctrl = TextEditingController();
  Map<String, dynamic>? _result;
  bool _loading = false;
  String? _error;
  String _tab = 'all';

  @override
  void initState() {
    super.initState();
    if (widget.initialQuery != null && widget.initialQuery!.isNotEmpty) {
      _ctrl.text = widget.initialQuery!;
      _search();
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    final q = _ctrl.text.trim();
    if (q.isEmpty) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final d = await widget.app.api.get('/api/search?q=${Uri.encodeComponent(q)}');
      if (!mounted) return;
      setState(() {
        _result = d is Map ? Map<String, dynamic>.from(d) : <String, dynamic>{};
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  List<dynamic> _list(String key) {
    final r = _result;
    if (r == null || r[key] is! List) return const [];
    return r[key] as List;
  }

  int _count(String key) => _list(key).length;

  @override
  Widget build(BuildContext context) {
    final tabs = <(String, String)>[
      ('all', '全部'),
      ('posts', '动态'),
      ('users', '用户'),
      ('groups', '小社区'),
      ('announcements', '公告'),
      ('activities', '活动'),
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('搜索')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(8),
            child: Row(children: [
              Expanded(
                child: TextField(
                  controller: _ctrl,
                  autofocus: true,
                  onSubmitted: (_) => _search(),
                  decoration: const InputDecoration(
                    hintText: '搜索动态 / 用户 / 小社区…',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(onPressed: _search, child: const Text('搜索')),
            ]),
          ),
          if (_result != null)
            SizedBox(
              height: 44,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                itemCount: tabs.length,
                separatorBuilder: (_, __) => const SizedBox(width: 6),
                itemBuilder: (_, i) {
                  final (key, label) = tabs[i];
                  final count = key == 'all' ? 0 : _count(key);
                  return ChoiceChip(
                    label: Text(key == 'all' ? label : '$label ($count)'),
                    selected: _tab == key,
                    onSelected: (_) => setState(() => _tab = key),
                  );
                },
              ),
            ),
          if (_loading) const LinearProgressIndicator(),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text('搜索失败：$_error', style: const TextStyle(color: Colors.red)),
            ),
          Expanded(
            child: _result == null
                ? const Center(child: Text('输入关键词开始搜索'))
                : _buildResults(),
          ),
        ],
      ),
    );
  }

  Widget _buildResults() {
    final keys = _tab == 'all'
        ? ['users', 'posts', 'groups', 'announcements', 'activities']
        : [_tab];
    final children = <Widget>[];
    for (final key in keys) {
      final items = _list(key);
      if (items.isEmpty) continue;
      children.add(Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
        child: Text(_labelOf(key), style: const TextStyle(fontWeight: FontWeight.bold)),
      ));
      for (final item in items) {
        children.add(_tile(key, item as Map<String, dynamic>));
      }
    }
    if (children.isEmpty) {
      return const Center(child: Text('没有找到相关结果'));
    }
    return ListView(children: children);
  }

  String _labelOf(String key) => {
        'users': '用户',
        'posts': '动态',
        'groups': '小社区',
        'announcements': '公告',
        'activities': '活动',
      }[key] ?? key;

  Widget _tile(String key, Map<String, dynamic> item) {
    switch (key) {
      case 'users':
        return ListTile(
          leading: CircleAvatar(
            child: Text((item['display_name']?.toString() ?? '?').substring(0, 1)),
          ),
          title: Text(item['display_name']?.toString() ?? '用户'),
          subtitle: Text('#${item['id']}${item['custom_id'] != null ? '  @${item['custom_id']}' : ''}'),
          onTap: () => Navigator.of(context).push(MaterialPageRoute(
            builder: (_) => UserProfilePage(
              app: widget.app,
              userId: item['id'] as int? ?? 0,
              name: item['display_name']?.toString(),
            ),
          )),
        );
      case 'posts':
        return ListTile(
          leading: const Icon(Icons.article_outlined),
          title: Text((item['content'] ?? '').toString(),
              maxLines: 2, overflow: TextOverflow.ellipsis),
          subtitle: Text('#${item['id']} · ${item['author']?['display_name'] ?? ''}'),
          onTap: () => Navigator.of(context).push(MaterialPageRoute(
            builder: (_) => PostDetailPage(app: widget.app, postId: item['id'] as int? ?? 0),
          )),
        );
      case 'groups':
        return ListTile(
          leading: const Icon(Icons.groups_outlined),
          title: Text(item['name']?.toString() ?? '小社区'),
          subtitle: Text('${item['member_count'] ?? 0} 位成员'),
          onTap: () => Navigator.of(context).push(MaterialPageRoute(
            builder: (_) => GroupDetailPage(app: widget.app, groupId: item['id'] as int? ?? 0),
          )),
        );
      case 'announcements':
        return ListTile(
          leading: const Icon(Icons.campaign_outlined),
          title: Text((item['title'] ?? item['content'] ?? '公告').toString(),
              maxLines: 2, overflow: TextOverflow.ellipsis),
          subtitle: Text((item['created_at'] ?? '').toString()),
        );
      case 'activities':
        return ListTile(
          leading: const Icon(Icons.event_outlined),
          title: Text((item['title'] ?? '活动').toString()),
          subtitle: Text((item['description'] ?? '').toString(),
              maxLines: 1, overflow: TextOverflow.ellipsis),
        );
      default:
        return const SizedBox.shrink();
    }
  }
}
