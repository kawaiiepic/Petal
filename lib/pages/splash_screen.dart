import 'dart:async';

import 'package:flutter_svg/svg.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, this.status = 'Connecting to Petal…'});

  final String status;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _opacity;
  late final Timer _slowStart;
  bool _showStatus = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    );
    _opacity = Tween<double>(
      begin: 1,
      end: .65,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeInOut));
    _slowStart = Timer(const Duration(seconds: 3), () {
      setState(() => _showStatus = true);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = 0;
    } else if (!_controller.isAnimating) {
      _controller.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _slowStart.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    // Keep the mark on the same center as LaunchScreen.storyboard, including
    // on devices where the top and bottom safe areas differ.
    return ColoredBox(
      color: colors.background,
      child: Stack(
        alignment: Alignment.center,
        fit: StackFit.expand,
        children: [
          Center(
            child: FadeTransition(
              opacity: _opacity,
              child: SvgPicture.asset(
                'assets/images/logo-clean.svg',
                width: 67,
                height: 84,
                semanticsLabel: 'Loading Petal',
              ),
            ),
          ),
          if (_showStatus)
            Positioned.fill(
              top: MediaQuery.sizeOf(context).height / 2 + 60,
              child: SafeArea(
                top: false,
                minimum: const EdgeInsets.symmetric(horizontal: 20),
                child: SingleChildScrollView(
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      widget.status,
                      textAlign: TextAlign.center,
                      style: TextStyle(color: colors.mutedForeground),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
