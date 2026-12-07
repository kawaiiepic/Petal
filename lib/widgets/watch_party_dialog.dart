import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:petal/api/watch_party.dart';

Future<void> showPartyControls(BuildContext context, WatchParty party) async {
  if (party.code == null) {
    final create = await showCupertinoDialog<bool>(
      context: context,
      builder: (sheet) => CupertinoAlertDialog(
        title: const Text('Start a watch party?'),
        content: const Text(
          'Invite friends to follow your playback of this title. Keep the player open while you host.',
        ),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(sheet),
            child: const Text('Cancel'),
          ),
          CupertinoDialogAction(
            isDefaultAction: true,
            onPressed: () => Navigator.pop(sheet, true),
            child: const Text('Start party'),
          ),
        ],
      ),
    );
    if (!context.mounted || create != true) return;
    await party.create();
  }
  final code = party.code;
  if (!context.mounted || code == null) return;
  await showCupertinoModalPopup<void>(
    context: context,
    builder: (sheet) => CupertinoActionSheet(
      title: Text(
        party.hosting ? 'Hosting a watch party' : 'Watching with the host',
      ),
      message: Text('Invite code: $code'),
      actions: [
        CupertinoActionSheetAction(
          onPressed: () {
            Clipboard.setData(ClipboardData(text: code));
            Navigator.pop(sheet);
          },
          child: const Text('Copy invite code'),
        ),
        CupertinoActionSheetAction(
          isDestructiveAction: true,
          onPressed: () {
            party.leave();
            Navigator.pop(sheet);
          },
          child: Text(party.hosting ? 'End party' : 'Leave party'),
        ),
      ],
      cancelButton: CupertinoActionSheetAction(
        onPressed: () => Navigator.pop(sheet),
        child: const Text('Done'),
      ),
    ),
  );
}

Future<void> joinWatchParty(BuildContext context) async {
  var code = '';
  var busy = false;
  String? error;
  final route = await showCupertinoDialog<Uri>(
    context: context,
    builder: (sheet) => StatefulBuilder(
      builder: (_, update) => CupertinoAlertDialog(
        title: const Text('Join a watch party'),
        content: Column(
          children: [
            const SizedBox(height: 12),
            CupertinoTextField(
              autofocus: true,
              enabled: !busy,
              placeholder: 'Invite code',
              autocorrect: false,
              textCapitalization: TextCapitalization.characters,
              onChanged: (v) => update(() {
                code = v.trim().toUpperCase();
                error = null;
              }),
            ),
            if (error != null) Text(error!),
          ],
        ),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(sheet),
            child: const Text('Cancel'),
          ),
          CupertinoDialogAction(
            onPressed: busy || !RegExp(r'^[0-9A-F]{12}$').hasMatch(code)
                ? null
                : () async {
                    update(() => busy = true);
                    try {
                      final data = await WatchParty.read(code);
                      if (!sheet.mounted ||
                          ModalRoute.of(sheet)?.isCurrent != true)
                        return;
                      Navigator.pop(
                        sheet,
                        Uri(
                          path: '/player',
                          queryParameters: {
                            'party': code,
                            'media': '${data['media']}',
                            if (data['season'] != null)
                              's': '${data['season']}',
                            if (data['episode'] != null)
                              'e': '${data['episode']}',
                          },
                        ),
                      );
                    } catch (_) {
                      if (sheet.mounted)
                        update(() {
                          busy = false;
                          error = 'Could not join. Check the code and your connection.';
                        });
                    }
                  },
            child: Text(busy ? 'Joining…' : 'Join'),
          ),
        ],
      ),
    ),
  );
  if (context.mounted && route != null) context.push(route.toString());
}
