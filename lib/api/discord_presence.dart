import 'package:flutter_discord/dart_discord_presence.dart';

class Discord {
  static DiscordRPC? _rpc;

  static Future<void> init() async {
    if (!DiscordRPC.isAvailable) {
      print('Discord RPC not available on this platform');
      return;
    }

    final discordRPC = _rpc = DiscordRPC();

    // Listen for connection
    discordRPC.onReady.listen((event) {
      print('Connected as ${event.user.username}');
    });

    // Initialize with your Discord Application ID
    await connect();
  }

  static Future<void> connect() async {
    try {
      await _rpc?.initialize('1525744175272951909');
    } catch (_) {}
  }

  static Future<void> updateStatus(
    String details,
    String state,
    Duration position,
    Duration duration,
    String assetUrl,
    bool isPlaying, {
    bool Function()? isCurrent,
  }) async {
    final discordRPC = _rpc;
    if (discordRPC == null || isCurrent?.call() == false) return;
    try {
      if (!discordRPC.isConnected) {
        await connect();
      }
      if (!discordRPC.isConnected || isCurrent?.call() == false) return;

      await discordRPC.setPresence(
        DiscordPresence(
          type: DiscordActivityType.watching,
          statusDisplayType: DiscordStatusDisplayType.details,
          details: details,
          state: state,
          timestamps: DiscordTimestamps.ending(DateTime.now().add(duration)),
          largeAsset: assetUrl.isEmpty
              ? null
              : DiscordAsset(url: assetUrl, text: details),
        ),
      );
    } catch (_) {}
  }

  static Future<void> resetStatus() async {
    final discordRPC = _rpc;
    if (discordRPC == null || !discordRPC.isConnected) return;
    try {
      await discordRPC.clearPresence();
    } catch (_) {}
  }
}
