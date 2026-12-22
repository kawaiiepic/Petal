import 'package:petal/widgets/admin/admin_scaffold.dart';
import 'package:petal/widgets/ios/petal_status.dart';
import 'package:petal/widgets/profile/social_avatar.dart';
import 'package:petal/widgets/media/media_artwork.dart';
import 'package:petal/widgets/ios/petal_filters.dart';
import 'package:dio/dio.dart';
import 'package:petal/api/api.dart';
import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/api/collection_metadata.dart';
import 'package:petal/models/media_type.dart';
import 'package:petal/models/tmdb/tmdb_movie.dart';
import 'package:petal/models/tmdb/tmdb_show.dart';
import 'package:petal/widgets/ios/ios_controls.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

class AdminProfileActivityPage extends StatefulWidget {
  const AdminProfileActivityPage({super.key, required this.userId, this.accountName});
  final String userId;
  final String? accountName;

  @override
  State<AdminProfileActivityPage> createState() =>
      _AdminProfileActivityPageState();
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
  bool get _allowed =>
      !_denied &&
      BackendApi.authState.loggedIn &&
      BackendApi.authState.isAdmin &&
      BackendApi.authState.id == _account;
  String get _base => '${Api.ServerUrl}/admin';

  @override
  void initState() {
    super.initState();
    BackendApi.authState.addListener(_authChanged);
    _loadProfiles();
  }

  @override
  void didUpdateWidget(covariant AdminProfileActivityPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.userId == widget.userId) return;
    _generation++;
    _busy = false;
    _profiles.clear();
    _profileCursor = null;
    _clearSelection();
    _loadProfiles();
  }

  void _clearSelection() {
    _profile = null;
    _profileName = null;
    _rows.clear();
    _cursor = null;
    _error = null;
    _section = 'history';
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

  bool _valid(int generation) =>
      mounted && _allowed && generation == _generation;

  List<Map<String, dynamic>> _items(dynamic data) {
    if (data is! Map || data['success'] != true)
      throw StateError('Request failed');
    return (data['items'] as List)
        .map((row) => Map<String, dynamic>.from(row as Map))
        .toList();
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
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final response = await BackendApi.dio.get(
        '$_base/users/${Uri.encodeComponent(widget.userId)}/profiles',
        queryParameters: {
          if (append && _profileCursor != null) 'cursor': _profileCursor,
        },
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
    setState(() {
      _section = section;
      _rows.clear();
      _cursor = null;
    });
    _load();
  }

  Future<void> _load({bool append = false}) async {
    final profile = _profile;
    if (!_allowed || _busy || profile == null) return;
    final generation = ++_generation;
    setState(() {
      _busy = true;
      _error = null;
    });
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
  Widget build(BuildContext context) {
    final choosing = _profile == null;
    final more = choosing ? _profileCursor : _cursor;
    void refresh() => choosing ? _loadProfiles() : _load();
    return AdminScaffold(
      title: 'Profile activity',
      allowed: _allowed,
      section: (widget.userId, _profile, _section),
      onRefresh: refresh,
      onMore: more == null
          ? null
          : () => choosing ? _loadProfiles(append: true) : _load(append: true),
      busy: _busy,
      error: _error,
      header: Column(
        spacing: 10,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.accountName case final name? when name.trim().isNotEmpty)
            Text(name, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
          const AdminCaption(
            'Read only. Opening a profile’s activity is recorded in the audit log.',
          ),
          if (!choosing) ...[
            PetalButton.card(
              onPressed: _busy ? null : () => setState(_clearSelection),
              leading: SocialAvatar(name: _profileName!, size: 40),
              trailing: const Icon(LucideIcons.chevronDown, size: 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _profileName!,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const AdminCaption('Choose another profile'),
                ],
              ),
            ),
            PetalFilters<String>(
              options: _sections,
              value: _section,
              onChanged: _busy ? null : _selectSection,
            ),
            if (_section == 'history')
              const AdminCaption(
                'Includes manual marks and imports. Older watches may have no date.',
              )
            else if (_section != 'progress')
              const AdminCaption('Dates show the most recent library update.'),
          ],
          AdminHeading(
            choosing ? 'Choose a profile' : _sections[_section]!,
            refresh: _busy || widget.userId.isEmpty ? null : refresh,
          ),
        ],
      ),
      count: choosing ? _profiles.length : _rows.length,
      itemBuilder: (context, index) {
        if (choosing) {
          final row = _profiles[index];
          final name = row['name']?.toString() ?? 'Profile';
          return PetalButton.card(
            onPressed: _busy ? null : () => _selectProfile(row),
            leading: SocialAvatar(
              name: name,
              avatar: row['avatar'] as String?,
              size: 40,
            ),
            trailing: Icon(
              LucideIcons.chevronRight,
              size: 18,
              color: Theme.of(context).colorScheme.primary,
            ),
            child: Text(name, style: const TextStyle(fontSize: 16)),
          );
        }
        final row = _rows[index];
        return _ActivityCard(
          key: ValueKey((
            row['media_type'],
            row['tmdb_id'],
            row['season'],
            row['episode'],
            index,
          )),
          row: row,
          section: _section,
        );
      },
      empty: PetalStatus(
        icon: choosing
            ? LucideIcons.users
            : switch (_section) {
                'watchlist' => LucideIcons.bookmark,
                'liked' => LucideIcons.heart,
                'library' => LucideIcons.library,
                _ => LucideIcons.history,
              },
        title: choosing
            ? 'No profiles found'
            : switch (_section) {
                'watchlist' => 'Empty watchlist',
                'history' => 'No recorded watches',
                'progress' => 'Nothing in progress',
                'liked' => 'No liked or loved titles',
                _ => 'No saved titles',
              },
      ),
    );
  }
}

