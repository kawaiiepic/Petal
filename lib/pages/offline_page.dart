import 'package:petal/widgets/ios/petal_welcome.dart';
import 'package:petal/widgets/ios/petal_status.dart';
import 'package:petal/api/api.dart';
import 'package:petal/pages/splash_screen.dart';
import 'package:petal/widgets/ios/ios_controls.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

class OfflinePage extends StatelessWidget {
  const OfflinePage({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: Api.restoreFailed,
      builder: (context, failed, _) {
        if (!failed) return const SplashScreen();
        return PetalWelcome(
          child: SingleChildScrollView(
            child: PetalStatus(
              icon: LucideIcons.wifiOff,
              title: 'Couldn’t connect to Petal',
              message: 'Check your internet connection, then retry to finish signing in.',
              action: PetalButton.primary(
                leading: const Icon(LucideIcons.refreshCw, size: 18),
                onPressed: Api.restoreSession,
                child: const Text('Retry'),
              ),
            ),
          ),
        );
      },
    );
  }
}
