import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/cupertino.dart' as ios;
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:petal/navigation/navigation_background.dart';
import 'package:petal/navigation/tv_layout.dart';
import 'package:petal/theme/app_theme.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';
import 'package:sizer/sizer.dart';

void main() {
  testWidgets('desktop page scaffolds keep the shell gradient continuous', (
    tester,
  ) async {
    const background = Key('background');
    Future<List<int>> sample({Widget? page}) async {
      await tester.pumpWidget(
        TvLayout(
          screenType: ScreenType.desktop,
          child: ShadcnApp(
            themeMode: ThemeMode.dark,
            darkTheme: ThemeData(colorScheme: AppTheme.desktopDarkScheme),
            home: RepaintBoundary(
              key: background,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  const NavigationBackground(child: SizedBox.expand()),
                  if (page != null)
                    Positioned.fill(
                      left: tvDesktopSidebarWidth,
                      child: DesktopPageInset(
                        left: tvDesktopSidebarWidth,
                        child: NavigationBackground(child: page),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(background),
      );
      return (await tester.runAsync(() async {
        final image = await boundary.toImage();
        try {
          final data = (await image.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          ))!;
          return [
            for (final (x, y) in [(207, 30), (300, 160), (450, 280)])
              data.getUint32((y * image.width + x) * 4, Endian.big),
          ];
        } finally {
          image.dispose();
        }
      }))!;
    }

    final shell = await sample();
    expect(shell.toSet().length, 3);
    expect(await sample(page: const Scaffold(child: SizedBox.expand())), shell);
    expect(
      await sample(
        page: const ios.CupertinoPageScaffold(child: SizedBox.expand()),
      ),
      shell,
    );
  });
}
