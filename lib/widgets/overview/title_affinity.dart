import 'package:dio/dio.dart';
import 'package:petal/api/api.dart';
import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/models/media_type.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

/// A short, optional connection to a favorite on the active profile.
class TitleAffinity extends StatelessWidget {
  const TitleAffinity({super.key, required this.tmdbId, required this.type});

  final int tmdbId;
  final MediaType type;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: BackendApi.authState,
    builder: (context, _) {
      final scope = BackendApi.profileCacheKey;
      final profile = BackendApi.authState.selectedProfile?.id;
      if (scope == null || profile == null) return const SizedBox.shrink();
      return _InsightLine(
        key: ValueKey((scope, type, tmdbId)),
        profile: profile,
        scope: scope,
        type: type,
        tmdbId: tmdbId,
      );
    },
  );
}

class _Insight {
  const _Insight(this.text);
  final String text;

  static _Insight? fromResponse(Map<String, dynamic>? body) {
    if (body?['success'] != true || body?['result'] is! Map) {
      throw const FormatException('Invalid insight response');
    }
    final result = body!['result'] as Map;
    final reason = result['reason'];
    if (reason == null) return null;
    if (reason
        case {
          'title': final String title,
          'rating': final String rating,
          'genres': final List<dynamic> genres,
        }
        when title.trim().isNotEmpty &&
            (rating == 'love' || rating == 'like') &&
            genres.isNotEmpty &&
            genres.every((g) => g is String && g.trim().isNotEmpty)) {
      final verb = rating == 'love' ? 'loved' : 'liked';
      final tags = genres.cast<String>().map((g) => g.trim()).toSet().take(2);
      return _Insight(
        'You $verb ${title.trim()}. Both titles are tagged ${tags.join(' and ')}.',
      );
    }
    throw const FormatException('Invalid insight reason');
  }
}

class _InsightLine extends StatefulWidget {
  const _InsightLine({
    super.key,
    required this.profile,
    required this.scope,
    required this.type,
    required this.tmdbId,
  });

  final String profile;
  final String scope;
  final MediaType type;
  final int tmdbId;

  @override
  State<_InsightLine> createState() => _InsightLineState();
}

class _InsightLineState extends State<_InsightLine> {
  static final _cache = <(String, MediaType, int), (DateTime, _Insight?)>{};
  static DateTime? _retryAfter;
  (String, MediaType, int) get _key =>
      (widget.scope, widget.type, widget.tmdbId);

  _Insight? _insight;

  CancelToken? _request;

  @override
  void initState() {
    super.initState();
    final cached = _cache.remove(_key);
    if (cached != null && DateTime.now().isBefore(cached.$1)) {
      _cache[_key] = cached;
      _insight = cached.$2;
    } else if (_retryAfter == null || !DateTime.now().isBefore(_retryAfter!)) {
      _generate();
    }
  }

  Future<void> _generate() async {
    if (_request != null || BackendApi.profileCacheKey != widget.scope) return;
    final request = CancelToken();
    _request = request;
    try {
      final response = await BackendApi.dio.post<Map<String, dynamic>>(
        '${Api.ServerUrl}/media-insights/why-youd-like',
        data: {
          'profile_id': widget.profile,
          'media_type': widget.type == MediaType.show ? 'show' : 'movie',
          'tmdb_id': widget.tmdbId,
        },
        options: Options(contentType: Headers.jsonContentType),
        cancelToken: request,
      );
      final insight = _Insight.fromResponse(response.data);
      if (!mounted || BackendApi.profileCacheKey != widget.scope) return;
      final ttl = insight == null
          ? const Duration(minutes: 5)
          : const Duration(hours: 1);
      _cache[_key] = (DateTime.now().add(ttl), insight);
      if (_cache.length > 48) _cache.remove(_cache.keys.first);
      if (insight != null) setState(() => _insight = insight);
    } on DioException catch (error) {
      if (error.response?.statusCode == 429) {
        _retryAfter = DateTime.now().add(const Duration(minutes: 1));
      }
    } on FormatException {
      // Optional metadata should never replace the overview with an error.
    }
  }

  @override
  void dispose() {
    _request?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final insight = _insight;
    if (insight == null) return const SizedBox.shrink();
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8,
        children: [
          Icon(LucideIcons.heart, size: 16, color: colors.mutedForeground),
          Expanded(
            child: Text(
              insight.text,
              style: TextStyle(
                fontSize: 14,
                height: 1.35,
                color: colors.mutedForeground,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
