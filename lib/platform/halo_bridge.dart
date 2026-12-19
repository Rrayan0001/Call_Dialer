import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/models.dart';

/// Typed bridge errors (spec §8). Codes mirror the native HaloError set.
class HaloBridgeException implements Exception {
  final String code;
  final String message;
  const HaloBridgeException(this.code, this.message);
  @override
  String toString() => 'HaloBridgeException($code): $message';
}

/// Typed platform-channel bridge (spec §2.1/§8).
/// Kotlin owns call state; this layer only dispatches validated commands and
/// consumes immutable snapshots, ignoring stale revisions after reconnect.
class HaloBridge {
  static const MethodChannel _methods = MethodChannel(
    'com.halodialer.app/bridge',
  );
  static const EventChannel _events = EventChannel(
    'com.halodialer.app/call_events',
  );

  HaloBridge();

  Future<T?> _call<T>(String method, [Object? args]) async {
    try {
      return await _methods.invokeMethod<T>(method, args);
    } on PlatformException catch (e) {
      throw HaloBridgeException(e.code, e.message ?? 'Platform call failed');
    } on MissingPluginException {
      // Desktop/web preview without the native side: callers handle gracefully.
      throw const HaloBridgeException(
        'unsupported',
        'Native bridge unavailable on this platform',
      );
    }
  }

  Stream<List<CallSnapshot>> watchCalls() {
    var lastRevision = -1;
    return _events
        .receiveBroadcastStream()
        .map((dynamic event) {
          final list = <CallSnapshot>[];
          if (event is List) {
            for (final item in event) {
              if (item is Map) list.add(CallSnapshot.fromMap(item));
            }
          }
          final rev = list.fold<int>(
            -1,
            (a, s) => s.revision > a ? s.revision : a,
          );
          if (rev < lastRevision) {
            return <
              CallSnapshot
            >[]; // stale after reconnect: refresh via snapshot
          }
          if (rev > lastRevision) lastRevision = rev;
          return list;
        })
        .handleError((_) => <CallSnapshot>[]);
  }

  Future<bool> openSms(String number) async =>
      await _call<bool>('openSms', {'number': number}) ?? false;

  Future<bool> shareText(String text) async =>
      await _call<bool>('shareText', {'text': text}) ?? false;

  Future<DeviceCapabilities> getCapabilities() async {
    final m = await _call<Map<dynamic, dynamic>>('getCapabilities');
    return m == null
        ? DeviceCapabilities.unavailable
        : DeviceCapabilities.fromMap(m);
  }

  Future<String?> getInitialDialNumber() =>
      _call<String>('getInitialDialNumber');

  Future<Uint8List?> callerThumbnail(String number) =>
      _call<Uint8List>('callerThumbnail', {'number': number});

  Future<bool> openVoicemailSettings() async =>
      await _call<bool>('openVoicemailSettings') ?? false;

  /// Returns true when the dialer role is held after the system flow.
  Future<bool> requestDialerRole() async {
    final m = await _call<Map<dynamic, dynamic>>('requestDialerRole');
    return m?['held'] == true;
  }

  Future<Map<String, bool>> requestPermissions(List<String> permissions) async {
    final m = await _call<Map<dynamic, dynamic>>(
      'requestPermissions',
      permissions,
    );
    if (m == null) return {};
    return m.map((k, v) => MapEntry(k.toString(), v == true));
  }

  Future<List<CallSnapshot>> getCallSnapshot() async {
    final list = await _call<List<dynamic>>('getCallSnapshot');
    if (list == null) return const [];
    return list.whereType<Map>().map((e) => CallSnapshot.fromMap(e)).toList();
  }

  Future<List<PhoneAccount>> getPhoneAccounts() async {
    final list = await _call<List<dynamic>>('getPhoneAccounts');
    if (list == null) return const [];
    return list.whereType<Map>().map((e) => PhoneAccount.fromMap(e)).toList();
  }

  Future<void> placeCall(String number, {String? accountId}) => _call<bool>(
    'placeCall',
    {'number': number, 'accountId': accountId},
  ).then((_) {});

  Future<void> answer(String sessionId, {int videoState = 0}) => _call<bool>(
    'answer',
    {'sessionId': sessionId, 'videoState': videoState},
  ).then((_) {});

