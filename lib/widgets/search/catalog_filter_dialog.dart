import 'package:petal/widgets/ios/ios_controls.dart';
import 'package:petal/api/petal_catalog.dart';
import 'package:flutter/cupertino.dart';
import 'package:petal/widgets/ios/petal_action_menu.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart' as sh;

typedef CatalogFilters = ({int? genre, int? provider});
const noCatalogFilters = (genre: null, provider: null);

Future<CatalogFilters?> editCatalogFilters(
  BuildContext context,
  CatalogFilters initial,
  String region,
) {
  if (!usesTouchMenus(context)) {
    return showGeneralDialog<CatalogFilters>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Close search filters',
      barrierColor: const Color(0x77000000),
      transitionDuration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 150),
      pageBuilder: (_, _, _) =>
          _FilterDialog(initial: initial, region: region, desktop: true),
    );
  }
  return showCupertinoModalPopup<CatalogFilters>(
    context: context,
    semanticsDismissible: true,
    builder: (_) => _FilterDialog(initial: initial, region: region),
  );
}

class _FilterDialog extends StatefulWidget {
  const _FilterDialog({
    required this.initial,
    required this.region,
    this.desktop = false,
  });
  final CatalogFilters initial;
  final String region;
  final bool desktop;
  @override
  State<_FilterDialog> createState() => _FilterDialogState();
}

class _FilterDialogState extends State<_FilterDialog> {
  late int? _genre = widget.initial.genre, _provider = widget.initial.provider;
  bool? _editingGenre;
  String _query = '';
  late var _options = _load();
  Future<List<Map<int, String>>> _load() async {
    final lists = await Future.wait([
      for (final genres in [true, false])
        for (final type in ['movie', 'tv'])
          PetalCatalog.choices(type, genres, widget.region),
    ]);
    return [
      {...lists[0], ...lists[1]},
      {...lists[2], ...lists[3]},
    ];
  }

  void _edit(bool genre) => setState(() {
    _editingGenre = _editingGenre == genre ? null : genre;
    _query = '';
  });

  void _select(bool genre, int? id) => setState(() {
    if (genre) {
      _genre = id;
    } else {
      _provider = id;
    }
    _editingGenre = null;
  });

  @override
  Widget build(BuildContext context) {
    final editing = _editingGenre;
    final content = FutureBuilder<List<Map<int, String>>>(
      future: _options,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return CupertinoButton(
            onPressed: () => setState(() => _options = _load()),
            child: const Text('Retry filters'),
          );
        }
        if (!snapshot.hasData) return const CupertinoActivityIndicator();
        final genres = snapshot.requireData.first;
        final providers = snapshot.requireData.last;
        final entries = (editing == true ? genres : providers).entries
            .where((e) => e.value.toLowerCase().contains(_query))
            .toList();
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final genre in [true, false])
              if (widget.desktop)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: PetalButton.card(
                    leading: Icon(
                      genre ? sh.LucideIcons.tags : sh.LucideIcons.tv,
                      size: 18,
                    ),
                    trailing: Icon(
                      editing == genre
                          ? sh.LucideIcons.chevronUp
                          : sh.LucideIcons.chevronDown,
                      size: 16,
                    ),
                    onPressed: () => _edit(genre),
                    child: Text(
                      genre
                          ? genres[_genre] ?? 'All genres'
                          : providers[_provider] ?? 'All providers',
                    ),
                  ),
                )
              else
                CupertinoButton(
                  onPressed: () => _edit(genre),
                  child: Text(
                    genre
                        ? genres[_genre] ?? 'All genres'
                        : providers[_provider] ?? 'All providers',
                  ),
                ),
            if (editing != null) ...[
              CupertinoSearchTextField(
                key: ValueKey(editing),
                placeholder: editing ? 'Find genre' : 'Find provider',
                onChanged: (v) =>
                    setState(() => _query = v.trim().toLowerCase()),
              ),
              SizedBox(
                height: 176,
                child: ListView.builder(
                  primary: false,
                  itemCount: entries.length + 1,
                  itemBuilder: (context, i) {
                    final entry = i == 0 ? null : entries[i - 1];
                    return CupertinoButton(
                      onPressed: () => _select(editing, entry?.key),
                      child: Text(
                        entry?.value ??
                            (editing ? 'Any genre' : 'Any provider'),
                        style: widget.desktop
                            ? TextStyle(
                                color: sh.Theme.of(context)
                                    .colorScheme
                                    .foreground,
                              )
                            : null,
                      ),
                    );
                  },
                ),
              ),
            ],
          ],
        );
      },
    );
    void apply() =>
        Navigator.pop(context, (genre: _genre, provider: _provider));
    void clear() => Navigator.pop(context, noCatalogFilters);
    void cancel() => Navigator.pop(context);
    if (widget.desktop) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: SizedBox(
            width: 380,
            child: PetalCard(
              padding: EdgeInsets.zero,
              child: Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  color: sh.Theme.of(context).colorScheme.popover
                      .withValues(alpha: .78),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Search filters',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 16),
                    content,
                    const SizedBox(height: 12),
                    Wrap(
                      alignment: WrapAlignment.end,
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        PetalButton.text(
                          onPressed: cancel,
                          child: Text(
                            'Cancel',
                            style: TextStyle(
                              color: sh.Theme.of(context)
                                  .colorScheme
                                  .foreground,
                            ),
                          ),
                        ),
                        PetalButton.outline(
                          onPressed: clear,
                          child: const Text('Clear'),
                        ),
                        PetalButton.primary(
                          onPressed: apply,
                          child: const Text('Apply'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: CupertinoActionSheet(
        title: const Text('Search filters'),
        message: content,
        actions: [
          CupertinoActionSheetAction(
            isDefaultAction: true,
            onPressed: apply,
            child: const Text('Apply'),
          ),
          CupertinoActionSheetAction(
            onPressed: clear,
            child: const Text('Clear'),
          ),
        ],
        cancelButton: CupertinoActionSheetAction(
          onPressed: cancel,
          child: const Text('Cancel'),
        ),
      ),
    );
  }
}
