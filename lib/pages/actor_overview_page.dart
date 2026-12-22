import 'package:petal/widgets/ios/petal_status.dart';
import 'package:petal/widgets/profile/social_avatar.dart';
import 'package:petal/widgets/ios/petal_filters.dart';
import 'package:petal/widgets/media/poster_card_shelf.dart';
import 'package:petal/navigation/ios_navigation_dock.dart';
import 'package:petal/api/api.dart';
import 'package:petal/api/tmdb/tmdb.dart';
import 'package:petal/models/media_type.dart';
import 'package:petal/models/tmdb/person_cast_credit.dart';
import 'package:petal/models/tmdb/tmdb_person.dart';
import 'package:petal/navigation/tv_layout.dart';
import 'package:petal/widgets/ios/ios_controls.dart';
import 'package:petal/widgets/media/media_artwork.dart';
import 'package:petal/widgets/overview/filmography_card.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

class ActorOverviewPage extends StatefulWidget {
  final int personId;
  const ActorOverviewPage({super.key, required this.personId});
  @override
  State<ActorOverviewPage> createState() => _ActorOverviewPageState();
}

class _ActorOverviewPageState extends State<ActorOverviewPage> {
  late Future<TmdbPerson> _person;
  MediaType? _filter;
  bool _expanded = false;

  @override
  void initState() {
    super.initState();
    _person = TMDB.person(widget.personId);
  }

