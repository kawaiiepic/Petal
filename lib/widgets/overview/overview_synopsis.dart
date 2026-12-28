import 'package:flutter/cupertino.dart' as ios;
import 'package:petal/widgets/focus_lift.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

/// A short synopsis over the title artwork. Text that does not fit opens in
/// full from the trailing "more".
class OverviewSynopsis extends StatelessWidget {
  const OverviewSynopsis({
    super.key,
    required this.title,
    required this.text,
    this.maxLines = 3,
    this.textAlign = TextAlign.start,
  });

  final String title;
  final String text;
  final int maxLines;
  final TextAlign textAlign;

  static const _style = TextStyle(
    color: Color(0xFFEBECEE),
    fontSize: 15,
    height: 1.4,
  );

  void _showAll(BuildContext context) {
    ios.showCupertinoDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (dialog) => ios.CupertinoAlertDialog(
        title: Text(title),
        content: Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
            text,
            textAlign: TextAlign.start,
            style: const TextStyle(fontSize: 15, height: 1.4),
          ),
        ),
        actions: [
          ios.CupertinoDialogAction(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('Done'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final painter = TextPainter(
        text: TextSpan(
          text: text,
          style: DefaultTextStyle.of(context).style.merge(_style),
        ),
        maxLines: maxLines,
        textScaler: MediaQuery.textScalerOf(context),
        textDirection: Directionality.of(context),
      )..layout(maxWidth: constraints.maxWidth);
      final overflows = painter.didExceedMaxLines;
      painter.dispose();
      final body = Text(
        text,
        maxLines: maxLines,
        overflow: TextOverflow.ellipsis,
        textAlign: textAlign,
        style: _style,
      );
      if (!overflows) return body;
      return Semantics(
        button: true,
        child: FocusLift(
          scale: 1,
          onTap: () => _showAll(context),
          builder: (context, lifted) => Column(
            crossAxisAlignment: textAlign == TextAlign.center
                ? CrossAxisAlignment.center
                : CrossAxisAlignment.start,
            children: [
              body,
              Text(
                'more',
                style: _style.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                  decoration: lifted ? TextDecoration.underline : null,
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}
