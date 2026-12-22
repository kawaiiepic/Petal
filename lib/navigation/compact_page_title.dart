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
      Expanded(child: CompactHeading(title, color: color)),
      if (action != null) action!,
      NotificationsButton(color: color),
      UserProfile(avatarOnly: true, iconColor: color),
    ],
  );
}

/// Keep the page name on one line beside its controls. Limit display type
/// independently from body text so the header leaves space for the list.
class CompactHeading extends StatelessWidget {
  const CompactHeading(this.title, {super.key, this.color});
  final String title;
  final Color? color;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Align(
      alignment: AlignmentDirectional.centerStart,
      heightFactor: 1,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          title,
          textScaler: MediaQuery.textScalerOf(context)
              .clamp(maxScaleFactor: 1.5),
          maxLines: 1,
          style: TextStyle(
            color: color,
            fontSize: MediaQuery.sizeOf(context).width < 360 ? 29 : 34,
            fontWeight: FontWeight.w800,
            letterSpacing: -.9,
          ),
        ),
      ),
    ),
  );
}