  Future<void> reject(
    String sessionId, {
    String? message,
    bool respondViaText = false,
  }) => _call<bool>('reject', {
    'sessionId': sessionId,
    'message': message,
    'respondViaText': respondViaText,
  }).then((_) {});

  Future<void> disconnect(String sessionId) =>
      _call<bool>('disconnect', {'sessionId': sessionId}).then((_) {});
  Future<void> hold(String sessionId) =>
      _call<bool>('hold', {'sessionId': sessionId}).then((_) {});
  Future<void> unhold(String sessionId) =>
      _call<bool>('unhold', {'sessionId': sessionId}).then((_) {});
  Future<void> merge(String sessionId) =>
      _call<bool>('merge', {'sessionId': sessionId}).then((_) {});
  Future<void> swap(String sessionId) =>
      _call<bool>('swap', {'sessionId': sessionId}).then((_) {});
  Future<void> setMute(bool enabled) =>
      _call<bool>('setMute', {'enabled': enabled}).then((_) {});

  Future<List<AudioEndpoint>> requestAudioEndpoint(String endpointId) async {
    final list = await _call<List<dynamic>>('requestAudioEndpoint', {
      'endpointId': endpointId,
    });
    return _parseEndpoints(list);
  }

  Future<List<AudioEndpoint>> getAudioEndpoints() async {
    final list = await _call<List<dynamic>>('getAudioEndpoints');
    return _parseEndpoints(list);
  }

  List<AudioEndpoint> _parseEndpoints(List<dynamic>? list) {
    if (list == null) return const [];
    return list.whereType<Map>().map((e) => AudioEndpoint.fromMap(e)).toList();
  }

  Future<void> startDtmf(String sessionId, String digit) => _call<bool>(
    'startDtmf',
    {'sessionId': sessionId, 'digit': digit},
  ).then((_) {});
  Future<void> stopDtmf(String sessionId) =>
      _call<bool>('stopDtmf', {'sessionId': sessionId}).then((_) {});

  Future<List<Contact>> queryContacts({
    String? query,
    int limit = 200,
    int offset = 0,
  }) async {
    final list = await _call<List<dynamic>>('queryContacts', {
      'query': query,
      'limit': limit,
      'offset': offset,
    });
    if (list == null) return const [];
    return list.whereType<Map>().map((e) => Contact.fromMap(e)).toList();
  }

  Future<Contact?> lookupContact(String number) async {
    final m = await _call<Map<dynamic, dynamic>>('lookupContact', {
      'number': number,
    });
    return m == null ? null : Contact.fromMap(m);
  }

  Future<List<Contact>> starredContacts() async {
    final list = await _call<List<dynamic>>('starredContacts');
    return list?.whereType<Map>().map(Contact.fromMap).toList() ?? const [];
  }

  Future<List<CallLogEntry>> queryCallLog({
    String? filter,
    int limit = 200,
    int offset = 0,
  }) async {
    final list = await _call<List<dynamic>>('queryCallLog', {
      'filter': filter,
      'limit': limit,
      'offset': offset,
    });
    if (list == null) return const [];
    return list.whereType<Map>().map((e) => CallLogEntry.fromMap(e)).toList();
  }

  Future<bool> deleteCallLog(String id) async =>
      await _call<bool>('deleteCallLog', {'id': id}) ?? false;

  Future<bool> setContactFavorite(String contactId, bool favorite) async =>
      await _call<bool>('setContactFavorite', {
        'contactId': contactId,
        'favorite': favorite,
      }) ??
      false;

  Future<String?> pickRingtone() => _call<String>('pickRingtone');

  Future<bool> setContactRingtone(
    String contactId,
    String? ringtoneUri,
  ) async =>
      await _call<bool>('setContactRingtone', {
        'contactId': contactId,
        'ringtoneUri': ringtoneUri,
      }) ??
      false;

  Future<ContactPref?> getContactPref({
    String? lookupKey,
    String? number,
  }) async {
    final m = await _call<Map<dynamic, dynamic>>('getContactPref', {
      'lookupKey': lookupKey,
      'number': number,
    });
    return m == null ? null : ContactPref.fromMap(m);
  }

