import 'package:flutter/cupertino.dart' as ios;
import 'package:go_router/go_router.dart';
import 'package:petal/api/api.dart';
import 'package:petal/api/collection_metadata.dart';
import 'package:petal/models/library/collection_history_entry.dart';
import 'package:petal/models/tmdb/tmdb_movie.dart';
import 'package:petal/models/tmdb/tmdb_show.dart';
import 'package:petal/utils/history_timeline.dart';
import 'package:petal/widgets/ios/ios_controls.dart';
import 'package:petal/widgets/library/history_dates.dart';
import 'package:petal/widgets/library/history_title_dialog.dart';
import 'package:petal/widgets/media/media_card.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

/// All plays of a title on one local day, latest first.
class HistoryPlayCard extends StatefulWidget {
  final List<HistoryPlay> plays;
  const HistoryPlayCard({super.key, required this.plays});

  HistoryPlay get play => plays.first;

  @override
  State<HistoryPlayCard> createState() => _HistoryPlayCardState();
}

class _HistoryPlayCardState extends State<HistoryPlayCard> {
  late Future<Object> _metadata = _load();
  bool _expanded = false;

  Future<Object> _load() => CollectionMetadata.get(
    widget.play.item.tmdbId,
    widget.play.item.mediaType,
  );

  @override
  void didUpdateWidget(covariant HistoryPlayCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.play.item.tmdbId != widget.play.item.tmdbId ||
        oldWidget.play.item.mediaType != widget.play.item.mediaType) {
      _metadata = _load();
      _expanded = false;
    }
  }

  void _open(HistoryPlay play) {
    final episode = play.episode;
    final id = play.item.tmdbId;
    context.push(
      episode == null
          ? '/movie?tmdb=$id'
          : '/episode?tmdb=$id&s=${episode.season}&e=${episode.episode}',
    );
  }

  String _label(HistoryPlay play) {
    final episode = play.episode;
    if (episode == null) return 'Movie';
    return 'S${episode.season} · E${episode.episode}';
  }

  @override
  Widget build(BuildContext context) {
    final play = widget.play;
    final item = play.item;
    final plays = widget.plays;
    final colors = Theme.of(context).colorScheme;
    final largeText = MediaQuery.textScalerOf(context).scale(16) > 21;
    final muted = TextStyle(fontSize: 13, color: colors.mutedForeground);
    return FutureBuilder<Object>(
      future: _metadata,
      initialData: CollectionMetadata.peek(item.tmdbId, item.mediaType),
      builder: (context, snapshot) {
        final title = CollectionHistoryEntry(
          item: item,
          metadata: snapshot.data,
        ).title;
        final path = switch (snapshot.data) {
          TmdbShow show => show.posterPath,
          TmdbMovie movie => movie.posterPath,
          _ => null,
        };
        final loading =
            !snapshot.hasData &&
            snapshot.connectionState != ConnectionState.done;
        void manage() => ios.showCupertinoDialog<void>(
          context: context,
          barrierDismissible: true,
          builder: (_) => HistoryTitleDialog(
            tmdbId: item.tmdbId,
            type: item.mediaType,
            title: title,
          ),
        );
        final episodes = plays
            .map((p) => (p.episode?.season, p.episode?.episode))
            .toSet()
            .length;
        final summary = episodes > 1 && episodes == plays.length
            ? '$episodes episodes'
            : '${plays.length} plays';
        return PetalCard(
          padding: const EdgeInsets.all(10),
          child: Column(
            children: [
              Row(
                spacing: 12,
                children: [
                  if (!largeText || MediaQuery.sizeOf(context).width >= 600)
                    SizedBox(
                      width: 72,
                      height: 100,
                      child: MediaCard(
                        orientation: Orientation.portrait,
                        label: '$title · ${_label(play)}',
                        imageUrl: path == null || path.isEmpty
                            ? null
                            : Api.proxyImage(
                                path.startsWith('http')
                                    ? path
                                    : 'https://image.tmdb.org/t/p/w342$path',
                              ),
                        isLoading: loading,
                        showLogo: false,
                        showProgress: false,
                        showDefaultContextMenu: false,
                        primaryActionLabel: 'View details',
                        onTap: () => _open(play),
                        extraContextItems: [
                          MenuButton(
                            leading: const Icon(LucideIcons.history),
                            child: const Text('Manage history'),
                            onPressed: (_) => manage(),
                          ),
                        ],
                      ),
                    ),
                  Expanded(
                    child: ios.CupertinoButton(
                      padding: EdgeInsets.zero,
                      alignment: Alignment.centerLeft,
                      onPressed: () {
                        if (plays.length == 1) {
                          _open(play);
                        } else {
                          setState(() => _expanded = !_expanded);
                        }
                      },
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 5,
                        children: [
                          Text(
                            loading ? 'Loading title…' : title,
                            maxLines: largeText ? 4 : 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: colors.foreground,
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          if (plays.length == 1)
                            Text(_label(play), style: muted)
                          else
                            Row(
                              spacing: 5,
                              children: [
                                Flexible(
                                  child: Text(
                                    summary,
                                    style: TextStyle(
                                      color: colors.primary,
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                Icon(
                                  _expanded
                                      ? LucideIcons.chevronUp
                                      : LucideIcons.chevronDown,
                                  size: 15,
                                  color: colors.primary,
                                ),
                              ],
                            ),
                          if (play.date case final date?)
                            Text(
                              plays.length == 1
                                  ? historyTime(context, date)
                                  : play.episode == null
                                  ? 'Last at ${historyTime(context, date)}'
                                  : 'Latest · ${_label(play)} · ${historyTime(context, date)}',
                              style: muted,
                            ),
                        ],
                      ),
                    ),
                  ),
                  PetalIconButton(
                    onPressed: manage,
                    icon: Icon(
                      LucideIcons.pencil,
                      size: 18,
                      color: colors.mutedForeground,
                      semanticLabel: 'Manage history for $title',
                    ),
                  ),
                ],
              ),
              if (_expanded && plays.length > 1)
                for (final entry in plays)
                  ios.CupertinoButton(
                    key: ValueKey(entry.key),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    onPressed: () => _open(entry),
                    child: Row(
                      spacing: 8,
                      children: [
                        Expanded(
                          child: Text(
                            _label(entry),
                            style: TextStyle(
                              fontSize: 14,
                              color: colors.foreground,
                            ),
                          ),
                        ),
                        if (entry.date case final date?)
                          Text(historyTime(context, date), style: muted),
                        Icon(
                          LucideIcons.chevronRight,
                          size: 15,
                          color: colors.mutedForeground,
                        ),
                      ],
                    ),
                  ),
            ],
          ),
        );
      },
    );
  }
}
