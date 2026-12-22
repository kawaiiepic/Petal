import 'package:cached_network_image/cached_network_image.dart';
import 'package:go_router/go_router.dart';
import 'package:petal/api/download_manager.dart';
import 'package:petal/api/external_player.dart';
import 'package:petal/models/episode.dart';
import 'package:petal/models/stream_item.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';
import 'package:petal/widgets/ios/ios_controls.dart';

class StreamTile extends StatelessWidget {
  final StreamItem stream;
  final int tmdbId;
  final Episode? episode;
  final bool download;
  final String title;
  final String? mediaTitle;
  final String? episodeTitle;

  const StreamTile({
    super.key,
    required this.stream,
    required this.tmdbId,
    this.episode,
    this.download = false,
    this.title = '',
    this.mediaTitle,
    this.episodeTitle,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final logo = stream.addon.manifest?['logo'];
    final name = stream.name.trim().isEmpty
        ? stream.providerName
        : stream.name.trim();
    final lines = stream.title
        .split('\n')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty && s != name)
        .toList();
    final file =
        lines.isNotEmpty &&
            RegExp(
              r'\.(mp4|mkv|mov|avi|webm|m4v)$',
              caseSensitive: false,
            ).hasMatch(lines.first)
        ? lines.removeAt(0)
        : null;
    final action = download
        ? 'Download'
        : stream.external
        ? 'Open externally'
        : 'Play';
    return PetalButton.card(
      trailing: Icon(
        download
            ? LucideIcons.download
            : stream.external
            ? LucideIcons.externalLink
            : LucideIcons.play,
        semanticLabel: action,
        size: 20,
        color: colors.primary,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 5,
        children: [
          Row(
            children: [
              if (logo is String && logo.isNotEmpty)
                CachedNetworkImage(
                  imageUrl: logo,
                  width: 22,
                  height: 22,
                  fit: BoxFit.contain,
                  imageBuilder: (_, provider) => Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: Image(image: provider),
                  ),
                  errorWidget: (_, _, _) => const SizedBox.shrink(),
                ),
              Expanded(
                child: Text(
                  name,
                  style: TextStyle(
                    color: colors.foreground,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          if (lines.isNotEmpty)
            Text(
              lines.join('\n'),
              style: TextStyle(
                color: colors.mutedForeground,
                fontSize: 14,
                height: 1.35,
              ),
            ),
          if (file != null)
            Text(
              file.replaceAll('.', '.\u200b'),
              semanticsLabel: file,
              style: TextStyle(
                color: colors.mutedForeground,
                fontSize: 13,
                height: 1.3,
              ),
            ),
        ],
      ),
      onPressed: () async {
        if (download) {
          try {
            await DownloadManager.enqueueStream(
              stream: stream,
              tmdbId: tmdbId,
              title: title.isEmpty ? stream.title : title,
              season: episode?.seasonNumber,
              episode: episode?.episodeNumber,
              mediaTitle: mediaTitle,
              episodeTitle: episodeTitle,
            );
            if (context.mounted) {
              final router = GoRouter.of(context);
              if (router.canPop()) router.pop();
              // Downloads belongs to the browsing shell. Avoid pushing a second shell
              // over a root-level episode or source dialog.
              router.go('/downloads');
            }
          } catch (_) {
            if (context.mounted) {
              showToast(
                context: context,
                builder: (context, overlay) =>
                    const Text('This source cannot be saved on device.'),
              );
            }
          }
          return;
        }
        if (await ExternalPlayer.openTracked(
          stream: stream,
          mediaId: tmdbId,
          episode: episode,
          label: mediaTitle == null
              ? title
              : '$mediaTitle${episodeTitle == null ? '' : ' — $episodeTitle'}',
        ))
          return;
        if (!context.mounted) return;
        if (stream.external) {
          showToast(
            context: context,
            builder: (context, overlay) =>
                const Text('Couldn’t open this link. Try another source.'),
          );
          return;
        }
        if (episode != null) {
          context.pushReplacement(
            '/player?media=$tmdbId&s=${episode?.seasonNumber}&e=${episode?.episodeNumber}',
            extra: stream,
          );
        } else {
          context.pushReplacement('/player?media=$tmdbId', extra: stream);
        }
      },
    );
  }
}
