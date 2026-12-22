import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:petal/widgets/home/featured_title.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

void main() {
  for (final centered in [true, false]) {
    testWidgets(
      'long ${centered ? 'compact' : 'desktop'} titles fit without clipping',
      (tester) async {
        const title =
            'The Extraordinary Adventures of a Very Long Title With an Even Longer Subtitle';
        await tester.pumpWidget(
          ShadcnApp(
            home: Builder(
              builder: (context) {
                return MediaQuery(
                  data: MediaQuery.of(context)
                      .copyWith(textScaler: TextScaler.linear(1.4)),
                  child: Center(
                    child: SizedBox(
                      width: centered ? 236 : 480,
                      child: FeaturedTitle(
                        logo: '',
                        title: title,
                        centered: centered,
                        style: TextStyle(
                          fontSize: centered ? 38 : 76,
                          height: 1.04,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        );
        expect(find.text(title), findsOneWidget);
        await tester.pumpAndSettle();

        final paragraph = tester.renderObject<RenderParagraph>(
          find.text(title),
        );
        final lines = paragraph.getBoxesForSelection(
          TextSelection(baseOffset: 0, extentOffset: title.length),
        );
        expect(lines.length, greaterThan(2));
        expect(paragraph.didExceedMaxLines, isFalse);
        expect(
          paragraph.getBoxesForSelection(
            TextSelection(
              baseOffset: title.length - 1,
              extentOffset: title.length,
            ),
          ),
          isNotEmpty,
        );

        final slot = tester.getRect(find.byType(FeaturedTitle)).inflate(1);
        for (final line in lines) {
          expect(
            slot.contains(paragraph.localToGlobal(line.toRect().topLeft)),
            isTrue,
          );
          expect(
            slot.contains(paragraph.localToGlobal(line.toRect().bottomRight)),
            isTrue,
          );
        }
      },
    );
  }
}
