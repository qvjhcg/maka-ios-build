import 'package:flutter/material.dart';

import '../app_state.dart';
import 'dm.dart';

/// 发起私信（搜索用户开始对话）。
class StartDmPage extends StatefulWidget {
  const StartDmPage({super.key, required this.app});
  final AppState app;

  @override
  State<StartDmPage> createState() => _StartDmPageState();
}

class _StartDmPageState extends State<StartDmPage> {
  final _q = TextEditingController();
  List<dynamic> users = [];
  bool loading = false;

  Future<void> _search() async {
    if (_q.text.trim().isEmpty) return;
    setState(() => loading = true);
    try {
      final d = await widget.app.api
          .get('/api/search/users?q=${Uri.encodeComponent(_q.text.trim())}');
      setState(() {
        users = (d is Map && d['items'] is List) ? d['items'] as List : const [];
        loading = false;
      });
    } catch (e) {
      setState(() => loading = false);
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('发起私信')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(8),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _q,
                    onSubmitted: (_) => _search(),
                    decoration: const InputDecoration(
                      hintText: '搜索：识别码 / 自定义ID / 昵称',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(onPressed: _search, child: const Text('搜索')),
              ],
            ),
          ),
          if (loading) const LinearProgressIndicator(),
          Expanded(
            child: ListView(
              children: [
                for (final u in users)
                  ListTile(
                    leading: const Icon(Icons.person_outline),
                    title: Text((u['display_name'] ?? '').toString()),
                    subtitle: Text('#${u['id']} ${u['custom_id'] ?? ''}'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () {
                      Navigator.of(context).push(MaterialPageRoute(
                        builder: (_) => DmChatPage(
                          app: widget.app,
                          uid: u['id'] as int,
                          name: u['display_name']?.toString(),
                        ),
                      ));
                    },
                  ),
                if (!loading && users.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(child: Text('输入关键词搜索用户')),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
