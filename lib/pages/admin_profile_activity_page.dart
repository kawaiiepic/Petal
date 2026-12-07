import 'package:dio/dio.dart';
import 'package:petal/api/api.dart';
import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/api/collection_metadata.dart';
import 'package:petal/models/media_type.dart';
import 'package:petal/models/tmdb/tmdb_movie.dart';
import 'package:petal/models/tmdb/tmdb_show.dart';
import 'package:petal/widgets/back_button.dart';
import 'package:petal/widgets/ios/ios_controls.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

class AdminProfileActivityPage extends StatefulWidget {
  const AdminProfileActivityPage({super.key, required this.userId});
  final String userId;

  @override
  State<AdminProfileActivityPage> createState() => _AdminProfileActivityPageState();
}

class _AdminProfileActivityPageState extends State<AdminProfileActivityPage> {
  final _account = BackendApi.authState.id;
  final _profiles = <Map<String, dynamic>>[];
  final _rows = <Map<String, dynamic>>[];
  String? _profile;
  String? _profileName;
  String? _profileCursor;
  String? _cursor;
  String? _error;
  String _section = 'history';
  bool _busy = false;
  bool _denied = false;
  int _generation = 0;

  static const _sections = {
    'history': 'Watched',
    'progress': 'In progress',
    'watchlist': 'Watchlist',
    'liked': 'Liked & loved',
    'library': 'Library',
  };
  bool get _allowed => !_denied && BackendApi.authState.loggedIn &&
      BackendApi.authState.isAdmin && BackendApi.authState.id == _account;
  String get _base => '${Api.ServerUrl}/admin';

  @override
  void initState() {
    super.initState();
    BackendApi.authState.addListener(_authChanged);
    _loadProfiles();
  }

  @override
  void dispose() {
    _generation++;
    BackendApi.authState.removeListener(_authChanged);
    super.dispose();
  }

  void _authChanged() {
    if (mounted && !_allowed) {
      setState(() {
        _generation++;
        _denied = true;
        _profiles.clear();
        _rows.clear();
        _profile = null;
        _profileName = null;
      });
    }
  }

  bool _valid(int generation) => mounted && _allowed && generation == _generation;

  List<Map<String, dynamic>> _items(dynamic data) {
    if (data is! Map || data['success'] != true) throw StateError('Request failed');
    return (data['items'] as List).map((row) => Map<String, dynamic>.from(row as Map)).toList();
  }

  void _failure(Object error, int generation) {
    if (!_valid(generation)) return;
    final status = error is DioException ? error.response?.statusCode : null;
    setState(() {
      if (status == 401 || status == 403) {
        _denied = true;
        _profiles.clear();
        _rows.clear();
        _profile = null;
        _profileName = null;
      } else {
        _error = 'Unable to load activity. Refresh and try again.';
      }
    });
  }

  Future<void> _loadProfiles({bool append = false}) async {
    if (!_allowed || _busy || widget.userId.isEmpty) return;
    final generation = ++_generation;
    setState(() { _busy = true; _error = null; });
    try {
      final response = await BackendApi.dio.get(
        '$_base/users/${Uri.encodeComponent(widget.userId)}/profiles',
        queryParameters: {if (append && _profileCursor != null) 'cursor': _profileCursor},
      );
      final rows = _items(response.data);
      if (!_valid(generation)) return;
      setState(() {
        if (!append) _profiles.clear();
        _profiles.addAll(rows);
        _profileCursor = (response.data as Map)['next_cursor'] as String?;
      });
    } catch (e) {
      _failure(e, generation);
    } finally {
      if (mounted && generation == _generation) setState(() => _busy = false);
    }
  }

  void _selectProfile(Map<String, dynamic> row) {
    if (!_allowed || _busy) return;
    setState(() {
      _profile = row['id'] as String;
      _profileName = row['name']?.toString() ?? 'Profile';
      _section = 'history';
      _rows.clear();
      _cursor = null;
    });
    _load();
  }

  void _selectSection(String section) {
    if (_busy || !_allowed || _section == section) return;
    setState(() { _section = section; _rows.clear(); _cursor = null; });
    _load();
  }

