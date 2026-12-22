import 'package:petal/widgets/ios/confirm_change.dart';
import 'package:flutter/widgets.dart' as fw;
import 'package:petal/widgets/ios/ios_controls.dart';
import 'package:petal/api/home_layout.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

class HomeCustomizationPage extends StatefulWidget {
  final bool popup;
  const HomeCustomizationPage({super.key, this.popup = false});
  @override
  State<HomeCustomizationPage> createState() => _HomeCustomizationPageState();
}

class _HomeCustomizationPageState extends State<HomeCustomizationPage> {
  @override
  void initState() {
    super.initState();
    HomeLayout.instance.load();
  }

  void _save(Future<void> action) {
    action.catchError((Object _) {
      if (mounted)
        showToast(
          context: context,
          builder: (_, _) => const Text('Could not save Home layout.'),
        );
    });
  }

  @override
  Widget build(BuildContext context) {
    final layout = HomeLayout.instance;
    final colors = Theme.of(context).colorScheme;
    final drag = MediaQuery.sizeOf(context).width < 600;
    Widget heading(String title) => Semantics(
      header: true,
      child: Text(
        title,
        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
      ),
    );
    Widget section(String id, {int? index}) {
      final label = id == 'surprise'
          ? 'Watchlist shortcut'
          : HomeLayout.labels[id]!;
      final enabled = !layout.hidden.contains(id);
      return ConstrainedBox(
        key: ValueKey(id),
        constraints: const BoxConstraints(minHeight: 54),
        child: Row(
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 16,
                    color: enabled ? colors.foreground : colors.mutedForeground,
                  ),
                ),
              ),
            ),
            if (index != null && !drag) ...[
              PetalIconButton(
                icon: Icon(
                  LucideIcons.arrowUp,
                  semanticLabel: 'Move $label up',
                ),
                onPressed: index == 0 ? null : () => _save(layout.move(id, -1)),
              ),
              PetalIconButton(
                icon: Icon(
                  LucideIcons.arrowDown,
                  semanticLabel: 'Move $label down',
                ),
                onPressed: index == layout.movable.length - 1
                    ? null
                    : () => _save(layout.move(id, 1)),
              ),
            ],
            Semantics(
              label: label,
              child: PetalSwitch(
                value: enabled,
                onChanged: (v) => _save(layout.setVisible(id, v)),
              ),
            ),
            if (index != null && drag)
              fw.ReorderableDragStartListener(
                index: index,
                child: Semantics(
                  label: 'Reorder $label',
                  onDecrease: index == 0
                      ? null
                      : () => _save(layout.move(id, -1)),
                  onIncrease: index == layout.movable.length - 1
                      ? null
                      : () => _save(layout.move(id, 1)),
                  child: Container(
                    width: 44,
                    height: 44,
                    color: Colors.transparent,
                    child: Center(
                      child: Icon(
                        LucideIcons.menu,
                        size: 20,
                        color: colors.mutedForeground,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      );
    }

    final editor = ListenableBuilder(
      listenable: layout,
      builder: (context, _) {
        final sections = layout.movable;
        return CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    heading('Pinned below Featured'),
                    const SizedBox(height: 10),
                    PetalCard(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Column(
                        children: [
                          for (final id in HomeLayout.pinned) section(id),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),
                    heading('Reorder sections'),
                    if (drag)
                      Padding(
                        padding: const EdgeInsets.only(top: 5, bottom: 6),
                        child: Text(
                          'Drag a handle to move a section.',
                          style: TextStyle(
                            fontSize: 14,
                            color: colors.mutedForeground,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              sliver: fw.SliverReorderableList(
                itemCount: sections.length,
                onReorderItem: (from, to) => _save(layout.reorder(from, to)),
                proxyDecorator: (child, _, _) => DecoratedBox(
                  decoration: BoxDecoration(
                    color: colors.card,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: colors.primary.withValues(alpha: .5),
                    ),
                  ),
                  child: child,
                ),
                itemBuilder: (_, index) => DecoratedBox(
                  key: ValueKey(sections[index]),
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(
                        color: colors.mutedForeground.withValues(alpha: .16),
                        width: .5,
                      ),
                    ),
                  ),
                  child: section(sections[index], index: index),
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 20, 16, 32),
                child: PetalButton.outline(
                  onPressed: () async {
                    final restore = await confirmChange(
                      context,
                      title: 'Restore the default Home layout?',
                      message: 'This will replace your section order and visibility settings.',
                      confirm: 'Restore',
                    );
                    if (mounted && restore) _save(layout.reset());
                  },
                  child: const Text('Restore defaults'),
                ),
              ),
            ),
          ],
        );
      },
    );
    if (widget.popup) return editor;
    return Scaffold(
      headers: const [PetalNavigationBar(title: Text('Customize Home'))],
      child: editor,
    );
  }
}
