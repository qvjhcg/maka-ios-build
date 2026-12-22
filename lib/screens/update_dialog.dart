import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';

import '../app_state.dart';

/// 检查更新（比对 /downloads/version.json）。
class UpdateChecker {
  static const String currentVersion = '0.5.0';
  static const int currentBuild = 16;

  static Future<Map<String, dynamic>?> check(AppState app) async {
    try {
      final res = await http.get(Uri.parse('${app.api.baseUrl}/downloads/version.json'));
      if (res.statusCode != 200) return null;
      final j = jsonDecode(res.body);
      final latest = j is Map ? j['version']?.toString() ?? '' : '';
      final build = j is Map ? (j['build'] is int ? j['build'] as int : 0) : 0;
      return {
        'latest': latest,
        'build': build,
        'url': j is Map ? j['url']?.toString() ?? '' : '',
        'notes': j is Map ? j['notes']?.toString() ?? '' : '',
        'has_update': build > currentBuild || latest != currentVersion,
      };
    } catch (_) {
      return null;
    }
  }
}

Future<void> showUpdateDialog(BuildContext context, AppState app) async {
  final info = await UpdateChecker.check(app);
  if (!context.mounted) return;
  if (info == null) {
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('检查更新失败')));
    return;
  }
  final hasUpdate = info['has_update'] == true;
  await showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('检查更新'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('当前版本：${UpdateChecker.currentVersion}（build ${UpdateChecker.currentBuild}）'),
          const SizedBox(height: 8),
          Text('最新版本：${info['latest']}（build ${info['build']}）'),
          if (!hasUpdate) ...[
            const SizedBox(height: 8),
            const Text('已是最新版本', style: TextStyle(color: Colors.green)),
          ] else ...[
            const SizedBox(height: 8),
            Text('更新说明：${info['notes']}'),
            if (info['url'] != null && info['url'].toString().isNotEmpty) ...[
              const SizedBox(height: 8),
              Text('下载地址：${info['url']}', style: const TextStyle(fontSize: 12)),
            ],
          ],
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('关闭')),
      ],
    ),
  );
}
