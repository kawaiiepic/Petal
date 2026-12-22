import 'package:flutter/gestures.dart' show kBackMouseButton;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

/// Native Cupertino routes handle edge swipes. Keep the same navigation stack
/// accessible to keyboards and mouse side buttons without adding chrome.
class NavigationShortcuts extends StatelessWidget {
  const NavigationShortcuts({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final router = GoRouter.of(context);
    void dismiss() {
      if (router.canPop()) router.pop();
    }

    return Listener(
      onPointerDown: (event) {
        if (event.buttons == kBackMouseButton) dismiss();
      },
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.escape): dismiss,
          const SingleActivator(LogicalKeyboardKey.arrowLeft, alt: true):
              dismiss,
          const SingleActivator(LogicalKeyboardKey.bracketLeft, meta: true):
              dismiss,
        },
        child: child,
      ),
    );
  }
}
