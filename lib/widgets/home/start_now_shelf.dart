import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/api/backend/backend_cache.dart';
import 'package:petal/api/user_library.dart';
import 'package:petal/models/media_type.dart';
import 'package:petal/widgets/home/watchlist_landscape_card.dart';
import 'package:petal/widgets/home_section.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

class StartNowShelf extends StatefulWidget {
  const StartNowShelf({super.key});

  @override
  State<StartNowShelf> createState() => _StartNowShelfState();
}

class _StartNowShelfState extends State<StartNowShelf> {
  @override
  void initState() {
    super.initState();
    if (BackendApi.authState.selectedProfile != null) {
      BackendCache.fetchContinueWatching();
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: UserLibrary.openWatchlistChanges,
      builder: (context, _) {
        final items = UserLibrary.openWatchlist()
            .where((t) => t.type == MediaType.show)
            .take(12)
            .toList();
        if (items.isEmpty) return const SizedBox.shrink();
        return HomeSection.landscape(
          title: 'Start now',
          itemCount: items.length,
          itemBuilder: (context, index) =>
              WatchlistLandscapeCard(item: items[index]),
        );
      },
    );
  }
}