  @override
  void didUpdateWidget(covariant ActorOverviewPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.personId != widget.personId) {
      _person = TMDB.person(widget.personId);
      _filter = null;
      _expanded = false;
    }
  }

  String? _age(TmdbPerson person) {
    final born = DateTime.tryParse(person.birthday ?? '');
    if (born == null) return null;
    final end = DateTime.tryParse(person.deathday ?? '') ?? DateTime.now();
    final age =
        end.year -
        born.year -
        ((end.month < born.month ||
                (end.month == born.month && end.day < born.day))
            ? 1
            : 0);
    if (age < 0) return null;
    return person.deathday == null || person.deathday!.isEmpty
        ? '$age years old'
        : '$age at death';
  }

  Widget _heading(String label) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 24, 20, 12),
    child: Text(
      label,
      style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
    ),
  );

  Widget _hero(TmdbPerson person, bool compact) {
    final colors = Theme.of(context).colorScheme;
    final portrait = person.profilePath;
    final url = portrait == null || portrait.trim().isEmpty
        ? null
        : Api.proxyImage(
            portrait.startsWith('https://')
                ? portrait
                : 'https://image.tmdb.org/t/p/w500$portrait',
          );
    final name = person.name.trim().isEmpty
        ? 'Unknown person'
        : person.name.trim();
    final info = [
      if (person.knownForDepartment?.isNotEmpty == true)
        person.knownForDepartment == 'Acting'
            ? 'Actor'
            : person.knownForDepartment!,
      if (_age(person) case final age?) age,
    ].join(' · ');
    return Stack(
      children: [
        if (url != null)
          Positioned.fill(
            child: IgnorePointer(
              child: ShaderMask(
                blendMode: BlendMode.dstIn,
                shaderCallback: (bounds) => const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.white, Colors.transparent],
                ).createShader(bounds),
                child: Opacity(
                  opacity: .16,
                  child: MediaArtwork(imageUrl: url, fit: BoxFit.cover),
                ),
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
          child: Flex(
            direction: compact ? Axis.vertical : Axis.horizontal,
            mainAxisSize: MainAxisSize.min,
            spacing: compact ? 12 : 24,
            children: [
              SocialAvatar(name: name, avatar: url, size: compact ? 98 : 150),
              Flexible(
                fit: FlexFit.loose,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: compact
                      ? CrossAxisAlignment.center
                      : CrossAxisAlignment.start,
                  spacing: 6,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        name,
                        textAlign: compact ? TextAlign.center : TextAlign.start,
                        style: TextStyle(
                          fontSize: compact ? 27 : 42,
                          height: 1.1,
                          letterSpacing: -.6,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (info.isNotEmpty)
                      Text(
                        info,
                        style: TextStyle(
                          fontSize: 15,
                          color: colors.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    if (person.placeOfBirth?.isNotEmpty ?? false)
                      Text(
                        person.placeOfBirth!,
                        textAlign: compact ? TextAlign.center : TextAlign.start,
                        style: TextStyle(
                          color: colors.mutedForeground,
                          fontSize: 14,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _biography(String text) => LayoutBuilder(
    builder: (context, constraints) {
      final style = DefaultTextStyle.of(context).style.merge(
        TextStyle(
          color: Theme.of(context).colorScheme.foreground,
          fontSize: 15,
          height: 1.45,
        ),
      );
      final painter = TextPainter(
        text: TextSpan(text: text, style: style),
        maxLines: 5,
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
        ellipsis: '…',
      )..layout(maxWidth: constraints.maxWidth);
      final clipped = painter.didExceedMaxLines;
      painter.dispose();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            text,
            maxLines: _expanded ? null : 5,
            overflow: _expanded ? TextOverflow.visible : TextOverflow.ellipsis,
            style: style,
          ),
          if (clipped)
            PetalButton.ghost(
              onPressed: () => setState(() => _expanded = !_expanded),
              trailing: Icon(
                _expanded ? LucideIcons.chevronUp : LucideIcons.chevronDown,
                size: 15,
              ),
              child: Text(_expanded ? 'Show less' : 'Read more'),
            ),
        ],
      );
    },
  );

  Widget _grid(List<PersonCastCredit> credits) => SliverPadding(
    padding: const EdgeInsets.symmetric(horizontal: 20),
    sliver: SliverGrid.builder(
      gridDelegate: PosterGridDelegate(
        context,
        captions: true,
        fillWidth: true,
      ),
      itemCount: credits.length,
      itemBuilder: (context, index) {
        final credit = credits[index];
        return FilmographyCard(
          key: ValueKey((credit.mediaType, credit.id)),
          credit: credit,
        );
      },
    ),
  );

  @override
  Widget build(BuildContext context) {
    final compact = TvLayout.isCompact(context);
    return FutureBuilder<TmdbPerson>(
      key: ValueKey(widget.personId),
      future: _person,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done ||
            !snapshot.hasData) {
          return SafeArea(
            child: Center(
              child: snapshot.hasError
                  ? PetalStatus(
                      icon: LucideIcons.user,
                      title: 'Couldn’t load this person',
                      action: PetalButton.secondary(
                        onPressed: () => setState(
                          () => _person = TMDB.person(widget.personId),
                        ),
                        child: const Text('Try again'),
                      ),
                    )
                  : const PetalActivityIndicator(),
            ),
          );
        }
        final person = snapshot.data!;
        final unique = <(MediaType, int), PersonCastCredit>{};
        for (final credit in person.credits) {
          if (credit.id > 0)
            unique.putIfAbsent((credit.mediaType, credit.id), () => credit);
        }
        final credits = unique.values.toList()
          ..sort((a, b) => b.releaseDate.compareTo(a.releaseDate));
        final known = unique.values
            .where((c) => c.posterPath?.isNotEmpty == true)
            .toList();
        final filtered = credits
            .where((c) => _filter == null || c.mediaType == _filter)
            .toList();
        return CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: SafeArea(bottom: false, child: _hero(person, compact)),
            ),
            if (known.isNotEmpty && credits.length > 8) ...[
              SliverToBoxAdapter(child: _heading('Featured credits')),
              SliverToBoxAdapter(
                child: PosterCardShelf(
                  captions: true,
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  itemCount: known.length.clamp(0, 8).toInt(),
                  itemBuilder: (_, i) => FilmographyCard(credit: known[i]),
                ),
              ),
            ],
            if (person.biography?.trim().isNotEmpty ?? false) ...[
              SliverToBoxAdapter(child: _heading('About')),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: _biography(person.biography!.trim()),
                ),
              ),
            ],
            SliverToBoxAdapter(child: _heading('Filmography')),
            if (credits.any((credit) => credit.mediaType == MediaType.show) &&
                credits.any((credit) => credit.mediaType == MediaType.movie))
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
                  child: PetalFilters<MediaType?>(
                    options: const {
                      null: 'All',
                      MediaType.movie: 'Movies',
                      MediaType.show: 'TV Shows',
                    },
                    value: _filter,
                    onChanged: (type) => setState(() => _filter = type),
                  ),
                ),
              ),
            if (filtered.isEmpty)
              const SliverToBoxAdapter(
                child: PetalStatus(
                  icon: LucideIcons.film,
                  title: 'No credits available',
                ),
              )
            else
              _grid(filtered),
            SliverToBoxAdapter(
              child: SizedBox(
                height: 16 + (compact ? DockClearance.of(context) : 16),
              ),
            ),
          ],
        );
      },
    );
  }
}
