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
        return Scaffold(
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Couldn’t check your session.'),
                const SizedBox(height: 16),
                PetalButton.primary(
                  onPressed: Api.restoreSession,
                  child: const Text('Retry'),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
