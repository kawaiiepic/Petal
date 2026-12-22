import 'package:petal/widgets/ios/petal_status.dart';
import 'package:petal/widgets/ios/ios_controls.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

class ConnectionErrorView extends StatelessWidget {
  final Object? error;
  final VoidCallback? onRetry;
  final String? title;
  final String? message;

  const ConnectionErrorView({
    super.key,
    this.error,
    this.onRetry,
    this.title,
    this.message,
  });

  String get _title => title ?? "Can't reach the network";

  String get _message {
    if (message != null) return message!;
    final raw = error?.toString() ?? '';
    if (raw.toLowerCase().contains('socket') ||
        raw.toLowerCase().contains('failed host') ||
        raw.toLowerCase().contains('connection') ||
        raw.toLowerCase().contains('timed out') ||
        raw.toLowerCase().contains('network')) {
      return 'Check your Wi-Fi or mobile connection and try again.';
    }
    return 'Something went wrong while loading. Check your connection and try again.';
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        primary: false,
        child: PetalStatus(
          icon: LucideIcons.wifiOff,
          title: _title,
          message: _message,
          action: onRetry == null
              ? null
              : PetalButton.primary(
                  onPressed: onRetry,
                  leading: const Icon(LucideIcons.refreshCw, size: 18),
                  child: const Text('Try again'),
                ),
        ),
      ),
    );
  }
}
