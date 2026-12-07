import 'package:flutter/cupertino.dart' as ios;

import 'dart:io';
import 'dart:typed_data';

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

  Uint8List? croppedImage;

  @override
  Widget build(BuildContext context) {
    return ios.CupertinoAlertDialog(
      title: const Text('Crop Profile Picture'),
      content: SizedBox(
        width: 500,
        height: 500,
        child: Crop(
          image: widget.image.readAsBytesSync(),
          controller: controller,
          aspectRatio: 1,
          withCircleUi: true,
          onCropped: (result) {
            switch (result) {
              case CropSuccess(:final croppedImage):
                BackendApi.uploadProfile(croppedImage);
                BackendApi.fetchSelectedProfile();
                Navigator.pop(context);

              // do something with cropped image data
              case CropFailure():
              // do something with error
            }
          },
        ),
      ),
      actions: [
        ios.CupertinoDialogAction(
          onPressed: () {
            Navigator.pop(context);
          },
          child: const Text('Cancel'),
        ),

        ios.CupertinoDialogAction(
          isDefaultAction: true,
          onPressed: () {
            controller.crop();
          },
          child: const Text('Crop'),
        ),
      ],
    );
  }
}
