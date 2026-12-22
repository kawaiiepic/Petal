import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as glass;
import 'package:petal/widgets/ios/petal_action_menu.dart';
import 'package:petal/models/tmdb/season_summary.dart';
import 'package:petal/models/tmdb/tmdb_show.dart';
import 'package:petal/widgets/ios/ios_controls.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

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

  String _label(SeasonSummary season) {
    final name = season.name.trim();
    final title = name.isNotEmpty
        ? name
        : season.seasonNumber == 0
        ? 'Specials'
        : 'Season ${season.seasonNumber}';
    final count = season.episodeCount;
    if (count == 0) return title;
    return '$title · $count ${count == 1 ? 'episode' : 'episodes'}';
  }

  @override
  Widget build(BuildContext context) {
    final seasons = tvShow?.seasons ?? const <SeasonSummary>[];
    if (seasons.isEmpty) return const SizedBox.shrink();
    if (seasons.length == 1) {
      return Text(
        _label(seasons.single),
        style: const TextStyle(fontWeight: FontWeight.w500),
      );
    }
    if (usesTouchMenus(context)) {
      return PetalButton.outline(
        trailing: const Icon(LucideIcons.chevronDown, size: 16),
        onPressed: () async {
          SeasonSummary? choice;
          await glass.showGlassActionSheet<void>(
            context: context,
            title: 'Select a season',
            actions: [
              for (final season in seasons)
                glass.GlassActionSheetAction(
                  label: _label(season),
                  icon: season == selectedSeason
                      ? const Icon(LucideIcons.check)
                      : null,
                  onPressed: () => choice = season,
                ),
            ],
          );
          if (context.mounted && choice != null) onSeasonChanged(choice!);
        },
        child: Text(_label(selectedSeason ?? seasons.first)),
      );
    }
    return PetalPicker<SeasonSummary>(
      title: 'Select a season',
      value: selectedSeason ?? seasons.first,
      options: {for (final season in seasons) season: _label(season)},
      onChanged: onSeasonChanged,
    );
  }
}
