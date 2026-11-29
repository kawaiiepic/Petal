import 'package:flutter_test/flutter_test.dart';
import 'package:petal/models/subtitle_transcript.dart';

void main() {
  test('SRT timestamps, multiline text and formatting', () {
    final cues = parseSubtitleTranscript('1\r\n00:00:02,500 --> 00:00:04,000\r\n<i>Hello</i>\r\nworld\r\n\r\n2\r\n00:00:01,000 --> 00:00:02,000\r\nEarlier');
    expect(cues.length, 2);
    expect(cues.last.start, const Duration(milliseconds: 2500));
    expect(cues.last.text, 'Hello\nworld');
  });
  test('WebVTT timing and malformed blocks', () {
    final cues = parseSubtitleTranscript('WEBVTT\n\n00:01.000 --> 00:03.000 align:start\nHi\n\ninvalid');
    expect(cues.single.end, const Duration(seconds: 3));
  });
}
