import 'package:flutter/cupertino.dart' as ios;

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
  String? _error;

  void _showError(String message) {
    if (!mounted) return;
    setState(() {
      _saving = false;
      _error = message;
    });
  }

  @override
  Widget build(BuildContext context) {
    return ios.CupertinoAlertDialog(
      title: Text(_error ?? 'Crop Profile Picture'),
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
                  if (context.mounted) Navigator.pop(context);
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
        ios.CupertinoDialogAction(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ios.CupertinoDialogAction(
          isDefaultAction: true,
          onPressed: _saving
              ? null
              : () {
                  setState(() {
                    _saving = true;
                    _error = null;
                  });
                  controller.crop();
                },
          child: Text(_saving ? 'Saving…' : 'Crop'),
        ),
      ],
    );
  }
}
