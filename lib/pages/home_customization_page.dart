import 'package:petal/widgets/ios/ios_controls.dart';
import 'package:petal/api/home_layout.dart';
import 'package:petal/widgets/back_button.dart';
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
    return Scaffold(
      headers: widget.popup
          ? const []
          : const [
              PetalNavigationBar(
                leading: const BackButton(),
                title: Text('Customize Home'),
              ),
            ],
      child: ListenableBuilder(
        listenable: layout,
        builder: (context, _) {
          final sections = layout.order
              .where((id) => id != 'surprise' && id != 'deck')
              .toList();
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const Text(
                'Pinned below Featured',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              for (final id in ['surprise', 'deck'])
                SizedBox(
                  height: 48,
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          id == 'surprise'
                              ? 'Watchlist shortcut'
                              : HomeLayout.labels[id]!,
                        ),
                      ),
                      PetalSwitch(
                        value: !layout.hidden.contains(id),
                        onChanged: (v) => _save(layout.setVisible(id, v)),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 20),
              const Text(
                'Reorder sections',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              for (final id in sections)
                Row(
                  children: [
                    Expanded(child: Text(HomeLayout.labels[id]!)),
                    PetalIconButton(
                      icon: Icon(
                        LucideIcons.arrowUp,
                        semanticLabel: 'Move ${HomeLayout.labels[id]} up',
                      ),
                      onPressed: sections.first == id
                          ? null
                          : () => _save(layout.move(id, -1)),
                    ),
                    PetalIconButton(
                      icon: Icon(
                        LucideIcons.arrowDown,
                        semanticLabel: 'Move ${HomeLayout.labels[id]} down',
                      ),
                      onPressed: sections.last == id
                          ? null
                          : () => _save(layout.move(id, 1)),
                    ),
                    PetalSwitch(
                      value: !layout.hidden.contains(id),
                      onChanged: (v) => _save(layout.setVisible(id, v)),
                    ),
                  ],
                ),
              PetalButton.outline(
                onPressed: () => _save(layout.reset()),
                child: const Text('Restore defaults'),
              ),
            ],
          );
        },
      ),
    );
  }
}
