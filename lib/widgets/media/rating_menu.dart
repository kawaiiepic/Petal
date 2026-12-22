import 'package:flutter/widgets.dart';
import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/api/user_library.dart';
import 'package:petal/models/library/title_rating.dart';
import 'package:petal/models/media_type.dart';
import 'package:petal/widgets/ios/petal_action_menu.dart';

Future<void> chooseRating(
  BuildContext context,
  int id,
  MediaType type,
  String? title,
) async {
  final profile = BackendApi.profileCacheKey;
  if (!context.mounted || profile == null) return;
  final current = UserLibrary.ratingFor(id, type);
  final choice = await showPetalActionMenu<TitleRating>(
    context,
    title: title?.trim().isNotEmpty == true ? title! : 'Rate this title',
    selected: current,
    destructive: TitleRating.none,
    options: {
      TitleRating.like: 'Like',
      TitleRating.love: 'Love',
      if (current != TitleRating.none) TitleRating.none: 'Clear rating',
    },
  );
  if (choice == null ||
      choice == current ||
      profile != BackendApi.profileCacheKey)
    return;
  await UserLibrary.setRating(id, type, choice);
}
