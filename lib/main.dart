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
      theme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: Colors.indigo,
        // 全局关闭 AppBar 的 M3 表面染色与滚动阴影，避免与 IndexedStack 子页
        // 叠加出半透明"阴影笼罩"（尤其私信页）。
        appBarTheme: const AppBarTheme(
          elevation: 0,
          scrolledUnderElevation: 0,
          shadowColor: Colors.transparent,
          surfaceTintColor: Colors.transparent,
        ),
      ),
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
      // 显式不透明背景，避免外层与子 Scaffold 表面色半透明叠加发灰。
      backgroundColor: Theme.of(context).colorScheme.surface,
      body: IndexedStack(index: index, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: index,
        // 关闭 M3 底部导航默认 elevation=3 向上投射的阴影（会笼罩 body）。
        elevation: 0,
        surfaceTintColor: Colors.transparent,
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
