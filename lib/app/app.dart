import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/editor/presentation/editor_page.dart';
import '../features/settings/presentation/settings_page.dart';
import '../features/tools/presentation/tools_page.dart';
import '../features/vault/presentation/vault_page.dart';
import 'providers.dart';
import 'theme.dart';

class DocNalarApp extends ConsumerWidget {
  const DocNalarApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => MaterialApp(
        title: 'DocNalar',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(Brightness.light),
        darkTheme: buildTheme(Brightness.dark),
        themeMode: ref.watch(themeModeProvider),
        locale: const Locale('id'),
        supportedLocales: const [Locale('id'), Locale('en')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: const AppShell(),
      );
}

class _Tab {
  const _Tab(this.label, this.icon, this.page);
  final String label;
  final IconData icon;
  final Widget page;
}

const _tabs = [
  _Tab('Lindungi', Icons.approval_outlined, EditorPage()),
  _Tab('Alat', Icons.build_outlined, ToolsPage()),
  _Tab('Brankas', Icons.lock_outline, VaultPage()),
  _Tab('Pengaturan', Icons.tune, SettingsPage()),
];

/// Bottom bar on phones, rail on tablets, labelled sidebar on desktops.
class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _index = 0;

  void _select(int i) => setState(() => _index = i);

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final body = SafeArea(
      child: IndexedStack(
          index: _index, children: [for (final t in _tabs) t.page]),
    );
    if (width < 600) {
      return Scaffold(
        body: body,
        bottomNavigationBar: NavigationBar(
          selectedIndex: _index,
          onDestinationSelected: _select,
          destinations: [
            for (final t in _tabs)
              NavigationDestination(icon: Icon(t.icon), label: t.label),
          ],
        ),
      );
    }
    final wide = width >= 1100;
    return Scaffold(
      body: Row(children: [
        SafeArea(
          child: NavigationRail(
            extended: wide,
            minExtendedWidth: 200,
            labelType:
                wide ? NavigationRailLabelType.none : NavigationRailLabelType.all,
            selectedIndex: _index,
            onDestinationSelected: _select,
            destinations: [
              for (final t in _tabs)
                NavigationRailDestination(
                    icon: Icon(t.icon), label: Text(t.label)),
            ],
          ),
        ),
        const VerticalDivider(width: 1),
        Expanded(child: body),
      ]),
    );
  }
}