class _ActivityCard extends StatefulWidget {
  const _ActivityCard({super.key, required this.row, required this.section});
  final Map<String, dynamic> row;
  final String section;

  @override
  State<_ActivityCard> createState() => _ActivityCardState();
}

class _ActivityCardState extends State<_ActivityCard> {
  late final Future<Object>? _metadata;
  bool _expanded = false;

  @override
  void initState() {
    super.initState();
    final id = int.tryParse(widget.row['tmdb_id'].toString());
    final type = widget.row['media_type'] == 'movie'
        ? MediaType.movie
        : MediaType.show;
    _metadata = id == null || id <= 0 ? null : CollectionMetadata.get(id, type);
  }

  @override
  Widget build(BuildContext context) {
    final row = widget.row;
    final episode = row['media_type'] == 'episode';
    final completion = (row['completion'] as num?)?.toDouble();
    final watches = (row['watches'] as List?) ?? const [];
    final count =
        (row['recorded_watch_count'] as num?)?.toInt() ?? watches.length;
    final colors = Theme.of(context).colorScheme;
    final progress = completion?.clamp(0.0, 1.0).toDouble();
    final details = [
      if (episode && row['season'] != null) 'S${row['season']}',
      if (episode && row['episode'] != null) 'E${row['episode']}',
      if (row['watchlisted'] == 1 || row['watchlisted'] == true) 'Watchlisted',
      if (row['rating'] == 'like') 'Liked',
      if (row['rating'] == 'love') 'Loved',
      if (widget.section == 'history')
        '${row['plays'] ?? count} ${(row['plays'] ?? count) == 1 ? 'play' : 'plays'}',
    ];
    final lastWatch = watches.isNotEmpty ? watches.first : row['watched_at'];
    return PetalCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          FutureBuilder<Object>(
            future: _metadata,
            builder: (context, snapshot) {
              final data = snapshot.data;
              final title =
                  [
                        if (data is TmdbMovie) data.title,
                        if (data is TmdbShow) data.name,
                        if (row['title'] is String) row['title'] as String,
                        if (row['name'] is String) row['name'] as String,
                      ]
                      .map((s) => s.trim())
                      .firstWhere(
                        (s) => s.isNotEmpty,
                        orElse: () => row['tmdb_id'] == null
                            ? 'Unknown title'
                            : 'TMDB #${row['tmdb_id']}',
                      );
              final poster = data is TmdbMovie
                  ? data.posterPath
                  : data is TmdbShow
                  ? data.posterPath
                  : null;
              return Row(
                spacing: 12,
                children: [
                  if (poster != null && poster.isNotEmpty)
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: SizedBox(
                        width: 50,
                        height: 75,
                        child: MediaArtwork(
                          imageUrl: Api.proxyImage(
                            poster.startsWith('http')
                                ? poster
                                : 'https://image.tmdb.org/t/p/w185$poster',
                          ),
                        ),
                      ),
                    )
                  else
                    Icon(
                      row['media_type'] == 'movie'
                          ? LucideIcons.film
                          : LucideIcons.tv,
                      color: colors.primary,
                      size: 24,
                    ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 4,
                      children: [
                        Text(
                          title,
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 17,
                          ),
                        ),
                        if (details.isNotEmpty)
                          AdminCaption(details.join(' · ')),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
          if (progress != null)
            Row(
              spacing: 10,
              children: [
                Expanded(child: LinearProgressIndicator(value: progress)),
                Text(
                  '${(progress * 100).round()}%',
                  style: const TextStyle(fontSize: 14),
                ),
              ],
            ),
          if (widget.section == 'history') ...[
            AdminCaption(
              lastWatch == null
                  ? 'No watch date recorded'
                  : 'Last watched · ${adminDate(lastWatch)}',
            ),
            if (watches.isNotEmpty)
              PetalButton.outline(
                trailing: Icon(
                  _expanded ? LucideIcons.chevronUp : LucideIcons.chevronDown,
                  size: 14,
                ),
                onPressed: () => setState(() => _expanded = !_expanded),
                child: Text(
                  _expanded ? 'Hide watch dates' : 'View watch dates ($count)',
                ),
              ),
            if (_expanded) ...[
              for (final date in watches)
                Text(adminDate(date), style: const TextStyle(fontSize: 14)),
              if (count > watches.length)
                AdminCaption(
                  'Showing the latest ${watches.length} of $count dates.',
                ),
            ],
          ],
          if (row['updated_at'] != null)
            AdminCaption('Updated · ${adminDate(row['updated_at'])}'),
        ],
      ),
    );
  }
}
