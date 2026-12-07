import 'package:flutter/widgets.dart';

/// The Home tab and its routed feed share this controller across the Navigator.
class HomeFeedScroll extends InheritedWidget {
  const HomeFeedScroll({
    super.key,
    required this.controller,
    required super.child,
  });

  final ScrollController controller;

  static ScrollController? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<HomeFeedScroll>()?.controller;

  @override
  bool updateShouldNotify(HomeFeedScroll oldWidget) =>
      controller != oldWidget.controller;
}
