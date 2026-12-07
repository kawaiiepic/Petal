import 'package:dio/dio.dart';
import 'package:petal/api/api.dart';
import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/models/media_type.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

/// Requests an explanation only when the viewer chooses to generate one.
class WhyYoudLikeCard extends StatelessWidget {
  const WhyYoudLikeCard({super.key, required this.tmdbId, required this.type});

  final int tmdbId;
  final MediaType type;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: BackendApi.authState,
    builder: (context, _) {
      final scope = BackendApi.profileCacheKey;
      final profile = BackendApi.authState.selectedProfile?.id;
      if (scope == null || profile == null) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.only(top: 16),
        child: _InsightCard(
          key: ValueKey((scope, type, tmdbId)),
          profile: profile,
          scope: scope,
          type: type,
          tmdbId: tmdbId,
        ),
      );
    },
  );
}

class _Insight {
  const _Insight(this.text, this.aiAssisted);
  final String text;
  final bool aiAssisted;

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
        when title.isNotEmpty &&
            genres.isNotEmpty &&
            genres.every((g) => g is String)) {
      final verb = rating == 'love' ? 'loved' : 'liked';
      return _Insight(
        'It shares ${genres.join(', ')} with $title, which you $verb.',
        result['ai_assisted'] == true,
      );
    }
    throw const FormatException('Invalid insight reason');
  }
}

class _InsightCard extends StatefulWidget {
  const _InsightCard({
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
  State<_InsightCard> createState() => _InsightCardState();
}

class _InsightCardState extends State<_InsightCard> {
  static final _cache = <(String, MediaType, int), (DateTime, _Insight)>{};
  static const _cacheAge = Duration(hours: 1);
  (String, MediaType, int) get _key =>
      (widget.scope, widget.type, widget.tmdbId);

  _Insight? _insight;
  String? _message;
  CancelToken? _request;

  @override
  void initState() {
    super.initState();
    final cached = _cache.remove(_key);
    if (cached != null && DateTime.now().difference(cached.$1) < _cacheAge) {
      _cache[_key] = cached;
      _insight = cached.$2;
    }
  }

  Future<void> _generate() async {
    if (_request != null || BackendApi.profileCacheKey != widget.scope) return;
    final request = CancelToken();
    setState(() {
      _request = request;
      _message = null;
    });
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
      if (insight != null) {
        _cache[_key] = (DateTime.now(), insight);
        if (_cache.length > 48) _cache.remove(_cache.keys.first);
      }
      setState(() {
        _insight = insight;
        if (insight == null) {
          _message = 'No genre match yet. Like or love more titles to help Petal find a connection.';
        }
      });
    } catch (error) {
      if (!mounted || BackendApi.profileCacheKey != widget.scope) return;
      setState(() {
        _message = error is DioException && error.response?.statusCode == 429
            ? 'Please wait a minute before trying again.'
            : 'Could not find a reason right now. Try again later.';
      });
    } finally {
      if (mounted) setState(() => _request = null);
    }
  }

  @override
  void dispose() {
    _request?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Card(
    child: Column(
      spacing: 8,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Why you’d like it').semiBold(),
        if (_insight case final insight?) ...[
          Text(insight.text),
          Text(
            insight.aiAssisted
                ? 'AI-assisted · based on your likes'
                : 'Based on your likes',
          ).muted(),
        ] else ...[
          const Text(
            'Uses up to four titles you liked or loved. Only genres and like/love signals may be sent to OpenAI.',
          ).muted(),
          if (_message case final message?) Text(message),
          OutlineButton(
            onPressed: _request == null ? _generate : null,
            child: Text(_request == null ? 'Find out why' : 'Finding a match…'),
          ),
        ],
      ],
    ),
  );
}
