import 'package:petal/navigation/desktop_media_tabs.dart';
import 'package:petal/navigation/tv_layout.dart';
import 'package:petal/models/media_type.dart';
import 'package:petal/models/tmdb/tmdb_show.dart';
import 'package:petal/widgets/overview/library_actions.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

class OverviewHeroActions extends StatelessWidget {
  final Widget play;
  final int? tmdbId;
  final MediaType mediaType;
  final TmdbShow? show;
  final String? title;

  const OverviewHeroActions({
    super.key,
    required this.play,
    required this.mediaType,
    this.tmdbId,
    this.show,
    this.title,
  });

  @override
  Widget build(BuildContext context) {
    final compact = TvLayout.isCompact(context);
    return Wrap(
      alignment: compact ? WrapAlignment.center : WrapAlignment.start,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      runSpacing: 12,
      children: [
        // Phones give playback its own full-width line.
        if (compact)
          SizedBox(width: 320, child: play)
        else
          play,
        if (tmdbId != null)
          LibraryActions(
            tmdbId: tmdbId!,
            mediaType: mediaType,
            show: show,
            title: title,
          ),
        if (tmdbId != null && title != null && !TvLayout.isCompact(context))
          MediaTabPinButton(tmdbId: tmdbId!, type: mediaType, title: title!),
      ],
    );
  }
}
