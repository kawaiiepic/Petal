import 'package:petal/models/tmdb/season_summary.dart';
import 'package:petal/models/tmdb/tmdb_show.dart';
import 'package:petal/widgets/focus_lift.dart';
import 'package:petal/widgets/ios/petal_action_menu.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

/// The selected season as the episode row's heading. It opens the season list
/// when there is more than one.
class SeasonDropdown extends StatelessWidget {
  final TmdbShow? tvShow;
  final SeasonSummary? selectedSeason;
  final void Function(SeasonSummary) onSeasonChanged;

  const SeasonDropdown({
    super.key,
    required this.tvShow,
    required this.selectedSeason,
    required this.onSeasonChanged,
  });

  static String nameOf(SeasonSummary season) {
    final name = season.name.trim();
    if (name.isNotEmpty) return name;
    return season.seasonNumber == 0
        ? 'Specials'
        : 'Season ${season.seasonNumber}';
  }

  static String _option(SeasonSummary season) {
    final count = season.episodeCount;
    if (count == 0) return nameOf(season);
    return '${nameOf(season)} · $count ${count == 1 ? 'episode' : 'episodes'}';
  }

  Future<void> _choose(BuildContext context, SeasonSummary current) async {
    final seasons = tvShow!.seasons;
    final index = await showPetalActionMenu<int>(
      context,
      title: 'Select a season',
      selected: seasons.indexOf(current),
      options: {
        for (final (index, season) in seasons.indexed) index: _option(season),
      },
    );
    if (index != null && context.mounted) onSeasonChanged(seasons[index]);
  }

  @override
  Widget build(BuildContext context) {
    final seasons = tvShow?.seasons ?? const <SeasonSummary>[];
    if (seasons.isEmpty) return const SizedBox.shrink();
    final current = selectedSeason ?? seasons.first;
    final heading = Text(
      nameOf(current),
      style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
    );
    if (seasons.length == 1) return Semantics(header: true, child: heading);
    return Builder(
      builder: (anchor) => Semantics(
        header: true,
        button: true,
        child: FocusLift(
          scale: 1.02,
          onTap: () => _choose(anchor, current),
          builder: (context, lifted) => Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 6,
            children: [
              Flexible(
                child: heading,
              ),
              Icon(
                LucideIcons.chevronDown,
                size: 20,
                color: Theme.of(context).colorScheme.mutedForeground,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
