import 'dart:async';
import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:dio/dio.dart';
import 'package:petal/models/profile.dart';
import 'package:petal/router/app_router.dart';
import '../test/support/recording_adapter.dart';
import 'package:petal/router/petal_links.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:petal/api/offline_progress_sync.dart';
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
  await AppTheme.load();
  await QueryProxy.load();
  await UserLibrary.load();
  await DownloadManager.load();
  await OfflineProgressSync.instance.load();

  BackendApi.dio = Dio()..httpClientAdapter = (RecordingAdapter()..respond=(request){
    if(request.uri.path.contains('/watch-parties/friends/'))return jsonBody({'friends':[{'name':'Hana Park','id':'p1'},{'name':'Alexander Delacroix-Williams','id':'p2','invited':1},{'name':'Maya','id':'p3'}],'invitations':[{'name':'Charlotte Alexandra Diaz','code':'BBBBBBBBBBBB'}],'hosting':'AAAAAAAAAAAA'});
    return jsonBody({'result':[]});
  });
  BackendApi.authState.setLoggedIn({'id':'reader'});
  BackendApi.authState.setProfile(Profile(id:'me',name:'Mia',userId:'reader',createdAt:''));
  BackendApi.authState.setInitializing(false);
  AppRouter.appRouter.go('/downloads');
  final dir=await getApplicationDocumentsDirectory();
  final next=File('${dir.path}/next');
  final ready=File('${dir.path}/ready');
  var previous='';
  Timer.periodic(const Duration(milliseconds:300),(_)async{
    if(!next.existsSync())return;
    final path=next.readAsStringSync().trim();
    if(!path.startsWith('/')||previous==path)return;
    previous=path;
    AppRouter.appRouter.go(path);
    await WidgetsBinding.instance.endOfFrame;
    await Future<void>.delayed(const Duration(milliseconds:1900));
    ready.writeAsStringSync(path);
  });
  MediaKit.ensureInitialized();


  GoRouter.optionURLReflectsImperativeAPIs = true;
  runApp(LiquidGlassWidgets.wrap(
    child: const PetalApp(),
    adaptiveQuality: true,
    theme: const GlassThemeData.ios27(),
  ));

  WindowManager.instance.getCurrent()?.titleBarStyle = TitleBarStyle.hidden;
}
