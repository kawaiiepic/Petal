import 'package:petal/widgets/home/surprise_watchlist_button.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

class HomeQuickActions extends StatelessWidget {
  const HomeQuickActions({super.key, required this.showSurprise});

  final bool showSurprise;

  @override
  Widget build(BuildContext context) {
    if (!showSurprise) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360, minHeight: 48),
          child: const SizedBox(
            width: double.infinity,
            child: SurpriseWatchlistButton(),
          ),
        ),
      ),
    );
  }
}
