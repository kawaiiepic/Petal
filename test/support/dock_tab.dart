import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as glass;
import 'package:petal/navigation/ios_navigation_dock.dart';

/// A destination in the phone dock. Search is a separate, unlabelled button.
Finder dockTab(String label) => find
    .descendant(
      of: find.byType(IosNavigationDock),
      matching: label == 'Search'
          ? find.byWidgetPredicate(
              (w) => w is glass.GlassButton && w.label == label,
            )
          : find.text(label),
    )
    .hitTestable();
