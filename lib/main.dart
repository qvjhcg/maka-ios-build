import 'package:flutter/material.dart';

import 'api_base.dart';
import 'app_state.dart';
import 'screens/home.dart';
import 'screens/login.dart';
import 'screens/dm.dart';
import 'screens/composer.dart';
import 'screens/register.dart';
import 'screens/settings.dart';
import 'screens/features.dart';

void main() {
  runApp(const MakaApp());
}

const kDefaultBaseUrl = 'https://makazs.xyz';

class MakaApp extends StatefulWidget {
  const MakaApp({super.key});

  @override
  State<MakaApp> createState() => _MakaAppState();
}

class _MakaAppState extends State<MakaApp> {
  late final Api api = Api(kDefaultBaseUrl);
  late final AppState app = AppState(api);

  @override
  void initState() {
    super.initState();
    app.loadSite();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '玛卡之声社区',
      theme: ThemeData(useMaterial3: true, colorSchemeSeed: Colors.indigo),
      home: ListenableBuilder(
        listenable: app,
        builder: (ctx, __) {
          if (!app.loggedIn) return LoginPage(app: app);
          return HomeShell(app: app);
        },
      ),
    );
  }
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key, required this.app});
  final AppState app;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int index = 0;

  @override
  void initState() {
    super.initState();
    // 启动时刷新私信未读数（用于底部角标）
    widget.app.refreshUnreadDM();
  }

  @override
  Widget build(BuildContext context) {
    final app = widget.app;
    final pages = <Widget>[
      HomePage(app: app),
      DmPage(app: app),
      FeaturesPage(app: app),
      SettingsPage(app: app),
    ];
    final unread = app.unreadDM;
    return Scaffold(
      // 注意：不设全局 appBar，避免与子页自己的 AppBar 叠加成"遮罩"。
      body: IndexedStack(index: index, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: index,
        onDestinationSelected: (i) {
          setState(() => index = i);
          // 进入私信页时刷新未读
          if (i == 1) app.refreshUnreadDM();
        },
        destinations: [
          const NavigationDestination(
              icon: Icon(Icons.dynamic_feed), label: '动态'),
          NavigationDestination(
            icon: Badge(
              isLabelVisible: unread > 0,
              label: Text(unread > 99 ? '99+' : '$unread'),
              child: const Icon(Icons.chat_outlined),
            ),
            label: '私信',
          ),
          const NavigationDestination(icon: Icon(Icons.apps), label: '功能'),
          const NavigationDestination(
              icon: Icon(Icons.settings_outlined), label: '设置'),
        ],
      ),
    );
  }
}
