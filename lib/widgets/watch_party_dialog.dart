import 'package:petal/pages/friends_page.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:petal/api/watch_party.dart';
import 'package:petal/widgets/ios/petal_action_menu.dart';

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
  final action = await showPetalActionMenu<_PartyAction>(
    context,
    title: party.hosting ? 'Hosting a watch party' : 'Watching with the host',
    message: 'Invite code: $code',
    destructive: _PartyAction.leave,
    cancelLabel: 'Done',
    options: {
      if (party.hosting) _PartyAction.invite: 'Invite friends',
      _PartyAction.copy: 'Copy invite code',
      _PartyAction.leave: party.hosting ? 'End party' : 'Leave party',
    },
  );
  if (action == _PartyAction.copy) {
    await Clipboard.setData(ClipboardData(text: code));
  } else if (action == _PartyAction.leave && party.code == code) {
    party.leave();
  } else if (action == _PartyAction.invite && context.mounted && party.code == code) {
    await Navigator.of(context, rootNavigator: true).push(
      CupertinoPageRoute<void>(builder: (_) => FriendsPage(partyCode: code)),
    );
  }
}

enum _PartyAction { invite, copy, leave }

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
                      final destination = await WatchParty.destination(code);
                      if (!sheet.mounted ||
                          ModalRoute.of(sheet)?.isCurrent != true)
                        return;
                      Navigator.pop(sheet, destination);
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
