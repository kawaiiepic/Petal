import 'package:petal/widgets/media/media_shelf.dart';
import 'package:petal/widgets/section_heading.dart';
import 'package:petal/widgets/media/poster_card_shelf.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';
import 'package:sizer/sizer.dart';

class HomeSection extends StatelessWidget {
  const HomeSection({
    super.key,
    required this.title,
    required this.child,
    this.trailing,
    this.padding,
    this.editorial = false,
    this.onOpen,
  });

  HomeSection.posters({
    Key? key,
    required String title,
    required int itemCount,
    required IndexedWidgetBuilder itemBuilder,
    VoidCallback? onOpen,
  }) : this(
         key: key,
         title: title,
         onOpen: onOpen,
         child: PosterCardShelf(itemCount: itemCount, itemBuilder: itemBuilder),
       );

  HomeSection.landscape({
    Key? key,
    required String title,
    required int itemCount,
    required IndexedWidgetBuilder itemBuilder,
    VoidCallback? onOpen,
  }) : this(
         key: key,
         title: title,
         onOpen: onOpen,
         child: MediaShelf(
           orientation: Orientation.landscape,
           itemCount: itemCount,
           itemBuilder: itemBuilder,
         ),
       );

  final String title;
  final Widget child;
  final Widget? trailing;
  final EdgeInsetsGeometry? padding;
  final bool editorial;

  /// Opens the full list. Headings without one stay plain text.
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 600;
    final style = TextStyle(
      fontSize: editorial
          ? 21
          : Device.screenType == ScreenType.desktop
          ? 12.sp
          : 16.sp,
      fontWeight: FontWeight.w700,
    );
    return Padding(
      padding:
          padding ??
          (editorial
              ? const EdgeInsets.only(top: 8, bottom: 18)
              : EdgeInsets.symmetric(
                  horizontal: compact ? 12 : 16,
                  vertical: compact ? 4 : 0,
                )),
      child: Column(
        spacing: compact ? 4 : 0,
        children: [
          Padding(
            padding: EdgeInsets.symmetric(
              horizontal: editorial ? 20 : 8,
              vertical: editorial ? 10 : 6,
            ),
            child: Row(
              spacing: 8,
              children: [
                Expanded(
                  child: onOpen == null
                      ? Semantics(
                          header: true,
                          child: Text(title, style: style),
                        )
                      : SectionHeading(
                          title: title, style: style, onOpen: onOpen!),
                ),
                if (trailing != null) trailing!,
              ],
            ),
          ),
          child,
        ],
      ),
    );
  }
}
