import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:petal/navigation/tv_layout.dart';
import 'package:petal/widgets/media/media_shelf.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

class PosterCardShelf extends StatelessWidget {
  const PosterCardShelf({
    super.key,
    required this.itemCount,
    required this.itemBuilder,
    this.captions = false,
    this.padding,
  });
  final bool captions;
  final EdgeInsets? padding;
  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;

  // Build roughly one poster row plus captions ahead of the viewport.
  static const prefetch = ScrollCacheExtent.pixels(320);

  static Size posterSize(BuildContext context) {
    final width = TvLayout.isCompact(context)
        ? (MediaQuery.sizeOf(context).width * .255)
              .clamp(80.0, 138.0)
              .toDouble()
        : 126.0;
    return Size(width, width * 1.5);
  }

  static double captionHeight(BuildContext context) =>
      MediaQuery.textScalerOf(context).scale(40) + 8;

  @override
  Widget build(BuildContext context) {
    final size = posterSize(context);
    return MediaShelf(
      cardWidth: size.width,
      cardHeight: size.height + (captions ? captionHeight(context) : 0),
      padding: padding,
      spacing: TvLayout.isCompact(context) ? 12 : 16,
      itemCount: itemCount,
      itemBuilder: itemBuilder,
    );
  }
}

class PosterGridDelegate extends SliverGridDelegate {
  PosterGridDelegate(
    BuildContext context, {
    bool captions = false,
    this.fillWidth = false,
  }) : size = PosterCardShelf.posterSize(context),
       caption = captions ? PosterCardShelf.captionHeight(context) : 0;
  final Size size;
  final bool fillWidth;
  final double caption;

  static const gap = 12.0;

  int columnsFor(double extent) =>
      math.max(1, ((extent + gap) / (size.width + gap)).floor());

  @override
  SliverGridLayout getLayout(SliverConstraints constraints) {
    final extent = constraints.crossAxisExtent;
    final columns = columnsFor(extent);
    final width = fillWidth
        ? (extent - (columns - 1) * gap) / columns
        : math.min(extent, size.width);
    final height = width * 1.5 + caption;
    return SliverGridRegularTileLayout(
      crossAxisCount: columns,
      mainAxisStride: height + gap,
      crossAxisStride: width + gap,
      childMainAxisExtent: height,
      childCrossAxisExtent: width,
      reverseCrossAxis: axisDirectionIsReversed(constraints.crossAxisDirection),
    );
  }

  @override
  bool shouldRelayout(PosterGridDelegate oldDelegate) =>
      fillWidth != oldDelegate.fillWidth ||
      size != oldDelegate.size ||
      caption != oldDelegate.caption;
}
