import 'package:petal/models/tmdb/person_cast_credit.dart';
import 'package:petal/widgets/media/title_poster.dart';
import 'package:flutter/widgets.dart';

class FilmographyCard extends StatelessWidget {
  final PersonCastCredit credit;
  const FilmographyCard({super.key, required this.credit});

  @override
  Widget build(BuildContext context) => TitlePoster(
    id: credit.id,
    type: credit.mediaType,
    title: credit.title,
    posterPath: credit.posterPath,
    year: credit.releaseYear,
    character: credit.character,
  );
}
