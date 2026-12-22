import 'dart:typed_data';

import 'package:crop_your_image/crop_your_image.dart';
import 'package:flutter/cupertino.dart' as ios;
import 'package:petal/api/backend/backend_api.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

class AvatarCropDialog extends StatefulWidget {
  final Uint8List image;
  final String? owner;

  const AvatarCropDialog({super.key, required this.image, required this.owner});

  @override
  State<AvatarCropDialog> createState() => _AvatarCropDialogState();
}

class _AvatarCropDialogState extends State<AvatarCropDialog> {
  final CropController controller = CropController();

  bool _ready = false;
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
      title: Text(_error ?? 'Adjust photo'),
      content: Padding(
        padding: const EdgeInsets.only(top: 12),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: SizedBox(
            width: 240,
            height: 240,
            child: Crop(
              image: widget.image,
              onStatusChanged: (status) {
                if (mounted && status == CropStatus.ready && !_ready)
                  setState(() => _ready = true);
              },
              controller: controller,
              aspectRatio: 1,
              withCircleUi: true,
              onCropped: (result) async {
                switch (result) {
                  case CropSuccess(:final croppedImage):
                    try {
                      if (!mounted) return;
                      if (widget.owner != BackendApi.profileCacheKey) {
                        _showError('Profile changed. Choose the photo again.');
                        return;
                      }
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
        ),
      ),
      actions: [
        ios.CupertinoDialogAction(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ios.CupertinoDialogAction(
          isDefaultAction: true,
          onPressed: _saving || !_ready
              ? null
              : () {
                  setState(() {
                    _saving = true;
                    _error = null;
                  });
                  controller.crop();
                },
          child: Text(_saving ? 'Saving…' : 'Save'),
        ),
      ],
    );
  }
}
