import 'package:flutter_test/flutter_test.dart';
import 'package:halo_dialer/core/models.dart';

void main() {
  group('CallSnapshot parsing', () {
    test('maps native fields and computes elapsed from epoch connect time', () {
      final now = DateTime(2026, 12, 15, 12, 0, 0);
      final snap = CallSnapshot.fromMap({
        'sessionId': 'abc-123',
        'state': 'active',
        'number': '+15551234567',
        'callerLabel': 'Ada',
        'direction': 'incoming',
        'isEmergency': false,
        'connectTimeMillis': now.millisecondsSinceEpoch - 65000,
        'capabilities': ['hold', 'mute'],
        'canHold': true,
        'canMerge': false,
        'canSwap': false,
        'canConference': false,
        'isConferenceParent': false,
        'parentSessionId': null,
        'accountId': 'acc-1',
        'accountLabel': 'SIM 1',
        'isMuted': true,
        'audioRoute': 'bluetooth',
        'revision': 7,
      });
      expect(snap.displayName, 'Ada');
      expect(snap.isActive, isTrue);
      expect(snap.canHold, isTrue);
      expect(snap.isMuted, isTrue);
      expect(snap.audioRoute, 'bluetooth');
      expect(snap.elapsed(now), const Duration(seconds: 65));
    });

    test('unknown caller falls back to number, then generic label', () {
      const a = CallSnapshot(sessionId: '1', state: 'ringing', number: '999');
      expect(a.displayName, '999');
      const b = CallSnapshot(sessionId: '2', state: 'ringing');
      expect(b.displayName, 'Unknown caller');
      expect(b.isRinging, isTrue);
    });
  });

  group('DeviceCapabilities', () {
    test('recording unavailable is explicit, never assumed', () {
      final caps = DeviceCapabilities.fromMap({
        'apiLevel': 36,
        'roleAvailable': true,
        'roleHeld': true,
        'recording': {
          'state': 'unavailable',
          'manual': false,
          'automatic': false,
          'providerName': 'none',
          'reasonUnavailable': 'not authorized',
        },
      });
      expect(caps.roleHeld, isTrue);
      expect(caps.recording.isUnavailable, isTrue);
      expect(caps.recording.reasonUnavailable, 'not authorized');
    });
  });

  group('AppSettings', () {
    test('speed dial JSON string round-trips', () {
      final settings = AppSettings.fromMap({
        'themeMode': 'amoled',
        'glassIntensity': 0.25,
        'speedDial': '{"2":"+15550001111","5":"12345"}',
      });
      expect(settings.themeMode, 'amoled');
      expect(settings.glassIntensity, 0.25);
      expect(settings.speedDial['2'], '+15550001111');
      expect(settings.speedDial['5'], '12345');
    });

    test('defaults are safe when fields are missing', () {
      final settings = AppSettings.fromMap({});
      expect(settings.themeMode, 'system');
      expect(settings.haptics, isTrue);
      expect(settings.lockPrivacy, 'full');
    });
  });

  group('ContactPref', () {
    test('parses favorite rank and poster link', () {
      final pref = ContactPref.fromMap({
        'id': 'p1',
        'lookupKey': 'key-1',
        'numbers': ['+15551234567'],
        'favoriteRank': 3,
        'activePosterId': 'poster-9',
        'blocked': true,
      });
      expect(pref.favoriteRank, 3);
      expect(pref.activePosterId, 'poster-9');
      expect(pref.blocked, isTrue);
    });
  });
}