  Future<void> _load({bool append = false}) async {
    final profile = _profile;
    if (!_allowed || _busy || profile == null) return;
    final generation = ++_generation;
    setState(() { _busy = true; _error = null; });
    try {
      final response = await BackendApi.dio.get(
        '$_base/profiles/${Uri.encodeComponent(profile)}/activity',
        queryParameters: {
          'section': _section,
          if (append && _cursor != null) 'cursor': _cursor,
        },
      );
      final rows = _items(response.data);
      if (!_valid(generation)) return;
      setState(() {
        if (!append) _rows.clear();
        _rows.addAll(rows);
        _cursor = (response.data as Map)['next_cursor'] as String?;
      });
    } catch (e) {
      _failure(e, generation);
    } finally {
      if (mounted && generation == _generation) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    headers: [PetalNavigationBar(title: Text(_profileName ?? 'Profile activity'), leading: const BackButton())],
    child: !_allowed
        ? const Center(child: Text('Administrator access required.'))
        : SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              spacing: 12,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('Read-only profile records. Administrator access is recorded in the audit log.'),
                if (_profile == null) ...[
                  const Text('Choose a profile', style: TextStyle(fontWeight: FontWeight.w600)),
                  for (final row in _profiles)
                    PetalButton.card(
                      onPressed: _busy ? null : () => _selectProfile(row),
                      child: Text(row['name']?.toString() ?? 'Profile'),
                      trailing: const Icon(LucideIcons.chevronRight),
                    ),
                  if (_profileCursor != null)
                    PetalButton.outline(onPressed: _busy ? null : () => _loadProfiles(append: true), child: const Text('Load more profiles')),
                  PetalButton.outline(onPressed: _busy ? null : () => _loadProfiles(), child: const Text('Refresh profiles')),
                  if (!_busy && _error == null && _profiles.isEmpty) const Text('No profiles found.'),
                ] else ...[
                  PetalButton.outline(
                    onPressed: _busy ? null : () => setState(() {
                      _generation++;
                      _profile = null; _profileName = null; _rows.clear(); _cursor = null; _error = null;
                    }),
                    child: const Text('Choose another profile'),
                  ),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    for (final entry in _sections.entries)
                      if (_section == entry.key)
                        PetalButton.primary(onPressed: () {}, child: Text(entry.value))
                      else
                        PetalButton.outline(onPressed: _busy ? null : () => _selectSection(entry.key), child: Text(entry.value)),
                  ]),
                  if (_section == 'history')
                    const Text('Recorded completed watches, including manual marks and imports. Dates may be missing for older records.'),
                  if (_section == 'watchlist' || _section == 'liked' || _section == 'library')
                    const Text('Current saved titles. The timestamp is the last library update.'),
                  PetalButton.outline(onPressed: _busy ? null : () => _load(), child: const Text('Refresh activity')),
                  for (final row in _rows)
                    _ActivityCard(
                      key: ValueKey('${_profile}_${_section}_${row['media_type']}_${row['tmdb_id']}_${row['season']}_${row['episode']}'),
                      row: row, section: _section,
                    ),
                  if (_cursor != null)
                    PetalButton.outline(onPressed: _busy ? null : () => _load(append: true), child: const Text('Load more')),
                  if (!_busy && _error == null && _rows.isEmpty) const Text('No records in this section.'),
                ],
                if (_busy) const Center(child: PetalActivityIndicator()),
                if (_error != null) Text(_error!),
              ],
            ),
          ),
  );
}

class _ActivityCard extends StatefulWidget {
  const _ActivityCard({super.key, required this.row, required this.section});
  final Map<String, dynamic> row;
  final String section;

  @override
  State<_ActivityCard> createState() => _ActivityCardState();
}

class _ActivityCardState extends State<_ActivityCard> {
  late final Future<Object> _metadata;
  bool _expanded = false;

  @override
  void initState() {
    super.initState();
    final id = (widget.row['tmdb_id'] as num).toInt();
    final type = widget.row['media_type'] == 'movie' ? MediaType.movie : MediaType.show;
    _metadata = CollectionMetadata.get(id, type);
  }

  String _date(dynamic value) {
    if (value == null) return 'Unknown';
    final time = value is num
        ? DateTime.fromMillisecondsSinceEpoch(value.toInt() * 1000, isUtc: true).toLocal()
        : DateTime.tryParse(value.toString())?.toLocal();
    if (time == null) return 'Unknown';
    String two(int n) => n.toString().padLeft(2, '0');
    return '${time.year}-${two(time.month)}-${two(time.day)} ${two(time.hour)}:${two(time.minute)}:${two(time.second)}';
  }

  @override
  Widget build(BuildContext context) {
    final row = widget.row;
    final episode = row['media_type'] == 'episode';
    final completion = (row['completion'] as num?)?.toDouble();
    final watches = (row['watches'] as List?) ?? const [];
    final count = (row['recorded_watch_count'] as num?)?.toInt() ?? watches.length;
    return PetalCard(
      child: Column(
        spacing: 6,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FutureBuilder<Object>(
            future: _metadata,
            builder: (context, snapshot) {
              final data = snapshot.data;
              final title = data is TmdbMovie ? data.title : data is TmdbShow ? data.name : 'TMDB #${row['tmdb_id']}';
              return Text(episode ? '$title · S${row['season']} E${row['episode']}' : title,
                style: const TextStyle(fontWeight: FontWeight.w600));
            },
          ),
          if (completion != null) Text('Progress: ${(completion * 100).round()}%'),
          if (widget.section == 'history') ...[
            Text('Recorded plays: ${row['plays'] ?? 0}'),
            Text('Last recorded watch: ${_date(watches.isNotEmpty ? watches.first : row['watched_at'])}'),
            if (watches.isNotEmpty)
              PetalButton.outline(onPressed: () => setState(() => _expanded = !_expanded),
                child: Text(_expanded ? 'Hide watch dates' : 'View watch dates ($count)')),
            if (_expanded) ...[
              for (final date in watches) Text(_date(date)),
              if (count > watches.length) Text('Showing latest ${watches.length} of $count recorded dates.'),
            ],
          ],
          if (row['watchlisted'] == 1) const Text('Watchlisted'),
          if (row['rating'] == 'like') const Text('Liked'),
          if (row['rating'] == 'love') const Text('Loved'),
          Text('Last updated: ${_date(row['updated_at'])}'),
        ],
      ),
    );
  }
}
