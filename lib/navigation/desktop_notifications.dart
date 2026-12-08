import 'package:petal/navigation/notifications_button.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

class DesktopNotifications extends StatelessWidget {
  const DesktopNotifications({super.key});

  @override
  Widget build(BuildContext context) =>
      const NotificationsButton(desktop: true);
}
