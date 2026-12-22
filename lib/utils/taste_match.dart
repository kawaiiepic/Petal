import 'package:petal/models/tmdb/cast_member.dart';
import 'package:petal/models/library/title_rating.dart';
import 'package:petal/models/media_type.dart';
import 'package:petal/models/tmdb/tmdb_movie.dart';
import 'package:petal/models/tmdb/tmdb_show.dart';
import 'package:petal/models/watch_history/watch_history_item.dart';
import 'package:petal/utils/watch_progress.dart';

typedef TasteKey = (MediaType, int);
typedef TasteSeed = ({TasteKey key, TitleRating rating});
typedef TasteResult = ({int percent, String explanation});

/// Only content attributes are used here. Popularity and public votes are
/// deliberately excluded from both the explanation and the score.
class TasteTitle {
  const TasteTitle({
    required this.key,
    required this.name,
    required this.genres,
    this.cast = const {},
    this.creators = const {},
    this.related = const {},
    this.collection,
  });
  final TasteKey key;
  final String name;
  final Map<int, String> genres, cast, creators;
  final Set<int> related;
  final int? collection;

  factory TasteTitle.movie(TmdbMovie movie) => TasteTitle(
    key: (MediaType.movie, movie.id),
    name: movie.title,
    genres: {for (final g in movie.genres) g.id: g.name},
    creators: {
      for (final c in movie.credits?.crew ?? [])
        if (c.job == 'Director') c.id: c.name,
    },
    cast: {
      for (final c in movie.credits?.cast.take(8) ?? const <CastMember>[])
        c.id: c.name,
    },
    related: {for (final r in movie.recommendations?.results ?? []) r.id},
    collection: movie.belongsToCollection?.id,
  );

  factory TasteTitle.show(TmdbShow show) => TasteTitle(
    key: (MediaType.show, show.id),
    name: show.name,
    genres: {for (final g in show.genres) g.id: g.name},
    creators: {for (final c in show.createdBy) c.id: c.name},
    cast: {
      for (final c in show.credits?.cast.take(8) ?? const <CastMember>[])
        c.id: c.name,
    },
    related: {for (final r in show.recommendations?.results ?? []) r.id},
  );
}

abstract final class TasteMatch {
  /// Reserve room for recent viewing even on profiles with many favorites.
  static List<TasteSeed> seeds(
    TasteKey target,
    List<TasteSeed> rated,
    List<WatchHistoryItem> history,
  ) {
    final recent = [...history]
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    final seen = {target};
    final favorites = [
      for (final rating in [TitleRating.love, TitleRating.like])
        for (final item in rated)
          if (item.rating == rating && seen.add(item.key)) item,
    ];
    final watched = <TasteSeed>[];
    for (final item in recent) {
      final key = (item.mediaType, item.tmdbId);
      if (seen.contains(key)) continue;
      final finished = item.mediaType == MediaType.movie
          ? WatchProgress.isWatched(item.completion)
          : item.episodes
                    .where(
                      (e) =>
                          e.season > 0 && WatchProgress.isWatched(e.completion),
                    )
                    .take(2)
                    .length ==
                2;
      if (!finished) continue;
      seen.add(key);
      watched.add((key: key, rating: TitleRating.none));
      if (watched.length == 8) break;
    }
    return [
      ...favorites.take(6),
      ...watched,
      ...favorites.skip(6),
    ].take(8).toList();
  }

