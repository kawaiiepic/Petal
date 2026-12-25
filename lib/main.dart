import 'package:petal/router/petal_links.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:petal/api/offline_progress_sync.dart';
import 'package:petal/api/cache/artwork_cache.dart';
import 'package:petal/api/collection_metadata.dart';
import 'package:petal/api/retired_credentials_cleanup.dart';
import 'package:petal/api/backend/backend_api.dart';
import 'package:go_router/go_router.dart';
import 'package:media_kit/media_kit.dart';
import 'package:petal/api/discord_presence.dart';
import 'package:petal/api/download_manager.dart';
import 'package:petal/api/query_proxy.dart';
import 'package:petal/api/user_library.dart';
import 'package:petal/app/petal_app.dart';
import 'package:petal/theme/app_theme.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';
import 'package:window_manager/window_manager.dart';

void main(List<String> args) async {
  PetalLinks.captureArguments(args);
  WidgetsFlutterBinding.ensureInitialized();
  await LiquidGlassWidgets.initialize(enablePerformanceMonitor: false);
  await clearRetiredCredentials();
  await Future.wait([AppTheme.load(), ArtworkCache.initialize(), CollectionMetadata.restore()]);
  await QueryProxy.load();
  await UserLibrary.load();
  await DownloadManager.load();
  await OfflineProgressSync.instance.load();
  OfflineProgressSync.instance.start(
    online: () => BackendApi.profileCacheKey != null,
  );

  MediaKit.ensureInitialized();
  Discord.init();

  GoRouter.optionURLReflectsImperativeAPIs = true;
  runApp(LiquidGlassWidgets.wrap(
    child: const PetalApp(),
    adaptiveQuality: true,
    theme: const GlassThemeData.ios27(),
  ));

  WindowManager.instance.getCurrent()?.titleBarStyle = TitleBarStyle.hidden;
}
