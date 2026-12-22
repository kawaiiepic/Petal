import 'package:flutter/cupertino.dart';

/// A deferred GoRouter exit leaves the native edge gesture at its release
/// position. Return the editor to rest while the user decides whether to leave.
class EditableCupertinoPage extends CupertinoPage<void> {
  const EditableCupertinoPage({required super.key, required super.child});

  @override
  Route<void> createRoute(BuildContext context) => _EditorRoute(this);

  static void restore(BuildContext context) {
    final route = ModalRoute.of(context);
    if (route is _EditorRoute) route.restore();
  }
}

class _EditorRoute extends CupertinoPageRoute<void> {
  _EditorRoute(EditableCupertinoPage page)
    : super(settings: page, builder: (_) => page.child);

  @override
  Widget buildContent(BuildContext context) =>
      (settings as EditableCupertinoPage).child;

  void restore() {
    final animation = controller;
    if (animation == null || animation.isCompleted) return;
    animation.animateTo(
      1,
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
    );
  }
}
