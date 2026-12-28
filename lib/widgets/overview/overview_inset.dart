import 'package:petal/navigation/navigation_background.dart';
import 'package:petal/navigation/tv_layout.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

/// Space the desktop sidebar covers on a full-bleed title page.
abstract final class OverviewInset {
  static double of(BuildContext context) =>
      !TvLayout.isCompact(context) && DesktopPageInset.maybeOf(context) == 0
      ? tvDesktopSidebarWidth
      : 0;
}
