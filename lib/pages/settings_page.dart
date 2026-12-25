import 'package:petal/router/editable_cupertino_page.dart';
import 'package:petal/widgets/ios/confirm_change.dart';
import 'package:petal/widgets/downloads/download_network_card.dart';
import 'package:petal/api/external_player.dart';
import 'package:petal/api/cache/artwork_cache.dart';
import 'package:go_router/go_router.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as glass;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/api/device_release_alerts.dart';
import 'package:petal/api/release_notifications.dart';
import 'package:petal/api/upcoming_releases.dart';
import 'package:petal/theme/app_theme.dart';
import 'package:petal/widgets/ios/ios_controls.dart';
import 'package:petal/widgets/library_import_card.dart';
import 'package:petal/widgets/settings/library_export_button.dart';
import 'package:petal/widgets/settings/discord_link_card.dart';
import 'package:petal/widgets/settings/offline_sync_card.dart';
import 'package:petal/widgets/settings/playback_preferences_card.dart';
import 'package:petal/widgets/settings/proxy_settings_card.dart';
import 'package:petal/widgets/settings/settings_app_info.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

enum SettingsCategory {
  appearance(
    'General',
    'Theme, Home layout, notifications and Discord',
    '/settings/appearance',
    LucideIcons.lightbulb,
  ),
  playback(
    'Playback',
    'Player, audio and subtitles',
    '/settings/playback',
    LucideIcons.play,
  ),
  library(
    'Library & Downloads',
    'History, imports and offline storage',
    '/settings/library',
    LucideIcons.library,
  ),
  storage(
    'Downloads & Storage',
    'Wi-Fi, offline sync and image cache',
    '/settings/storage',
    LucideIcons.refreshCcwDot,
  ),
  network(
    'Advanced',
    'Network and proxy settings',
    '/settings/network',
    LucideIcons.globe,
  );