  Future<String> saveContactPref(Map<String, dynamic> prefJson) async {
    final id = await _call<String>('saveContactPref', {
      'prefJson': jsonEncode(prefJson),
    });
    return id ?? '';
  }

  Future<List<Map<String, dynamic>>> getFavorites() async {
    final list = await _call<List<dynamic>>('getFavorites');
    if (list == null) return const [];
    return list
        .whereType<Map>()
        .map((e) => e.map((k, v) => MapEntry(k.toString(), v)))
        .toList();
  }

  Future<String> savePoster({
    required Map<String, dynamic> project,
    String? contactRef,
    Uint8List? posterBytes,
    Uint8List? thumbBytes,
    Uint8List? maskBytes,
    Uint8List? sourceBytes,
  }) async {
    final m = await _call<Map<dynamic, dynamic>>('savePoster', {
      'projectJson': jsonEncode(project),
      'contactRef': contactRef,
      'posterBytes': posterBytes,
      'thumbBytes': thumbBytes,
      'maskBytes': maskBytes,
      'sourceBytes': sourceBytes,
    });
    return m?['posterId']?.toString() ?? m?['id']?.toString() ?? '';
  }

  Future<Map<String, dynamic>?> getPoster(String posterId) async {
    final s = await _call<String>('getPoster', {'posterId': posterId});
    if (s == null) return null;
    try {
      final decoded = jsonDecode(s);
      if (decoded is Map) {
        return decoded.map((k, v) => MapEntry(k.toString(), v));
      }
    } catch (_) {}
    return null;
  }

  Future<List<Map<String, dynamic>>> listPosters(String contactRef) async {
    final list = await _call<List<dynamic>>('listPosters', {
      'contactRef': contactRef,
    });
    if (list == null) return const [];
    return list
        .whereType<Map>()
        .map((e) => e.map((k, v) => MapEntry(k.toString(), v)))
        .toList();
  }

  Future<bool> deletePoster(String posterId) async =>
      await _call<bool>('deletePoster', {'posterId': posterId}) ?? false;

  Future<String?> getPosterPath(String posterId, {String kind = 'poster'}) =>
      _call<String>('getPosterPath', {'posterId': posterId, 'kind': kind});

  Future<String?> activePosterPathForNumber(String number) =>
      _call<String>('activePosterPathForNumber', {'number': number});

  Future<({String maskPath, String cacheKey})?> segmentImage(
    String imagePath,
  ) async {
    final m = await _call<Map<dynamic, dynamic>>('segmentImage', {
      'imagePath': imagePath,
    });
    if (m == null) return null;
    final maskPath = m['maskPath']?.toString();
    if (maskPath == null) return null;
    return (maskPath: maskPath, cacheKey: m['cacheKey']?.toString() ?? '');
  }

  Future<bool> clearPosterCache() async =>
      await _call<bool>('clearPosterCache') ?? false;

  Future<List<String>> getBlockedNumbers() async {
    final list = await _call<List<dynamic>>('getBlockedNumbers');
    if (list == null) return const [];
    return list.map((e) => e.toString()).toList();
  }

  Future<void> blockNumber(String number) =>
      _call<bool>('blockNumber', {'number': number}).then((_) {});
  Future<void> unblockNumber(String number) =>
      _call<bool>('unblockNumber', {'number': number}).then((_) {});

  Future<String> saveNote({
    String? number,
    String? contactRef,
    required String note,
  }) async {
    final id = await _call<String>('saveNote', {
      'number': number,
      'contactRef': contactRef,
      'note': note,
    });
    return id ?? '';
  }

  Future<List<Map<String, dynamic>>> getNotes({
    String? number,
    String? contactRef,
  }) async {
    final list = await _call<List<dynamic>>('getNotes', {
      'number': number,
      'contactRef': contactRef,
    });
    if (list == null) return const [];
    return list
        .whereType<Map>()
        .map((e) => e.map((k, v) => MapEntry(k.toString(), v)))
        .toList();
  }

  Future<AppSettings> getSettings() async {
    final m = await _call<Map<dynamic, dynamic>>('getSettings');
    return m == null ? const AppSettings() : AppSettings.fromMap(m);
  }

  Future<void> saveSetting(String key, String? value) =>
      _call<bool>('saveSetting', {'key': key, 'value': value}).then((_) {});

