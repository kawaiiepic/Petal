import 'package:petal/widgets/focus_lift.dart';
import 'package:petal/widgets/ios/ios_context_menu.dart';
import 'package:petal/widgets/media/artwork_frame.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

/// Artwork that lifts out of its shelf while hovered or focused.
class HoverableItem extends StatelessWidget {
  final Widget? image;
  final Widget? extraWidget;
  final VoidCallback? onTap;
  final List<MenuItem>? contextItems;
  final Orientation orientation;

  const HoverableItem({
    super.key,
    required this.image,
    this.onTap,
    this.contextItems,
    this.orientation = Orientation.portrait,
    this.extraWidget,
  });

  /// Shelves keep this much space around a card so its lift is not clipped.
  static const liftRoom = 14.0;

  @override
  Widget build(BuildContext context) {
    final card = FocusLift(
      onTap: onTap,
      builder: (context, lifted) => AspectRatio(
        aspectRatio: orientation == Orientation.portrait ? 3 / 4 : 16 / 9,
        child: AnimatedContainer(
          duration: FocusLift.durationOf(context),
          curve: Curves.easeOutCubic,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: lifted ? .45 : 0),
                blurRadius: lifted ? 14 : 0,
                offset: Offset(0, lifted ? 6 : 0),
              ),
            ],
          ),
          child: ArtworkFrame(
            highlighted: lifted,
            child: Stack(
              fit: StackFit.expand,
              children: [?image, ?extraWidget],
            ),
          ),
        ),
      ),
    );
    if (contextItems == null || contextItems!.isEmpty) return card;
    return PetalContextMenu(items: contextItems!, child: card);
  }
}
