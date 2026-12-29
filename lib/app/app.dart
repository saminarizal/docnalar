import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/editor/presentation/editor_page.dart';
import '../features/settings/presentation/settings_page.dart';
import '../features/tools/presentation/tools_controller.dart';
import '../features/tools/presentation/tools_page.dart';
import '../features/vault/presentation/vault_page.dart';
import 'brand_mark.dart';
import 'desktop.dart';
import 'providers.dart';
import 'theme.dart';
import '../core/l10n.dart';

class DocNalarApp extends ConsumerWidget {
  const DocNalarApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => MaterialApp(
        // A new key redraws every screen, constant ones too.
        key: ValueKey(ref.watch(languageProvider)),
        title: 'DocNalar',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(Brightness.light),
        darkTheme: buildTheme(Brightness.dark),
        themeMode: ref.watch(themeModeProvider),
        locale: Locale(ref.watch(languageProvider).name),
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
  const _Tab(this._label, this.icon, this.page);
  final String _label;
  String get label => trLabel(_label);
  final IconData icon;
  final Widget page;
}

const _tabs = [
  _Tab('Lindungi', Icons.approval_outlined, EditorPage()),
  _Tab('Alat', Icons.build_outlined, ToolsTab()),
  _Tab('Brankas', Icons.lock_outline, VaultPage()),
  _Tab('Pengaturan', Icons.tune, SettingsPage()),
];

/// Bottom bar on phones, rail on tablets, sidebar on desktops.
class AppShell extends ConsumerWidget {
  const AppShell({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final width = MediaQuery.sizeOf(context).width;
    final index = ref.watch(shellTabProvider);
    void select(int tab) {
      // Choosing the open tab again returns to its list of tools.
      if (tab == index && tab == toolsTab && !ref.read(toolsProvider).isBusy) {
        toolsNavigator.currentState?.popUntil((r) => r.isFirst);
      }
      ref.read(shellTabProvider.notifier).open(tab);
    }

    final body = SafeArea(
      child: IndexedStack(
          index: index, children: [for (final t in _tabs) t.page]),
    );
    final Widget page;
    if (width < 600) {
      page = Scaffold(
        body: body,
        bottomNavigationBar: NavigationBar(
          selectedIndex: index,
          onDestinationSelected: select,
          destinations: [
            for (final t in _tabs)
              NavigationDestination(icon: Icon(t.icon), label: t.label),
          ],
        ),
      );
    } else if (width < 1000) {
      page = Scaffold(
        body: Row(children: [
          SafeArea(
            child: NavigationRail(
              labelType: NavigationRailLabelType.all,
              selectedIndex: index,
              onDestinationSelected: select,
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
    } else {
      page = Scaffold(
        body: Row(children: [
          _Sidebar(index: index, onSelect: select),
          Expanded(child: body),
        ]),
      );
    }
    const digits = [
      LogicalKeyboardKey.digit1,
      LogicalKeyboardKey.digit2,
      LogicalKeyboardKey.digit3,
      LogicalKeyboardKey.digit4,
    ];
    return CallbackShortcuts(
      bindings: {
        for (var i = 0; i < _tabs.length; i++)
          shortcut(digits[i]): () => select(i),
      },
      child: Focus(autofocus: true, child: page),
    );
  }
}

class _Sidebar extends StatelessWidget {
  const _Sidebar({required this.index, required this.onSelect});
  final int index;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) => Material(
        color: BrandInk.deep,
        child: SafeArea(
          right: false,
          child: SizedBox(
            width: 224,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 24, 14, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 6),
                    child: Row(children: [
                      BrandMark(size: 40),
                      SizedBox(width: 8),
                      Expanded(child: Text('DocNalar',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontFamily: 'Archivo',
                              fontSize: 24,
                              fontWeight: FontWeight.w700,
                              color: BrandInk.onDeep))),
                    ]),
                  ),
                  const SizedBox(height: 32),
                  for (final (i, tab) in _tabs.indexed)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: _SidebarItem(
                        tab: tab,
                        number: i + 1,
                        selected: i == index,
                        onTap: () => onSelect(i),
                      ),
                    ),
                  const Spacer(),
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: 10),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.wifi_off, size: 18, color: BrandInk.onDeepMuted),
                        SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            tr('Bekerja luring. Dokumen tetap di komputer ini.', 'Works offline. Documents stay on this computer.'),
                            style: TextStyle(
                                fontSize: 13,
                                height: 1.4,
                                color: BrandInk.onDeepMuted),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
}

class _SidebarItem extends StatelessWidget {
  const _SidebarItem(
      {required this.tab,
      required this.number,
      required this.selected,
      required this.onTap});

  final _Tab tab;
  final int number;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? BrandInk.onDeep : BrandInk.onDeepMuted;
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected ? BrandInk.deepRaised : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          hoverColor: BrandInk.deepRaised.withValues(alpha: .6),
          focusColor: BrandInk.deepRaised,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
            child: Row(children: [
              Icon(tab.icon, size: 21, color: color),
              const SizedBox(width: 12),
              Expanded(
                child: Text(tab.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 15,
                        fontWeight:
                            selected ? FontWeight.w700 : FontWeight.w500,
                        color: color)),
              ),
              ExcludeSemantics(
                child: Text('$shortcutKey $number',
                    style: const TextStyle(
                        fontSize: 12, color: BrandInk.onDeepMuted)),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
