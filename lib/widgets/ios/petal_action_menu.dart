import 'package:flutter/cupertino.dart' as ios;
import 'package:flutter/foundation.dart' show TargetPlatform;
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart' as sh;

bool usesTouchMenus(ios.BuildContext context) =>
    switch (sh.Theme.of(context).platform) {
      TargetPlatform.iOS ||
      TargetPlatform.android ||
      TargetPlatform.fuchsia => true,
      _ => false,
    };

/// Shows a desktop menu anchored to the trigger, or a mobile action sheet.
Future<T?> showPetalActionMenu<T extends Object>(
  ios.BuildContext context, {
  required String title,
  required Map<T, String> options,
  T? selected,
  T? destructive,
  String? message,
  String cancelLabel = 'Cancel',
}) {
  if (!usesTouchMenus(context)) {
    return sh
        .showDropdown<T?>(
          context: context,
          anchorAlignment: ios.Alignment.bottomLeft,
          alignment: ios.Alignment.topLeft,
          consumeOutsideTaps: true,
          follow: false,
          builder: (context) => sh.DropdownMenu(
            children: [
              if (message != null) ...[
                sh.MenuLabel(child: ios.Text(message)),
                const sh.MenuDivider(),
              ],
              for (final entry in options.entries)
                sh.MenuButton(
                  leading: entry.key == selected
                      ? const ios.Icon(sh.LucideIcons.check, size: 14)
                      : null,
                  autoClose: false,
                  onPressed: (context) => sh.closeOverlay(context, entry.key),
                  child: ios.Text(
                    entry.value,
                    style: entry.key == destructive
                        ? ios.TextStyle(
                            color: sh.Theme.of(context).brightness == ios.Brightness.dark
                                ? const ios.Color(0xFFFF969E)
                                : const ios.Color(0xFFAB1528),
                          )
                        : null,
                  ),
                ),
            ],
          ),
        )
        .future;
  }
  return ios.showCupertinoModalPopup<T>(
    context: context,
    semanticsDismissible: true,
    builder: (sheet) => ios.CupertinoActionSheet(
      title: ios.Text(title),
      message: message == null ? null : ios.Text(message),
      actions: [
        for (final entry in options.entries)
          ios.CupertinoActionSheetAction(
            isDefaultAction: entry.key == selected,
            isDestructiveAction: entry.key == destructive,
            onPressed: () => ios.Navigator.pop(sheet, entry.key),
            child: ios.Text(entry.value),
          ),
      ],
      cancelButton: ios.CupertinoActionSheetAction(
        onPressed: () => ios.Navigator.pop(sheet),
        child: ios.Text(cancelLabel),
      ),
    ),
  );
}
