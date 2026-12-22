import 'package:flutter/cupertino.dart';
import 'package:petal/api/collection_metadata.dart';
import 'package:petal/api/watch_party.dart';
import 'package:petal/models/media_type.dart';
import 'package:petal/models/tmdb/tmdb_movie.dart';
import 'package:petal/models/tmdb/tmdb_show.dart';

/// Read the room without joining it. The parent keys this by invitation so
/// refreshing the friends list doesn't repeat requests for an unchanged room.
class PartyInvitationTitle extends StatefulWidget {
  const PartyInvitationTitle({required super.key, required this.code});
  final String code;

  @override
  State<PartyInvitationTitle> createState() => _PartyInvitationTitleState();
}

class _PartyInvitationTitleState extends State<PartyInvitationTitle> {
  late final Future<String?> _preview = _load();

  Future<String?> _load() async {
    if (!RegExp(r'^[0-9A-Fa-f]{12}$').hasMatch(widget.code)) return null;
    final room = await WatchParty.read(widget.code);
    final id = int.tryParse('${room['media']}');
    if (!mounted || id == null || id <= 0) return null;
    final season = room['season'], episode = room['episode'];
    final show = season != null && episode != null;
    final data = await CollectionMetadata.get(
      id,
      show ? MediaType.show : MediaType.movie,
    );
    final title = switch (data) {
      TmdbMovie movie => movie.title.trim(),
      TmdbShow series => series.name.trim(),
      _ => '',
    };
    if (title.isEmpty) return null;
    return show ? '$title · S$season E$episode' : title;
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<String?>(
    future: _preview,
    builder: (context, result) => Text(
      result.data ?? 'Invited you to a watch party',
      style: TextStyle(
        fontSize: 14,
        color: CupertinoDynamicColor.resolve(
          CupertinoColors.secondaryLabel,
          context,
        ),
      ),
    ),
  );
}
