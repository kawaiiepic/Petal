import 'package:petal/models/tmdb/spoken_language.dart';
import 'package:petal/models/tmdb/tmdb_movie.dart';
import 'package:petal/models/tmdb/tmdb_show.dart';
import 'package:petal/utils/media_formatting.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

/// The About card and the Information and Languages lists that close a title
/// page. Facts TMDB does not know are left out.
class TitleInformation extends StatelessWidget {
  const TitleInformation({
    super.key,
    required this.title,
    required this.overview,
    required this.genres,
    required this.information,
    required this.languages,
  });

  factory TitleInformation.movie(TmdbMovie movie) => TitleInformation(
    title: movie.title,
    overview: movie.overview,
    genres: [for (final genre in movie.genres) genre.name],
    information: {
      'Studio': movie.productionCompanies.firstOrNull?.name ?? '',
      'Released': movie.releaseDate == null ? '' : '${movie.releaseDate!.year}',
      'Run Time': (movie.runtime ?? 0) > 0
          ? MediaFormatting.formatRuntime(movie.runtime!)
          : '',
      'Region of Origin': [
        for (final country in movie.productionCountries) country.name,
      ].join(', '),
      'Status': movie.status,
    },
    languages: _languages(movie.originalLanguage, movie.spokenLanguages),
  );

  factory TitleInformation.show(TmdbShow show) => TitleInformation(
    title: show.name,
    overview: show.overview,
    genres: [for (final genre in show.genres) genre.name],
    information: {
      'Network': [for (final network in show.networks) network.name].join(', '),
      'Created By': [for (final person in show.createdBy) person.name].join(', '),
      'Released': '${DateTime.tryParse(show.firstAirDate)?.year ?? ''}',
      'Region of Origin': [
        for (final country in show.productionCountries) country.name,
      ].join(', '),
      'Status': show.status,
    },
    languages: _languages(
      show.languages.firstOrNull ?? '',
      show.spokenLanguages,
    ),
  );

  final String title, overview;
  final List<String> genres;
  final Map<String, String> information, languages;

  static Map<String, String> _languages(
    String original,
    List<SpokenLanguage> spoken,
  ) => {
    'Original Audio':
        spoken
            .where((language) => language.iso639_1 == original)
            .firstOrNull
            ?.englishName ??
        '',
    'Spoken': [for (final language in spoken) language.englishName]
        .where((name) => name.isNotEmpty)
        .join(', '),
  };

  static const _heading = TextStyle(fontSize: 22, fontWeight: FontWeight.w700);

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final lists = [
      for (final (heading, facts) in [
        ('Information', information),
        ('Languages', languages),
      ])
        if (facts.values.any((value) => value.trim().isNotEmpty))
          _list(heading, facts, colors),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 28),
        Semantics(header: true, child: const Text('About', style: _heading)),
        const SizedBox(height: 12),
        if (overview.trim().isNotEmpty)
          Container(
            constraints: const BoxConstraints(maxWidth: 560),
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: colors.foreground.withValues(alpha: .07),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (genres.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text(
                      genres.join(', ').toUpperCase(),
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        letterSpacing: .3,
                        color: colors.mutedForeground,
                      ),
                    ),
                  ),
                const SizedBox(height: 10),
                Text(
                  overview,
                  style: const TextStyle(fontSize: 15, height: 1.45),
                ),
              ],
            ),
          ),
        if (lists.isNotEmpty) ...[
          const SizedBox(height: 24),
          LayoutBuilder(
            builder: (context, constraints) => constraints.maxWidth < 560
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 24,
                    children: lists,
                  )
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 32,
                    children: [for (final list in lists) Expanded(child: list)],
                  ),
          ),
        ],
        const SizedBox(height: 12),
      ],
    );
  }

  Widget _list(String heading, Map<String, String> facts, ColorScheme colors) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 10,
        children: [
          Semantics(
            header: true,
            child: Text(
              heading,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),
          ),
          for (final MapEntry(:key, :value) in facts.entries)
            if (value.trim().isNotEmpty)
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    key,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    value,
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.35,
                      color: colors.mutedForeground,
                    ),
                  ),
                ],
              ),
        ],
      );
}
