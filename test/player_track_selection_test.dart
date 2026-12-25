import 'package:flutter_test/flutter_test.dart';
import 'package:media_kit/media_kit.dart';
import 'package:petal/api/discord_presence.dart';
import 'package:petal/api/playback_preferences.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:petal/pages/player/stream_player.dart';

void main() {
  final state = StreamPlayerState();

  test(
    'legacy language values recover without losing other playback settings',
    () async {
      SharedPreferences.setMockInitialValues({
        'player.preferences': '{"audio":"und","subtitle":" ENG ","speed":1.5}',
      });
      final prefs = PlaybackPreferences();
      await prefs.load();
      expect(prefs.audioLanguage, 'en');
      expect(prefs.subtitleLanguage, 'en');
      expect(prefs.speed, 1.5);
      await prefs.update(audio: 'English', subtitle: 'pt_BR');
      await prefs.update(audio: 'und', subtitle: 'unknown');
      final restored = PlaybackPreferences();
      await restored.load();
      expect(restored.audioLanguage, 'en');
      expect(restored.subtitleLanguage, 'pt-br');
      final english = AudioTrack('2', null, 'eng_US');
      expect(
        state.preferredAudioTrack([
          AudioTrack('1', null, 'jpn'),
          english,
        ], restored.audioLanguage),
        english,
      );
    },
  );

  group('preferred subtitle language', () {
    for (final (preferred, tag, title, matches)
        in <(String, String?, String?, bool)>[
          ('fr-CA', 'fre_CA', null, true),
          ('de', 'ger-DE', null, true),
          ('vi', 'vie', null, true),
          ('eng', null, 'English (SDH)', true),
          ('de', null, '[ger] Full subtitles', true),
          ('it', null, 'ITA / Full', true),
          ('de', null, 'German SDH', true),
          ('de', null, 'Danger signs', false),
          ('it', null, 'Digital signs', false),
          ('it', null, 'Capitalization', false),
          ('en', 'eng_US', null, true),
          ('en', 'england', null, false),
          ('it', 'ital', null, false),
          ('', 'eng', 'English', false),
        ]) {
      test('$preferred vs ${tag ?? title}: $matches', () {
        final track = SubtitleTrack('1', title, tag);
        expect(
          state.pickTrack<SubtitleTrack>(
            tracks: [track],
            preferred: preferred,
            language: (track) => track.language,
            title: (track) => track.title,
          ),
          matches ? track : isNull,
        );
      });
    }
  });

  group('ordinary audio excludes described tracks', () {
    for (final (title, tag, described) in [
      ('English (AD)', 'eng', true),
      ('English - audio description', 'eng', true),
      ('English – visually impaired', 'eng', true),
      ('English DVB-AD', 'eng', true),
      ('Vietnamese', 'vi', false),
      ('VI', 'vie', false),
      ('English adventure track', 'eng', false),
    ]) {
      test('$title: described=$described', () {
        final candidate = AudioTrack('1', title, tag);
        final ordinary = AudioTrack('2', null, tag);
        expect(
          state.preferredAudioTrack([candidate, ordinary], tag),
          described ? ordinary : candidate,
        );
      });
    }
  });

  test(
    'presence is a no-op when the Discord client is not initialized',
    () async {
      await Discord.updateStatus(
        'Film',
        '',
        Duration.zero,
        const Duration(minutes: 2),
        '',
        true,
      );
      await Discord.resetStatus();
    },
  );
}
