import 'package:petal/models/media_type.dart';
import 'package:petal/models/watch_history/day_watch.dart';
import 'package:petal/models/watch_history/watch_history_item.dart';
import 'package:petal/utils/history_timeline.dart';

class WatchStatsSnapshot {
  final int shows;
  final int movies;
  final int episodes;
  final int plays;
  final int showsThisMonth;
  final int moviesThisMonth;
  final int episodesThisMonth;
  final double episodesPerDay;
  final int streak;
  final Map<DateTime, int> activityByDay;
  final Map<DateTime, List<DayWatch>> titlesByDay;
  final DateTime month;

  const WatchStatsSnapshot({
    required this.shows,
    required this.movies,
    required this.episodes,
    required this.plays,
    required this.showsThisMonth,
    required this.moviesThisMonth,
    required this.episodesThisMonth,
    required this.episodesPerDay,
    required this.streak,
    required this.activityByDay,
    required this.titlesByDay,
    required this.month,
  });

  static int _streakFor(Map<DateTime, int> activity) {
    final now = DateTime.now();
    var day = DateTime(now.year, now.month, now.day);
    if ((activity[day] ?? 0) == 0) {
      day = DateTime(day.year, day.month, day.day - 1);
    }
    var streak = 0;
    while ((activity[day] ?? 0) > 0) {
      streak++;
      day = DateTime(day.year, day.month, day.day - 1);
    }
    return streak;
  }

  static WatchStatsSnapshot fromHistory(
    List<WatchHistoryItem> history, {
    DateTime? month,
  }) {
    final now = DateTime.now();
    final focus = month ?? DateTime(now.year, now.month);
    final monthStart = DateTime(focus.year, focus.month);
    final monthEnd = DateTime(focus.year, focus.month + 1);

    // Use the same completed plays as History, including previous watches
    // while a rewatch is still in progress.
    final timeline = historyTimeline(history);
    final shows = <int>{}, movies = <int>{};
    final episodes = <(int, int, int)>{};
    final datedEpisodes = <(int, int, int)>{};
    final monthlyShows = <int>{}, monthlyMovies = <int>{};
    final monthlyEpisodes = <(int, int, int)>{};
    DateTime? first;
    final activity = <DateTime, int>{};
    final titles = <DateTime, List<DayWatch>>{};

    for (final play in timeline) {
      final item = play.item;
      final id = item.tmdbId;
      final ep = play.episode;
      final when = play.date?.toLocal();
      final inMonth =
          when != null && !when.isBefore(monthStart) && when.isBefore(monthEnd);
      if (item.mediaType == MediaType.movie) {
        movies.add(id);
        if (inMonth) monthlyMovies.add(id);
      } else if (ep != null) {
        final key = (id, ep.season, ep.episode);
        shows.add(id);
        episodes.add(key);
        if (when != null) datedEpisodes.add(key);
        if (inMonth) {
          monthlyShows.add(id);
          monthlyEpisodes.add(key);
        }
      }
      // An undated play counts toward lifetime totals only. Updating a
      // progress record doesn't establish when the viewer finished it.
      if (when == null) continue;
      final day = DateTime(when.year, when.month, when.day);
      activity[day] = (activity[day] ?? 0) + 1;
      (titles[day] ??= []).add(
        DayWatch(
          tmdbId: id,
          type: item.mediaType,
          at: when,
          season: ep?.season,
          episode: ep?.episode,
        ),
      );
      first = when; // historyTimeline is newest first.
    }

    final spanDays = first == null
        ? 1
        : now.difference(first).inDays.clamp(1, 36500);
    return WatchStatsSnapshot(
      shows: shows.length,
      movies: movies.length,
      episodes: episodes.length,
      plays: timeline.length,
      showsThisMonth: monthlyShows.length,
      moviesThisMonth: monthlyMovies.length,
      episodesThisMonth: monthlyEpisodes.length,
      episodesPerDay: datedEpisodes.length / spanDays,
      streak: _streakFor(activity),
      activityByDay: activity,
      titlesByDay: titles,
      month: monthStart,
    );
  }
}
