import 'package:petal/api/petal_catalog.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

typedef CatalogFilters = ({int? genre, int? provider});
const noCatalogFilters = (genre: null, provider: null);

Future<CatalogFilters?> editCatalogFilters(
  BuildContext context,
  CatalogFilters initial,
  String region,
) => showGeneralDialog<CatalogFilters>(
  context: context,
  barrierDismissible: true,
  barrierLabel: 'Dismiss filters',
  pageBuilder: (_, _, _) => _FilterDialog(initial: initial, region: region),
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

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Card(
            child: FutureBuilder<List<Map<int, String>>>(
              future: _options,
              builder: (context, snapshot) {
                final editing = _editingGenre,
                    genres = snapshot.data?.first,
                    providers = snapshot.data?.last;
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Search filters',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (snapshot.hasError)
                      Button.ghost(
                        onPressed: () => setState(() => _options = _load()),
                        child: const Text('Retry filters'),
                      )
                    else if (!snapshot.hasData)
                      const Center(child: CircularProgressIndicator())
                    else ...[
                      for (final genre in [true, false])
                        Button.outline(
                          onPressed: () => setState(() {
                            _editingGenre = editing == genre ? null : genre;
                            _query = '';
                          }),
                          child: Text(
                            genre
                                ? (genres![_genre] ?? 'All genres')
                                : (providers![_provider] ?? 'All providers'),
                          ),
                        ),
                      if (editing != null) ...[
                        TextField(
                          key: ValueKey(editing),
                          hintText: editing ? 'Find genre' : 'Find provider',
                          onChanged: (v) =>
                              setState(() => _query = v.trim().toLowerCase()),
                        ),
                        Flexible(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxHeight: 220),
                            child: ListView(
                              shrinkWrap: true,
                              children: [
                                for (final entry
                                    in (editing ? genres! : providers!).entries
                                        .where(
                                          (e) => e.value.toLowerCase().contains(
                                            _query,
                                          ),
                                        ))
                                  Button.ghost(
                                    onPressed: () => setState(() {
                                      if (editing) {
                                        _genre = entry.key;
                                      } else {
                                        _provider = entry.key;
                                      }
                                      _editingGenre = null;
                                    }),
                                    child: Text(entry.value),
                                  ),
                                Button.ghost(
                                  onPressed: () => setState(() {
                                    if (editing) {
                                      _genre = null;
                                    } else {
                                      _provider = null;
                                    }
                                    _editingGenre = null;
                                  }),
                                  child: Text(
                                    editing ? 'Any genre' : 'Any provider',
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ],
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Button.ghost(
                          onPressed: () =>
                              Navigator.pop(context, noCatalogFilters),
                          child: const Text('Clear'),
                        ),
                        Button.primary(
                          onPressed: () => Navigator.pop(context, (
                            genre: _genre,
                            provider: _provider,
                          )),
                          child: const Text('Apply'),
                        ),
                      ],
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    ),
  );
}