  static TasteResult? compare(
    TasteTitle target,
    List<(TasteTitle, TitleRating)> examples,
  ) {
    final seen = {target.key};
    final evidence = <int, double>{};
    final matches =
        <
          ({
            double strength,
            String title,
            String verb,
            String reason,
            List<int> genres,
            bool genreOnly,
            bool specific,
          })
        >[];
    var closest = 0.0, connection = 0.0;
    const broad = {18, 35, 28, 10759};
    for (final (other, rating) in examples) {
      if (other.name.trim().isEmpty || !seen.add(other.key)) continue;
      final (weight, verb) = switch (rating) {
        TitleRating.love => (1.0, 'loved'),
        TitleRating.like => (.82, 'liked'),
        TitleRating.none => (.5, 'watched'),
      };
      final shared = target.genres.keys
          .where(other.genres.containsKey)
          .toList();
      for (final id in shared) {
        // Repeated evidence strengthens a genre with diminishing returns.
        final support = weight * (broad.contains(id) ? .36 : .68);
        evidence[id] = 1 - (1 - (evidence[id] ?? 0)) * (1 - support);
      }
      final sameType = target.key.$1 == other.key.$1;
      final series =
          sameType &&
          (target.collection ?? 0) > 0 &&
          target.collection == other.collection;
      final creator = target.creators.entries
          .where(
            (e) =>
                e.key > 0 &&
                e.value.isNotEmpty &&
                other.creators.containsKey(e.key),
          )
          .firstOrNull;
      final actor = target.cast.entries
          .where(
            (e) =>
                e.key > 0 &&
                e.value.isNotEmpty &&
                other.cast.containsKey(e.key),
          )
          .firstOrNull;
      final related = sameType && target.related.contains(other.key.$2);
      if (shared.isEmpty &&
          !series &&
          creator == null &&
          actor == null &&
          !related)
        continue;
      final overlap = shared.isEmpty
          ? 0.0
          : 2 * shared.length / (target.genres.length + other.genres.length);
      final similarity = weight * overlap;
      if (similarity > closest) closest = similarity;
      final link =
          weight *
          (series
              ? 1.0
              : creator != null
              ? .95
              : actor != null
              ? .7
              : related
              ? .6
              : 0.0);
      if (link > connection) connection = link;
      final genres = shared
          .map((id) => target.genres[id]!)
          .take(2)
          .join(' and ');
      final reason = series
          ? 'part of the same film series'
          : creator != null
          ? 'also from ${creator.value}'
          : actor != null
          ? 'also starring ${actor.value}'
          : genres.isNotEmpty
          ? 'also tagged $genres'
          : 'a related title on TMDB';
      matches.add((
        strength: similarity + link,
        title: other.name,
        verb: verb,
        reason: reason,
        genres: shared,
        genreOnly:
            !series && creator == null && actor == null && shared.isNotEmpty,
        specific:
            link > 0 ||
            shared.any((id) => !broad.contains(id)) ||
            shared.length > 1,
      ));
    }
    if (matches.isEmpty || (matches.length < 2 && !matches.first.specific))
      return null;
    matches.sort((a, b) => b.strength.compareTo(a.strength));
    final best = matches.first;
    final next = matches
        .skip(1)
        .where(
          (m) =>
              m.title != best.title && (m.specific || m.reason == best.reason),
        )
        .firstOrNull;
    String explain() {
      if (next != null && best.genreOnly && next.genreOnly) {
        final common = best.genres.where(next.genres.contains).toList();
        if (common.isNotEmpty) {
          final label = target.genres[common.first]!;
          if (best.verb == next.verb) {
            return 'You ${best.verb} two other $label titles, ${best.title} and ${next.title}.';
          }
          return 'You ${best.verb} ${best.title} and ${next.verb} ${next.title}. All three share the $label genre.';
        }
      }
      if (next != null &&
          next.reason == best.reason &&
          next.verb == best.verb) {
        return 'You ${best.verb} ${best.title} and ${next.title}, both ${best.reason}.';
      }
      final first = 'You ${best.verb} ${best.title}, ${best.reason}.';
      if (next == null || best.genreOnly && next.genreOnly) return first;
      return '$first You ${next.verb} ${next.title}, ${next.reason}.';
    }

    // A similarity index, not a probability. Combine recurring genre support,
    // the closest genre overlap, and concrete links such as a shared director.
    final coverage = target.genres.isEmpty
        ? 0.0
        : evidence.values.fold(0.0, (a, b) => a + b) / target.genres.length;
    final score = 55 * coverage + 25 * closest + 20 * connection;
    return (percent: score.round().clamp(0, 100), explanation: explain());
  }
}
