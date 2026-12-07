import 'package:petal/widgets/media/poster_card_shelf.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

class PosterFallback extends StatelessWidget {
  const PosterFallback({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: PosterCardShelf.posterSize(context).width,
      height: PosterCardShelf.posterSize(context).height,
      color: Colors.white.withValues(alpha: 0.12),
      child: Icon(
        LucideIcons.ticket,
        color: Colors.white.withValues(alpha: 0.38),
      ),
    );
  }
}
