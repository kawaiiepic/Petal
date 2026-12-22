import 'package:petal/widgets/profile/social_avatar.dart';
import 'package:petal/utils/watch_meta.dart';
import 'package:flutter/cupertino.dart' as ios;
import 'package:petal/api/backend/backend_api.dart';
import 'package:flutter/services.dart' show TextInputAction;
import 'package:petal/widgets/ios/ios_controls.dart';
import 'package:go_router/go_router.dart';
import 'package:petal/api/social_api.dart';
import 'package:petal/models/social/title_comment.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

class TitleComments extends StatefulWidget {
  final String mediaType;
  final int tmdbId;

  const TitleComments({
    super.key,
    required this.mediaType,
    required this.tmdbId,
  });

  @override
  State<TitleComments> createState() => _TitleCommentsState();
}

class _TitleCommentsState extends State<TitleComments> {
  final _controller = TextEditingController();
  List<TitleComment> _comments = const [];
  bool _loading = true;
  bool _posting = false;
  bool _loadFailed = false;
  String? _postError;
  int _revision = 0;
  int _visible = 20;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant TitleComments oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.mediaType != widget.mediaType ||
        oldWidget.tmdbId != widget.tmdbId) {
      _controller.clear();
      _visible = 20;
      _comments = const [];
      _posting = false;
      _postError = null;
      _load();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final revision = ++_revision;
    setState(() {
      _loading = true;
      _loadFailed = false;
    });
    try {
      final comments = await SocialApi.comments(
        widget.mediaType,
        widget.tmdbId,
      );
      if (mounted && revision == _revision) {
        setState(() {
          _comments = comments;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted && revision == _revision)
        setState(() {
          _loading = false;
          _loadFailed = true;
        });
    }
  }

  Future<void> _post() async {
    final text = _controller.text.trim();
    if (text.isEmpty || _posting) return;
    if (BackendApi.authState.selectedProfile == null) {
      setState(() => _postError = 'Select a profile before posting.');
      return;
    }
    final revision = _revision;
    bool current() => mounted && revision == _revision;
    setState(() {
      _posting = true;
      _postError = null;
    });
    try {
      await SocialApi.postComment(widget.mediaType, widget.tmdbId, text);
      if (!current()) return;
      _controller.clear();
      setState(() => _posting = false);
      await _load();
    } catch (_) {
      if (current())
        setState(() => _postError = 'Couldn’t post. Your draft is still here.');
    } finally {
      if (current()) setState(() => _posting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_postError != null)
          Semantics(liveRegion: true, child: Text(_postError!)),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: PetalTextField(
                enabled: !_posting,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => _post(),
                controller: _controller,
                placeholder: const Text('Write a comment'),
              ),
            ),
            const SizedBox(width: 8),
            ValueListenableBuilder(
              valueListenable: _controller,
              builder: (_, value, _) => value.text.trim().isEmpty
                  ? PetalButton.secondary(
                      child: Text(
                        'Post',
                        style: TextStyle(color: colors.foreground),
                      ),
                    )
                  : PetalButton.primary(
                      onPressed: _posting ? null : _post,
                      child: _posting
                          ? const PetalActivityIndicator(size: 18)
                          : const Text('Post'),
                    ),
            ),
          ],
        ),

        const SizedBox(height: 16),
        if (_loading)
          const Center(child: PetalActivityIndicator())
        else if (_loadFailed)
          PetalButton.outline(
            leading: const Icon(LucideIcons.refreshCw, size: 16),
            onPressed: _posting ? null : _load,
            child: const Text('Retry loading comments'),
          )
        else if (_comments.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(
              'No comments yet',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 15, color: colors.mutedForeground),
            ),
          )
        else ...[
          PetalCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            child: Column(
              children: [
                for (final (index, comment)
                    in _comments.take(_visible).indexed) ...[
                  if (index > 0)
                    Container(
                      height: .5,
                      color: colors.mutedForeground.withValues(alpha: .25),
                    ),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 10,
                      children: [
                        ExcludeSemantics(
                          child: ios.CupertinoButton(
                            padding: EdgeInsets.zero,
                            onPressed: () => context.push(
                              '/profile/${Uri.encodeComponent(comment.profileId)}',
                            ),
                            child: SocialAvatar(
                              name: comment.name,
                              avatar: comment.avatar,
                              size: 40,
                            ),
                          ),
                        ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            spacing: 5,
                            children: [
                              ios.CupertinoButton(
                                padding: EdgeInsets.zero,
                                alignment: Alignment.centerLeft,
                                minimumSize: const Size(44, 44),
                                onPressed: () => context.push(
                                  '/profile/${Uri.encodeComponent(comment.profileId)}',
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      comment.name,
                                      style: TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w600,
                                        color: colors.foreground,
                                      ),
                                    ),
                                    if (comment
                                            .createdAt
                                            .millisecondsSinceEpoch >
                                        0)
                                      Text(
                                        WatchMeta.relative(comment.createdAt),
                                        style: TextStyle(
                                          color: colors.mutedForeground,
                                          fontSize: 12,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              Text(
                                comment.body,
                                style: TextStyle(
                                  fontSize: 16,
                                  height: 1.35,
                                  fontWeight: FontWeight.w400,
                                  color: colors.foreground,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (_comments.length > _visible)
            PetalButton.ghost(
              onPressed: () => setState(() => _visible += 20),
              child: const Text('Show more comments'),
            ),
        ],
      ],
    );
  }
}

class CollapsibleTitleComments extends StatefulWidget {
  final String mediaType;
  final int tmdbId;

  const CollapsibleTitleComments({
    super.key,
    required this.mediaType,
    required this.tmdbId,
  });

  @override
  State<CollapsibleTitleComments> createState() =>
      _CollapsibleTitleCommentsState();
}

class _CollapsibleTitleCommentsState extends State<CollapsibleTitleComments> {
  bool _expanded = false;
  bool _opened = false;

  @override
  void didUpdateWidget(covariant CollapsibleTitleComments oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tmdbId != widget.tmdbId ||
        oldWidget.mediaType != widget.mediaType) {
      _expanded = false;
      _opened = false;
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      PetalButton.ghost(
        alignment: Alignment.centerLeft,
        onPressed: () {
          if (_expanded) FocusScope.of(context).unfocus();
          setState(() {
            _expanded = !_expanded;
            _opened = _opened || _expanded;
          });
        },
        child: Row(
          children: [
            Expanded(
              child: Text(
                'Comments',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.foreground,
                ),
              ).h4,
            ),
            Icon(
              _expanded ? LucideIcons.chevronUp : LucideIcons.chevronDown,
              color: Theme.of(context).colorScheme.foreground,
            ),
          ],
        ),
      ),
      if (_opened)
        Offstage(
          offstage: !_expanded,
          child: Padding(
            padding: const EdgeInsets.only(top: 12),
            child: TitleComments(
              key: ValueKey('${widget.mediaType}:${widget.tmdbId}'),
              mediaType: widget.mediaType,
              tmdbId: widget.tmdbId,
            ),
          ),
        ),
    ],
  );
}
