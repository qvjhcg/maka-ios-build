import 'package:flutter/material.dart';

import '../app_state.dart';
import 'groups.dart';
import 'bottles.dart';
import 'miniapps.dart';
import 'friends.dart';
import 'activities.dart';
import 'announcements.dart';

/// 「功能」页：底部标签内嵌（带自己的 AppBar），点进去才是全屏子页面。
class FeaturesPage extends StatelessWidget {
  const FeaturesPage({super.key, required this.app});
  final AppState app;

  @override
  Widget build(BuildContext context) {
    final tiles = <_Tile>[
      _Tile('👥', '小社区', '创建小社区、入群审核与成员管理', () => GroupsPage(app: app)),
      _Tile('🍾', '漂流瓶', '把心事装进瓶子扔进大海', () => BottlesPage(app: app)),
      _Tile('🧩', '小程序', '社区托管的小程序（只读）', () => MiniAppsPage(app: app)),
      _Tile('📢', '公告', '社区官方公告', () => AnnouncementsPage(app: app)),
      _Tile('🎯', '活动', '社区活动列表', () => ActivitiesPage(app: app)),
      _Tile('👫', '好友', '好友申请与好友列表', () => FriendsPage(app: app)),
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('功能')),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          for (final t in tiles)
            Card(
              child: ListTile(
                leading: Text(t.emoji, style: const TextStyle(fontSize: 22)),
                title: Text(t.title, style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text(t.subtitle),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context)
                    .push(MaterialPageRoute(builder: (_) => t.builder())),
              ),
            ),
        ],
      ),
    );
  }
}

class _Tile {
  _Tile(this.emoji, this.title, this.subtitle, this.builder);
  final String emoji;
  final String title;
  final String subtitle;
  final Widget Function() builder;
}
