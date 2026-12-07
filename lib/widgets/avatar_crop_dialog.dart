import 'dart:io';

import 'package:crop_your_image/crop_your_image.dart';
import 'package:petal/api/backend/backend_api.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

class AvatarCropDialog extends StatefulWidget {
  final File image;

  const AvatarCropDialog({super.key, required this.image});

  @override
  State<AvatarCropDialog> createState() => _AvatarCropDialogState();
}

class _AvatarCropDialogState extends State<AvatarCropDialog> {
  final CropController controller = CropController();

  late final _image = widget.image.readAsBytesSync();
  bool _saving = false;

  void _showError(String text) {
    if (!mounted) return;
    setState(() => _saving = false);
    showToast(context: context, builder: (_, _) => Text(text));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Crop Profile Picture'),
      content: SizedBox(
        width: 500,
        height: 500,
        child: Crop(
          image: _image,
          controller: controller,
          aspectRatio: 1,
          withCircleUi: true,
          onCropped: (result) async {
            switch (result) {
              case CropSuccess(:final croppedImage):
                try {
                  await BackendApi.uploadProfile(croppedImage);
                  if (mounted) closeOverlay(context);
                } catch (_) {
                  _showError('Could not save profile picture');
                }
              case CropFailure():
                _showError('Could not crop profile picture');
            }
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => closeOverlay(context),
          child: const Text('Cancel'),
        ),
        Button.primary(
          onPressed: _saving
              ? null
              : () {
                  setState(() => _saving = true);
                  controller.crop();
                },
          child: Text(_saving ? 'Saving…' : 'Crop'),
        ),
      ],
    );
  }
}
