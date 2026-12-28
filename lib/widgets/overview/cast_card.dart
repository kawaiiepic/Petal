import 'package:petal/widgets/focus_lift.dart';
import 'package:petal/widgets/media/media_artwork.dart';
import 'package:go_router/go_router.dart';
import 'package:petal/models/tmdb/cast_member.dart';
import 'package:petal/widgets/overview/cast_fallback_avatar.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

class CastCard extends StatelessWidget {
  final CastMember? member;
  final IconData fallbackIcon;

  static const width = 104.0;
  static const portrait = 96.0;

  const CastCard({
    super.key,
    required this.member,
    this.fallbackIcon = BootstrapIcons.personFill,
  });

  @override
  Widget build(BuildContext context) {
    return FocusLift(
      onTap: member == null ? null : () => context.push('/person/${member!.id}'),
      scale: 1.08,
      builder: (context, lifted) => SizedBox(
        width: width,
        child: Column(
          children: [
            ClipOval(
              child: member != null && member!.profilePath != null
                  ? SizedBox(
                      width: portrait,
                      height: portrait,
                      child: MediaArtwork(
                        imageUrl:
                            'https://image.tmdb.org/t/p/w185${member!.profilePath}',
                      ),
                    )
                  : CastFallbackAvatar(icon: fallbackIcon),
            ),
            const SizedBox(height: 8),
            Text(
              member?.name ?? '',
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
            if (member?.character != null)
              Text(
                member!.character!,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  color: Theme.of(context).colorScheme.mutedForeground,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
