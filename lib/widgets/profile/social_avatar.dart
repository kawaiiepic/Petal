import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/cupertino.dart';
import 'package:petal/api/api.dart';

/// Shared identity across search, invitations, Friends, and public profiles.
class SocialAvatar extends StatelessWidget {
  const SocialAvatar({
    super.key,
    required this.name,
    this.avatar,
    this.size = 44,
    this.foreground,
  });

  final String name;
  final String? avatar;
  final double size;
  final Color? foreground;

  @override
  Widget build(BuildContext context) {
    final words = name.trim().split(RegExp(r'\s+'));
    final initials = name.trim().isEmpty
        ? '?'
        : [
            words.first.characters.first,
            if (words.length > 1) words.last.characters.first,
          ].join().toUpperCase();
    final accent = CupertinoTheme.of(context).primaryColor;
    final fallback = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            accent.withValues(alpha: .24),
            accent.withValues(alpha: .07),
          ],
        ),
      ),
      child: Center(
        child: Text(
          initials,
          textScaler: TextScaler.noScaling,
          style: TextStyle(
            color: foreground ?? accent,
            fontSize: size * .35,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
    final path = avatar;
    return ExcludeSemantics(
      child: ClipOval(
        child: SizedBox.square(
          dimension: size,
          child: path == null || path.isEmpty
              ? fallback
              : CachedNetworkImage(
                  imageUrl: path.startsWith('http')
                      ? path
                      : '${Api.ProfileUrl}/$path',
                  fit: BoxFit.cover,
                  placeholder: (_, _) => fallback,
                  errorWidget: (_, _, _) => fallback,
                ),
        ),
      ),
    );
  }
}
