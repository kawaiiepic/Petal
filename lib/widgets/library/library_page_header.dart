import 'package:petal/navigation/tv_layout.dart';
import 'package:petal/navigation/compact_page_title.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

/// Shared title treatment for the Library and Add-ons screens.
class LibraryPageHeader extends StatelessWidget {
  const LibraryPageHeader({
    super.key,
    required this.title,
    required this.description,
    required this.icon,
    this.action,
  });

  final String title;
  final String description;
  final IconData icon;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final compact = TvLayout.isCompact(context);
    final colors = Theme.of(context).colorScheme;
    // The header stays pinned. Keep room for the list in landscape and
    // when accessibility text would fill most of a phone screen.
    final showDescription =
        !compact ||
        (MediaQuery.sizeOf(context).height >= 600 &&
            MediaQuery.textScalerOf(context).scale(15) <= 22);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        compact ? 20 : 24,
        compact ? 4 : 24,
        compact ? 14 : 24,
        14,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8,
        children: [
          if (compact)
            CompactPageTitle(title: title, action: action)
          else ...[
            Icon(icon, size: 24, color: colors.mutedForeground),
            Row(
              spacing: 8,
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      title,
                      style: const TextStyle(
                        fontSize: 42,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -1,
                        height: 1.1,
                      ),
                    ),
                  ),
                ),
                if (action != null) action!,
              ],
            ),
          ],
          if (showDescription)
            Text(
              description,
              style: TextStyle(
                fontSize: 15,
                height: 1.35,
                color: colors.mutedForeground,
              ),
            ),
        ],
      ),
    );
  }
}
