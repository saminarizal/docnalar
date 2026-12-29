import 'dart:io';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/files/file_gateway.dart';
import '../core/l10n.dart';

final isDesktop = Platform.isWindows || Platform.isMacOS || Platform.isLinux;

/// "Ctrl" or, on a Mac, "Cmd".
final shortcutKey = Platform.isMacOS ? 'Cmd' : 'Ctrl';

SingleActivator shortcut(LogicalKeyboardKey key) => SingleActivator(key,
    control: !Platform.isMacOS, meta: Platform.isMacOS);

/// Overridden in tests, where the platform side does not exist.
final dropSupportedProvider =
    Provider<bool>((ref) => Platform.isWindows || Platform.isMacOS);

/// Which page of the shell is open.
final shellTabProvider =
    NotifierProvider<ShellTabController, int>(ShellTabController.new);

class ShellTabController extends Notifier<int> {
  @override
  int build() => 0;
  void open(int tab) => state = tab;
}

/// Lets files be dropped on [child] from Explorer or Finder.
class FileDrop extends ConsumerStatefulWidget {
  const FileDrop({
    super.key,
    required this.onFiles,
    required this.child,
    this.enabled = true,
    this.label = 'Lepaskan untuk membuka',
  });

  final Future<void> Function(List<PickedDocument> files) onFiles;
  final Widget child;
  final bool enabled;
  final String? label;

  @override
  ConsumerState<FileDrop> createState() => _FileDropState();
}

class _FileDropState extends ConsumerState<FileDrop> {
  bool _over = false;

  /// A page covered by another one must not react.
  bool get _active =>
      widget.enabled && (ModalRoute.of(context)?.isCurrent ?? true);

  Future<void> _drop(DropDoneDetails details) async {
    if (!mounted || !_active) return;
    setState(() => _over = false);
    final files = [
      for (final item in details.files)
        if (item is! DropItemDirectory)
          PickedDocument(item.name, await item.readAsBytes()),
    ];
    if (files.isNotEmpty && mounted) await widget.onFiles(files);
  }

  @override
  Widget build(BuildContext context) {
    if (!ref.watch(dropSupportedProvider)) return widget.child;
    final scheme = Theme.of(context).colorScheme;
    return DropTarget(
      enable: widget.enabled,
      onDragEntered: (_) {
        if (_active) setState(() => _over = true);
      },
      onDragExited: (_) => setState(() => _over = false),
      onDragDone: _drop,
      child: Stack(fit: StackFit.passthrough, children: [
        widget.child,
        if (_over)
          Positioned.fill(
            child: IgnorePointer(
              child: Container(
                margin: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: scheme.primaryContainer.withValues(alpha: .94),
                  border: Border.all(color: scheme.primary, width: 3),
                  borderRadius: BorderRadius.circular(12),
                ),
                alignment: Alignment.center,
                child: Text(
                    widget.label ??
                        tr('Lepaskan untuk membuka', 'Drop to open'),
                    style: Theme.of(context)
                        .textTheme
                        .headlineMedium
                        ?.copyWith(color: scheme.onPrimaryContainer)),
              ),
            ),
          ),
      ]),
    );
  }
}