  const SettingsCategory(this.title, this.description, this.path, this.icon);
  final String title;
  final String description;
  final String path;
  final IconData icon;
}

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key, this.category});
  final SettingsCategory? category;

  // GoRouter handles both a route pop and a switch to a different dock tab.
  // Only mounted editors with changes register here. Never block sign-out.
  static final _edited = <_SettingsPageState>{};
  static Future<bool> allowPlaybackExit(BuildContext context, GoRouterState route) async {
    if (!BackendApi.authState.loggedIn || _edited.isEmpty) return true;
    final editor = _edited.where((state) {
      final page = ModalRoute.of(state.context)?.settings;
      return page is Page && page.key == route.pageKey;
    }).lastOrNull;
    if (editor == null) return true;
    if (editor._confirmingExit) return false;
    editor._confirmingExit = true;
    EditableCupertinoPage.restore(editor.context);
    try {
      return await confirmChange(editor.context,
        title: 'Discard playback changes?',
        message: 'Keep editing to save your changes before leaving.',
        confirm: 'Discard changes', cancel: 'Keep editing');
    } finally {
      editor._confirmingExit = false;
    }
  }

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  String selectedPlayer = "Disabled";
  late final Future<PackageInfo> _packageInfo;
  bool _clearingCache = false;
  VoidCallback? _savePlayback;
  bool _confirmingExit = false;

  @override
  void initState() {
    super.initState();
    BackendApi.authState.addListener(_authChanged);
    if (widget.category == null) {
      _packageInfo = PackageInfo.fromPlatform();
    } else if (widget.category == SettingsCategory.playback && ExternalPlayer.isMobile) {
      _loadSelectedPlayer();
    }
  }

  Widget _deviceAlerts(String profile) => FutureBuilder<bool>(
    key: ValueKey('device-alerts:$profile'),
    future: DeviceReleaseAlerts.enabled(profile),
    builder: (context, snapshot) => PetalCard(
      child: Basic(
        title: const Text('Release alerts on this device'),
        subtitle: const Text(
          'Notify me at 9 AM on scheduled release days, even when Petal is closed.',
        ),
        trailing: PetalSwitch(
          value: snapshot.data ?? false,
          onChanged: !snapshot.hasData
              ? null
              : (value) async {
                  final granted = await DeviceReleaseAlerts.setEnabled(
                    profile,
                    value,
                  );
                  if (!mounted) return;
                  setState(() {});
                  if (!granted) {
                    showToast(
                      context: context,
                      builder: (_, _) => const Text(
                        'Allow Petal notifications in device settings.',
                      ),
                    );
                  } else if (value) {
                    UpcomingReleases.fetch().ignore();
                  }
                },
        ),
      ),
    ),
  );

  void _authChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _loadSelectedPlayer() async {
    final stored = await ExternalPlayer.selected();
    if (mounted) {
      setState(() => selectedPlayer = stored);
    }
  }

  Future<void> _setSelectedPlayer(String value) async {
    setState(() => selectedPlayer = value);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(ExternalPlayer.prefsKey, value);
  }

  void _launchUrl(String url) async {
    final uri = Uri.parse(url);
    try {
      if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
    } catch (_) {
      // Some platforms throw when no external browser is available.
    }
    if (mounted) {
      showToast(
        context: context,
        builder: (_, _) => const Text('Could not open this link.'),
      );
    }
  }

  Future<void> _clearImageCache() async {
    if (_clearingCache) return;
    setState(() => _clearingCache = true);
    var message = 'Image cache cleared.';
    try {
      await ArtworkCache.clear();
    } catch (_) {
      message = 'Could not clear the image cache. Try again.';
    }
    if (!mounted) return;
    setState(() => _clearingCache = false);
    showToast(context: context, builder: (_, _) => Text(message));
  }

  @override
  void dispose() {
    SettingsPage._edited.remove(this);
    BackendApi.authState.removeListener(_authChanged);
    super.dispose();
  }

  Widget _categoryLink({
    required String title,
    required String description,
    required IconData icon,
    required String path,
  }) => PetalButton.card(
    key: ValueKey('settings-category:$path'),
    leading: DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        color: Theme.of(context).colorScheme.primary.withValues(alpha: .16),
      ),
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Icon(icon, size: 19),
      ),
    ),
    trailing: const Icon(LucideIcons.chevronRight),
    onPressed: () => context.push(path),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 2,
      children: [
        Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
        Text(
          description,
          style: TextStyle(
            color: Theme.of(context).colorScheme.mutedForeground,
            fontWeight: FontWeight.w400,
          ),
        ),
      ],
    ),
  );

  List<Widget> _mainSettings() => [
    for (final category in const [
      SettingsCategory.appearance,
      SettingsCategory.playback,
      SettingsCategory.library,
      SettingsCategory.network,
    ])
      _categoryLink(
        title: category.title,
        description: category.description,
        icon: category.icon,
        path: category.path,
      ),
    if (BackendApi.authState.isAdmin)
      _categoryLink(
        title: 'Administration',
        description: 'Accounts, registration and audit log',
        icon: LucideIcons.lock,
        path: '/settings/admin',
      ),
    Divider(),
    SettingsAppInfo(
      key: const ValueKey('settings-app-info'),
      info: _packageInfo,
      openUrl: _launchUrl,
    ),
    PetalButton.card(
      leading: const Icon(LucideIcons.newspaper),
      trailing: Icon(LucideIcons.link2),
      onPressed: () =>
          _launchUrl("https://github.com/kawaiiepic/Petal/releases"),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text("What's New"),
          const Text("View the changelog on GitHub"),
        ],
      ),
    ),

    PetalButton.card(
      leading: const Icon(LucideIcons.bug),
      trailing: Icon(LucideIcons.link2),
      onPressed: () =>
          _launchUrl("https://github.com/kawaiiepic/Petal/issues/new"),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text("Report a Problem"),
          const Text("File an issue or send feedback"),
        ],
      ),
    ),
    PetalButton.card(
      leading: const Icon(LucideIcons.badgeInfo),
      trailing: const Icon(LucideIcons.chevronRight),
      onPressed: () async {
        final info = await _packageInfo;
        if (!context.mounted) return;
        final name = Uri.encodeQueryComponent(info.appName);
        final version = Uri.encodeQueryComponent(
          '${info.version}+${info.buildNumber}',
        );
        context.push('/licenses?name=$name&version=$version');
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [const Text("Licenses"), const Text("Open source licenses")],
      ),
    ),

    Divider(),

    glass.GlassContainer(
      useOwnLayer: true,
      shape: const glass.LiquidRoundedSuperellipse(borderRadius: 16),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 10,
          children: [
            const Row(
              spacing: 10,
              children: [
                Icon(LucideIcons.messageSquareWarning),
                Expanded(
                  child: Text(
                    'Community',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
            Row(
              spacing: 8,
              children: [
                Expanded(
                  child: PetalButton.secondary(
                    onPressed: () =>
                        _launchUrl('https://discord.gg/D6a4p2G7Yn'),
                    leading: const Icon(BootstrapIcons.discord, size: 16),
                    child: const Text(
                      'Discord',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                Expanded(
                  child: PetalButton.secondary(
                    onPressed: () =>
                        _launchUrl('https://github.com/kawaiiepic/Petal'),
                    leading: const Icon(LucideIcons.github, size: 16),
                    child: const Text(
                      'GitHub',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
    PetalButton.card(
      leading: const Icon(LucideIcons.wallet),
      trailing: const Icon(LucideIcons.link2),
      onPressed: () => _launchUrl('https://github.com/sponsors/kawaiiepic'),
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [Text('Donate'), Text('Support development of the app')],
      ),
    ),
  ];

  List<Widget> _settingsFor(SettingsCategory category) => switch (category) {
    SettingsCategory.appearance => [
      PetalCard(
        child: ValueListenableBuilder<ThemeMode>(
          valueListenable: AppTheme.mode,
          builder: (context, mode, _) => Basic(
            leading: const Icon(LucideIcons.lightbulb),
            leadingAlignment: Alignment.center,
            title: const Text("Theme"),
            subtitle: const Text("Choose light, dark, or system"),
            trailing: PetalPicker<ThemeMode>(
              title: 'Theme',
              value: mode,
              options: const {
                ThemeMode.system: 'System',
                ThemeMode.light: 'Light',
                ThemeMode.dark: 'Dark',
              },
              onChanged: AppTheme.set,
            ),
          ),
        ),
      ),
      _categoryLink(
        title: 'Customize Home',
        description: 'Sections and layout',
        icon: LucideIcons.library,
        path: '/home-layout',
      ),
      if (BackendApi.profileCacheKey case final String profile)
        FutureBuilder<bool>(
          key: ValueKey('release-alerts:$profile'),
          future: ReleaseNotifications.enabled(profile),
          builder: (context, snapshot) => PetalCard(
            child: Basic(
              title: const Text('Release alerts in Petal'),
              subtitle: const Text(
                'Show an alert in Petal on release day for watchlist movies and new episodes of shows you watch or save.',
              ),
              trailing: PetalSwitch(
                value: snapshot.data ?? false,
                onChanged: !snapshot.hasData
                    ? null
                    : (value) async {
                        await ReleaseNotifications.setEnabled(profile, value);
                        if (!mounted) return;
                        setState(() {});
                        if (value) UpcomingReleases.fetch().ignore();
                      },
              ),
            ),
          ),
        ),
      if (DeviceReleaseAlerts.supported && BackendApi.profileCacheKey != null)
        _deviceAlerts(BackendApi.profileCacheKey!),
      if (BackendApi.authState.loggedIn)
        DiscordLinkCard(
          key: ValueKey('discord-link:${BackendApi.authState.id}'),
        ),
    ],
    SettingsCategory.playback => [
      if (ExternalPlayer.isMobile) PetalCard(
        child: Basic(
          leading: const Icon(LucideIcons.play),
          leadingAlignment: Alignment.center,
          title: const Text("External player"),
          subtitle: const Text("Open videos in another app"),
          trailing: PetalPicker<String>(
            title: 'External player',
            value: selectedPlayer,
            options: ExternalPlayer.options,
            onChanged: _setSelectedPlayer,
          ),
        ),
      ),
      PlaybackPreferencesCard(
        onSaveAvailable: (save) {
          if (!mounted || _savePlayback == save) return;
          if (save == null) {
            SettingsPage._edited.remove(this);
          } else {
            SettingsPage._edited.add(this);
          }
          setState(() => _savePlayback = save);
        },
      ),
    ],
    SettingsCategory.library => [
      PetalButton.outline(
        onPressed: () => context.push('/history'),
        child: const Text('Manage playback history'),
      ),
      const LibraryImportCard(),
      const LibraryExportButton(),
      _categoryLink(
        title: 'Downloads & Storage',
        description: 'Wi-Fi, offline sync and image cache',
        icon: LucideIcons.refreshCcwDot,
        path: SettingsCategory.storage.path,
      ),
    ],
    SettingsCategory.storage => [
      const DownloadNetworkCard(),
      const OfflineSyncCard(),
      PetalButton.card(
        leading: const Icon(LucideIcons.refreshCcwDot),
        trailing: _clearingCache ? const PetalActivityIndicator() : null,
        onPressed: _clearingCache ? null : _clearImageCache,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text("Clear Image Cache"),
            const Text("Free up space used by cached thumbnails"),
          ],
        ),
      ),
    ],
    SettingsCategory.network => [const ProxySettingsCard()],
  };

  @override
  Widget build(BuildContext context) => Scaffold(
    headers: [
      PetalNavigationBar(
        title: Text(widget.category?.title ?? 'Settings & About'),
        trailing: widget.category == SettingsCategory.playback && _savePlayback != null
            ? PetalButton.ghost(onPressed: _savePlayback, child: const Text('Save'))
            : null,
      ),
    ],
    child: Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 860),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            spacing: 12,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: widget.category == null
                ? _mainSettings()
                : _settingsFor(widget.category!),
          ),
        ),
      ),
    ),
  );
}
