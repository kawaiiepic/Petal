import 'package:petal/navigation/notifications_button.dart';
import 'package:petal/navigation/user_profile.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

/// Shared title and account controls for primary screens on compact layouts.
class CompactPageTitle extends StatelessWidget {
  const CompactPageTitle({
    super.key,
    required this.title,
    this.color,
    this.action,
  });

  final String title;
  final Color? color;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Row(
    spacing: 8,
    children: [
      Expanded(
        child: Semantics(
          header: true,
          child: Text(
            title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: color,
              fontSize: MediaQuery.sizeOf(context).width < 360 ? 29 : 34,
              fontWeight: FontWeight.w800,
              letterSpacing: -.9,
            ),
          ),
        ),
      ),
      if (action != null) action!,
      NotificationsButton(color: color),
      const UserProfile(avatarOnly: true),
    ],
  );
}
