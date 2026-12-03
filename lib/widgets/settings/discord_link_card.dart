import 'dart:async';
import 'package:dio/dio.dart';
import 'package:petal/api/tmdb/metadata_request_queue.dart';
import 'package:flutter/widgets.dart' as flutter;
import 'package:petal/api/api.dart';
import 'package:petal/api/backend/backend_api.dart';
import 'package:petal/widgets/ios/ios_controls.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as glass;
import 'package:url_launcher/url_launcher.dart';

class DiscordLinkCard extends StatefulWidget {
  const DiscordLinkCard({super.key});
  @override
  State<DiscordLinkCard> createState() => _DiscordLinkCardState();
}

class _DiscordLinkCardState extends State<DiscordLinkCard>
    with flutter.WidgetsBindingObserver {
  final _account = BackendApi.authState.id;
  bool _busy = false;
  bool _inFlight = false;
  bool _loaded = false;
  bool _linked = false;
  String? _username;
  String? _status;
  String? _requestId;
  String? _message;
  String? _configurationError;
  Timer? _timer;
  DateTime? _rateLimitUntil;
  String get _url => '${Api.ServerUrl}/discord/account';
  bool get _allowed => mounted && BackendApi.authState.loggedIn &&
      BackendApi.authState.id == _account;
  bool get _waiting => _status == 'pending' || _status == 'exchanging';

  @override
  void initState() {
    super.initState();
    flutter.WidgetsBinding.instance.addObserver(this);
    BackendApi.authState.addListener(_authChanged);
    _refresh();
  }

  void _authChanged() {
    if (mounted && !_allowed) {
      _timer?.cancel();
      setState(() {
        _username = null;
        _status = null;
        _requestId = null;
        _linked = false;
        _loaded = false;
        _message = null;
      });
    }
  }

  @override
  void didChangeAppLifecycleState(flutter.AppLifecycleState state) {
    if (state == flutter.AppLifecycleState.resumed && _allowed) {
      _refresh(quiet: true);
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    flutter.WidgetsBinding.instance.removeObserver(this);
    BackendApi.authState.removeListener(_authChanged);
    super.dispose();
  }

  void _syncTimer() {
    if (!_allowed || !_waiting) {
      _timer?.cancel();
      _timer = null;
      return;
    }
    _timer ??= Timer.periodic(const Duration(seconds: 3), (_) {
      if (_allowed && _waiting) _refresh(quiet: true);
    });
  }

  Future<void> _run(Future<void> Function() action, {bool quiet = false}) async {
    if (_inFlight || !_allowed) return;
    if (_rateLimitUntil?.isAfter(DateTime.now()) == true) return;
    _inFlight = true;
    if (!quiet) setState(() { _busy = true; _message = null; });
    try {
      await action();
    } catch (error) {
      if (error is DioException && error.response?.statusCode == 429) {
        _rateLimitUntil = DateTime.now().add(MetadataRequestQueue.retryDelay(error.response?.headers.value('retry-after')));
        if (_allowed) setState(() { _message = 'Too many requests. Please wait before trying again.'; });
      } else if (_allowed && !quiet) setState(() {
        final data = error is DioException ? error.response?.data : null;
        _message = data is Map && data['code'] == 'DISCORD_OAUTH_NOT_CONFIGURED'
            ? 'Discord OAuth is missing: ${(data['missing'] as List? ?? []).join(', ')}. Contact the server administrator.'
            : error is DioException && error.response?.statusCode == 503
                ? 'Petal is temporarily unavailable. Try again after maintenance.'
                : 'Discord connection request failed. Please try again.';
      });
    } finally {
      _inFlight = false;
      if (mounted && !quiet) setState(() { _busy = false; });
    }
  }

  Future<void> _loadState() async {
    final response = await BackendApi.dio.get(_url);
    if (!_allowed) return;
    final data = response.data as Map;
    final linked = data['link'] as Map?;
    final pending = data['oauth'] as Map?;
    final configuration = data['oauth_configuration'] as Map?;
    setState(() {
      _loaded = true;
      _configurationError = configuration?['configured'] == false
          ? 'Discord OAuth is missing: ${(configuration?['missing'] as List? ?? []).join(', ')}.'
          : null;
      _linked = linked != null;
      _status = linked == null ? (pending?['status'] as String?) : null;
      _requestId = linked == null ? (pending?['request_id'] as String?) : null;
      _username = (linked ?? pending)?['discord_username'] as String?;
      if (_linked || _status == 'approved') _message = null;
    });
    _syncTimer();
  }

  Future<void> _refresh({bool quiet = false}) =>
      _run(_loadState, quiet: quiet);

  Future<void> _connect() => _run(() async {
    final profile = BackendApi.authState.selectedProfile;
    if (profile == null) {
      if (_allowed) setState(() { _message = 'Choose a Petal profile first.'; });
      return;
    }
    final response = await BackendApi.dio.post('$_url/oauth/start',
        data: {'profile_id': profile.id});
    if (!_allowed) return;
    final url = Uri.tryParse(response.data['url'] as String? ?? '');
    if (url == null || url.scheme != 'https' || url.host != 'discord.com' ||
        url.path != '/oauth2/authorize' || url.userInfo.isNotEmpty) {
      throw StateError('Invalid Discord authorization URL');
    }
    setState(() {
      _status = 'pending';
      _username = null;
      _requestId = null;
    });
    _syncTimer();
    if (!await launchUrl(url, mode: LaunchMode.externalApplication)) {
      if (_allowed) setState(() {
        _message = 'Could not open Discord. Cancel and try again.';
      });
    }
  });

  Future<void> _confirm() => _run(() async {
    final id = _requestId;
    if (_status != 'approved' || id == null) return;
    await BackendApi.dio.post('$_url/oauth/confirm', data: {'request_id': id});
    if (!_allowed) return;
    await _loadState();
  });

  Future<void> _cancel() => _run(() async {
    await BackendApi.dio.delete('$_url/oauth');
    if (!_allowed) return;
    await _loadState();
  });

  Future<void> _unlink() => _run(() async {
    await BackendApi.dio.delete(_url);
    if (!_allowed) return;
    await _loadState();
  });

  @override
  Widget build(BuildContext context) {
    if (!_allowed) return const SizedBox.shrink();
    final username = _username;
    return glass.GlassContainer(
      useOwnLayer: true,
      shape: const glass.LiquidRoundedSuperellipse(borderRadius: 16),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 10,
          children: [
            const Row(spacing: 10, children: [
              Icon(BootstrapIcons.discord, size: 18),
              Expanded(child: Text('Discord account', style: TextStyle(fontWeight: FontWeight.w600))),
            ]),
            Text(_linked
                ? (username == null ? 'Connected to Discord' : 'Connected as @$username')
                : _status == 'approved'
                    ? 'Discord authorized. Confirm the account below.'
                    : _waiting
                        ? 'Authorize Petal in your browser, then return here.'
                        : 'Optional. Connect the selected profile to use personalized Discord commands.'),
            if (_linked)
              const Text('Your watchlist and stats remain private.'),
            if (_status == 'failed')
              const Text('Authorization was cancelled or could not be completed. Try again.'),
            if (_configurationError != null && !_linked) Text(_configurationError!),
            if (_message != null) Text(_message!),
            if (!_loaded)
              PetalButton.secondary(
                onPressed: _busy ? null : () => _refresh(),
                child: Text(_busy ? 'Checking connection…' : 'Retry connection'),
              )
            else if (_linked)
              PetalButton.secondary(
                onPressed: _busy ? null : _unlink,
                child: const Text('Disconnect Discord'),
              )
            else if (_status == 'approved') ...[
              PetalButton.primary(
                onPressed: _busy ? null : _confirm,
                child: Text(username == null ? 'Confirm Discord account' : 'Confirm @$username'),
              ),
              PetalButton.secondary(
                onPressed: _busy ? null : _cancel,
                child: const Text('Cancel'),
              ),
            ] else if (_waiting)
              PetalButton.secondary(
                onPressed: _busy ? null : _cancel,
                child: const Text('Cancel connection'),
              )
            else
              PetalButton.primary(
                leading: const Icon(BootstrapIcons.discord, size: 16),
                onPressed: _busy || _configurationError != null ? null : _connect,
                child: Text(_busy ? 'Connecting…' : 'Connect Discord'),
              ),
          ],
        ),
      ),
    );
  }
}
