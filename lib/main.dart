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
  Widget build(BuildContext context) {
    final app = widget.app;
    final pages = <Widget>[
      HomePage(app: app),
      DmPage(app: app),
      FeaturesPage(app: app),
      SettingsPage(app: app),
    ];
    return Scaffold(
      appBar: AppBar(
        title: const Text('玛卡之声社区'),
        actions: [
          IconButton(
            tooltip: '发帖',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () async {
              final ok = await Navigator.of(context).push<bool>(
                MaterialPageRoute(builder: (_) => ComposerPage(app: app)),
              );
              if (ok == true) setState(() {});
            },
          ),
        ],
      ),
      body: IndexedStack(index: index, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: index,
        onDestinationSelected: (i) => setState(() => index = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.dynamic_feed), label: '动态'),
          NavigationDestination(icon: Icon(Icons.chat_outlined), label: '私信'),
          NavigationDestination(icon: Icon(Icons.apps), label: '功能'),
          NavigationDestination(icon: Icon(Icons.settings_outlined), label: '设置'),
        ],
      ),
    );
  }
}
