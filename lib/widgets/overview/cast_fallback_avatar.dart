import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

class CastFallbackAvatar extends StatelessWidget {
  final IconData icon;

  const CastFallbackAvatar({super.key, required this.icon});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 72,
      height: 72,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.foreground.withValues(alpha: .1),
        shape: BoxShape.circle,
      ),
      child: Icon(icon, color: Theme.of(context).colorScheme.mutedForeground),
    );
  }
}
