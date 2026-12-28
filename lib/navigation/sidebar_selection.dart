import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

/// The translucent row fill behind the current sidebar destination.
BoxDecoration sidebarSelection(
  BuildContext context, {
  required bool selected,
  bool highlighted = false,
}) => BoxDecoration(
  color: Theme.of(context).colorScheme.foreground.withValues(
    alpha: selected ? (highlighted ? .2 : .15) : (highlighted ? .08 : 0),
  ),
  borderRadius: BorderRadius.circular(9),
);
