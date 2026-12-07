import 'package:petal/widgets/ios/ios_controls.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

/// An inset, theme-aware surface shared by Home and library screens.
class LibraryPanel extends StatelessWidget {
  const LibraryPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => PetalCard(padding: padding, child: child);
}
