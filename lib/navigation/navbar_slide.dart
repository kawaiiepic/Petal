import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';
import 'package:petal/navigation/navigation_background.dart';
import 'package:petal/navigation/tv_layout.dart';

enum NavbarSlide {
  none(0),
  fromLeft(-1),
  fromRight(1);

  const NavbarSlide(this.direction);
  final double direction;

  Page<void> page(
    GoRouterState state,
    Widget child, {
    bool animateBack = false,
  }) => CustomTransitionPage<void>(
    key: state.pageKey,
    transitionDuration: this == none
        ? Duration.zero
        : const Duration(milliseconds: 240),
    reverseTransitionDuration: animateBack
        ? const Duration(milliseconds: 240)
        : Duration.zero,
    child: NavigationBackground(child: child),
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      if (this == none || MediaQuery.disableAnimationsOf(context)) return child;
      final offset = TvLayout.isCompact(context)
          ? Offset(direction, 0)
          : Offset(0, direction);
      return ClipRect(
        child: SlideTransition(
          position: animation.drive(
            Tween(
              begin: offset,
              end: Offset.zero,
            ).chain(CurveTween(curve: Curves.easeOutCubic)),
          ),
          child: child,
        ),
      );
    },
  );
}
