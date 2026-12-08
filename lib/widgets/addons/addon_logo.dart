import 'package:petal/widgets/ios/ios_controls.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

class AddonLogo extends StatelessWidget {
  final String? logo;
  final bool _petal;

  const AddonLogo({super.key, this.logo}) : _petal = false;
  const AddonLogo.petal({super.key}) : logo = null, _petal = true;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 40,
      height: 40,
      child: _petal
          ? Padding(
              padding: const EdgeInsets.all(6),
              child: SvgPicture.asset(
                'assets/images/logo-clean.svg',
                excludeFromSemantics: true,
              ),
            )
          : CachedNetworkImage(
              imageUrl: logo ?? '',
              imageBuilder: (context, imageProvider) => Avatar(
                initials: 'A',
                provider: imageProvider,
                backgroundColor: Colors.transparent,
              ),
              progressIndicatorBuilder: (context, url, downloadProgress) =>
                  PetalActivityIndicator(value: downloadProgress.progress),
              errorWidget: (context, url, error) => Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(24),
                  color: Colors.gray,
                ),
                child: const Icon(LucideIcons.puzzle),
              ),
            ),
    );
  }
}
