import 'dart:math';

import 'package:go_router/go_router.dart';
import 'package:petal/api/user_library.dart';
import 'package:petal/models/media_type.dart';
import 'package:petal/widgets/ios/ios_controls.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

class SurpriseWatchlistButton extends StatelessWidget {
  const SurpriseWatchlistButton({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: UserLibrary.watchlist,
      builder: (context, _, __) {
        final titles = UserLibrary.watchlistTitles();
        return PetalButton.secondary(
          leading: Icon(
            titles.isEmpty ? LucideIcons.search : LucideIcons.shuffle,
            size: 17,
          ),
          onPressed: titles.isEmpty
              ? () => context.go('/search')
              : () {
                  final pick = titles[Random().nextInt(titles.length)];
                  context.push(
                    pick.type == MediaType.show
                        ? '/series?tmdb=${pick.tmdbId}'
                        : '/movie?tmdb=${pick.tmdbId}',
                  );
                },
          child: Text(
            titles.isEmpty
                ? 'Find titles for your watchlist'
                : 'Pick from my watchlist',
            maxLines: MediaQuery.textScalerOf(context).scale(15) > 16 ? 4 : 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
          ),
        );
      },
    );
  }
}