  Future<bool> createContact(String number) async =>
      await _call<bool>('createContact', {'number': number}) ?? false;

  Future<bool> openDefaultApps() async =>
      await _call<bool>('openDefaultApps') ?? false;

  Future<RecordingCapabilities> getRecordingCapabilities() async {
    final m = await _call<Map<dynamic, dynamic>>('getRecordingCapabilities');
    return m == null
        ? const RecordingCapabilities(state: 'unavailable')
        : RecordingCapabilities.fromMap(m);
  }

  Future<String?> importRecording() async {
    final m = await _call<Map<dynamic, dynamic>>('importRecording');
    return m?['id']?.toString();
  }

  Future<List<RecordingItem>> listRecordings() async {
    final list = await _call<List<dynamic>>('listRecordings');
    if (list == null) return const [];
    return list.whereType<Map>().map((e) => RecordingItem.fromMap(e)).toList();
  }

  Future<void> playRecording(String id) =>
      _call<bool>('playRecording', {'id': id}).then((_) {});
  Future<void> pauseRecording() => _call<bool>('pauseRecording').then((_) {});
  Future<void> resumeRecording() => _call<bool>('resumeRecording').then((_) {});
  Future<void> stopRecording() => _call<bool>('stopRecording').then((_) {});
  Future<void> deleteRecording(String id) =>
      _call<bool>('deleteRecording', {'id': id}).then((_) {});
  Future<bool> exportRecording(String id, String fileName) async =>
      await _call<bool>('exportRecording', {'id': id, 'fileName': fileName}) ??
      false;

  Future<bool> exportBackup() async =>
      await _call<bool>('exportBackup') ?? false;

  Future<String?> importBackup() async {
    final m = await _call<Map<dynamic, dynamic>>('importBackup');
    return m?['message']?.toString();
  }

  Future<Map<String, dynamic>> getDiagnostics() async {
    final m = await _call<Map<dynamic, dynamic>>('getDiagnostics');
    if (m == null) return const {};
    return m.map((k, v) => MapEntry(k.toString(), v));
  }
}

// ---- Riverpod providers ----

final haloBridgeProvider = Provider<HaloBridge>((ref) => HaloBridge());

final capabilitiesProvider = FutureProvider<DeviceCapabilities>((ref) async {
  try {
    return await ref.watch(haloBridgeProvider).getCapabilities();
  } catch (_) {
    return DeviceCapabilities.unavailable;
  }
});

final callSnapshotsProvider = StreamProvider<List<CallSnapshot>>((ref) {
  return ref.watch(haloBridgeProvider).watchCalls();
});

class SettingsNotifier extends Notifier<AppSettings> {
  @override
  AppSettings build() => const AppSettings();

  HaloBridge get _bridge => ref.read(haloBridgeProvider);

  Future<void> load() async {
    try {
      state = await _bridge.getSettings();
    } catch (_) {
      // Keep defaults; native bridge may be absent in preview.
    }
  }

  Future<void> update(AppSettings next) async {
    state = next;
    await _persist(next);
  }

  Future<void> _persist(AppSettings s) async {
    try {
      await _bridge.saveSetting('themeMode', s.themeMode);
      await _bridge.saveSetting('glassIntensity', s.glassIntensity.toString());
      await _bridge.saveSetting('reduceMotion', s.reduceMotion.toString());
      await _bridge.saveSetting('haptics', s.haptics.toString());
      await _bridge.saveSetting('lockPrivacy', s.lockPrivacy);
      await _bridge.saveSetting('defaultAccountId', s.defaultAccountId);
      await _bridge.saveSetting('speedDial', jsonEncode(s.speedDial));
      await _bridge.saveSetting('layout', s.layout);
    } catch (_) {}
  }

  Future<void> setSpeedDial(String digit, String? number) async {
    final nextMap = Map<String, String>.from(state.speedDial);
    if (number == null || number.isEmpty) {
      nextMap.remove(digit);
    } else {
      nextMap[digit] = number;
    }
    await update(state.copyWith(speedDial: nextMap));
  }
}

final settingsProvider = NotifierProvider<SettingsNotifier, AppSettings>(
  SettingsNotifier.new,
);
