import 'package:go_router/go_router.dart';
import 'package:petal/models/media_type.dart';
import 'package:petal/models/tmdb/tmdb_movie.dart';
import 'package:petal/models/tmdb/tmdb_show.dart';
import 'package:petal/models/watch_history/day_watch.dart';
import 'package:petal/widgets/ios/ios_controls.dart';
import 'package:petal/widgets/library/history_dates.dart';
import 'package:petal/widgets/media/title_metadata_builder.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

class DayWatchTile extends StatelessWidget {
  final DayWatch item;

  const DayWatchTile({super.key, required this.item});

  @override
  Widget build(BuildContext context) {
    final isShow = item.type == MediaType.show;
    final episode = isShow && item.season != null && item.episode != null;
    final colors = Theme.of(context).colorScheme;
    return TitleMetadataBuilder(
      tmdbId: item.tmdbId,
      type: item.type,
      builder: (context, snapshot) {
        final name = switch (snapshot.data) {
          TmdbMovie movie => movie.title.trim(),
          TmdbShow show => show.name.trim(),
          _ => '',
        };
        final detail = episode
            ? 'S${item.season} · E${item.episode}'
            : isShow
            ? 'Series'
            : 'Movie';
        return PetalButton.card(
          leading: Icon(
            isShow ? LucideIcons.tv : LucideIcons.clapperboard,
            color: colors.primary,
            size: 20,
          ),
          trailing: Icon(
            LucideIcons.chevronRight,
            size: 16,
            color: colors.mutedForeground,
          ),
          onPressed: () => context.push(
            episode
                ? '/episode?tmdb=${item.tmdbId}&s=${item.season}&e=${item.episode}'
                : isShow
                ? '/series?tmdb=${item.tmdbId}'
                : '/movie?tmdb=${item.tmdbId}',
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 3,
            children: [
              Text(
                name.isNotEmpty
                    ? name
                    : snapshot.connectionState == ConnectionState.done
                    ? 'Title unavailable'
                    : 'Loading title…',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                '$detail  ·  ${historyTime(context, item.at)}',
                style: TextStyle(fontSize: 14, color: colors.mutedForeground),
              ),
            ],
          ),
        );
      },
    );
  }
}
