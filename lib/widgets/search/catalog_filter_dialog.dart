import 'package:petal/api/petal_catalog.dart';
import 'package:flutter/cupertino.dart';

typedef CatalogFilters = ({int? genre, int? provider});
const noCatalogFilters = (genre: null, provider: null);

Future<CatalogFilters?> editCatalogFilters(
  BuildContext context,
  CatalogFilters initial,
  String region,
) => showCupertinoModalPopup<CatalogFilters>(
  context: context,
  semanticsDismissible: true,
  builder: (_) => _FilterDialog(initial: initial, region: region),
);

class _FilterDialog extends StatefulWidget {
  const _FilterDialog({required this.initial, required this.region});
  final CatalogFilters initial;
  final String region;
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
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: CupertinoActionSheet(
        title: const Text('Search filters'),
        message: FutureBuilder<List<Map<int, String>>>(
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
              children: [
                CupertinoButton(
                  onPressed: () => _edit(true),
                  child: Text(genres[_genre] ?? 'All genres'),
                ),
                CupertinoButton(
                  onPressed: () => _edit(false),
                  child: Text(providers[_provider] ?? 'All providers'),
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
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ],
            );
          },
        ),
        actions: [
          CupertinoActionSheetAction(
            isDefaultAction: true,
            onPressed: () =>
                Navigator.pop(context, (genre: _genre, provider: _provider)),
            child: const Text('Apply'),
          ),
          CupertinoActionSheetAction(
            onPressed: () => Navigator.pop(context, noCatalogFilters),
            child: const Text('Clear'),
          ),
        ],
        cancelButton: CupertinoActionSheetAction(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
      ),
    );
  }
}
