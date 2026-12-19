/// Typed DTOs for the Halo platform bridge (spec §8).
/// All parsing is defensive: missing/null fields fall back to safe defaults,
/// never to fabricated values.
library;

import 'dart:convert';

class RecordingCapabilities {
  final String state; // unavailable | unknown | authorizedReady | recording | stopped
  final bool manual;
  final bool automatic;
  final List<String> routesSupported;
  final bool consentRequired;
  final bool announcementRequired;
  final String providerName;
  final String? reasonUnavailable;

  const RecordingCapabilities({
    required this.state,
    this.manual = false,
    this.automatic = false,
    this.routesSupported = const [],
    this.consentRequired = true,
    this.announcementRequired = true,
    this.providerName = 'none',
    this.reasonUnavailable,
  });

  bool get isUnavailable => state == 'unavailable' || !manual && !automatic;

  factory RecordingCapabilities.fromMap(Map<dynamic, dynamic> m) =>
      RecordingCapabilities(
        state: m['state']?.toString() ?? 'unknown',
        manual: m['manual'] == true,
        automatic: m['automatic'] == true,
        routesSupported: _stringList(m['routesSupported']),
        consentRequired: m['consentRequired'] != false,
        announcementRequired: m['announcementRequired'] != false,
        providerName: m['providerName']?.toString() ?? 'none',
        reasonUnavailable: m['reasonUnavailable']?.toString(),
      );
}

class DeviceCapabilities {
  final int apiLevel;
  final String manufacturer;
  final String model;
  final String brand;
  final String osRelease;
  final bool roleAvailable;
  final bool roleHeld;
  final bool screeningAvailable;
  final bool screeningHeld;
  final bool hasCallPhone;
  final bool hasReadContacts;
  final bool hasWriteContacts;
  final bool hasReadCallLog;
  final bool hasPostNotifications;
  final bool canUseFullScreenIntent;
  final bool vaultAvailable;
  final bool segmentationAvailable;
  final RecordingCapabilities recording;

  const DeviceCapabilities({
    required this.apiLevel,
    this.manufacturer = '',
    this.model = '',
    this.brand = '',
    this.osRelease = '',
    this.roleAvailable = false,
    this.roleHeld = false,
    this.screeningAvailable = false,
    this.screeningHeld = false,
    this.hasCallPhone = false,
    this.hasReadContacts = false,
    this.hasWriteContacts = false,
    this.hasReadCallLog = false,
    this.hasPostNotifications = false,
    this.canUseFullScreenIntent = false,
    this.vaultAvailable = false,
    this.segmentationAvailable = false,
    this.recording = const RecordingCapabilities(state: 'unknown'),
  });

  factory DeviceCapabilities.fromMap(Map<dynamic, dynamic> m) =>
      DeviceCapabilities(
        apiLevel: (m['apiLevel'] as num?)?.toInt() ?? 0,
        manufacturer: m['manufacturer']?.toString() ?? '',
        model: m['model']?.toString() ?? '',
        brand: m['brand']?.toString() ?? '',
        osRelease: m['osRelease']?.toString() ?? '',
        roleAvailable: m['roleAvailable'] == true,
        roleHeld: m['roleHeld'] == true,
        screeningAvailable: m['screeningAvailable'] == true,
        screeningHeld: m['screeningHeld'] == true,
        hasCallPhone: m['hasCallPhone'] == true,
        hasReadContacts: m['hasReadContacts'] == true,
        hasWriteContacts: m['hasWriteContacts'] == true,
        hasReadCallLog: m['hasReadCallLog'] == true,
        hasPostNotifications: m['hasPostNotifications'] == true,
        canUseFullScreenIntent: m['canUseFullScreenIntent'] == true,
        vaultAvailable: m['vaultAvailable'] == true,
        segmentationAvailable: m['segmentationAvailable'] == true,
        recording: m['recording'] is Map
            ? RecordingCapabilities.fromMap(m['recording'] as Map)
            : const RecordingCapabilities(state: 'unknown'),
      );

  static const unavailable = DeviceCapabilities(apiLevel: 0);
}

class CallSnapshot {
  final String sessionId;
  final String state;
  final String? number;
  final String? callerLabel;
  final String direction; // incoming | outgoing | unknown
  final bool isEmergency;
  final int connectTimeMillis;
  final List<String> capabilities;
  final bool canHold;
  final bool canMerge;
  final bool canSwap;
  final bool canConference;
  final bool isConferenceParent;
  final String? parentSessionId;
  final String? accountId;
  final String? accountLabel;
  final bool isMuted;
  final String audioRoute;
  final int revision;

  const CallSnapshot({
    required this.sessionId,
    required this.state,
    this.number,
    this.callerLabel,
    this.direction = 'unknown',
    this.isEmergency = false,
    this.connectTimeMillis = 0,
    this.capabilities = const [],
    this.canHold = false,
    this.canMerge = false,
    this.canSwap = false,
    this.canConference = false,
    this.isConferenceParent = false,
    this.parentSessionId,
    this.accountId,
    this.accountLabel,
    this.isMuted = false,
    this.audioRoute = 'unknown',
    this.revision = 0,
  });

  String get displayName => callerLabel ?? number ?? 'Unknown caller';
  bool get isRinging => state == 'ringing' || state == 'new';
  bool get isLive => state != 'disconnected' && state != 'idle';
  bool get isActive => state == 'active';

  /// Elapsed connected time. Telecom connectTime is epoch wall-clock; the
  /// native UI is authoritative — this mirrors it for the Flutter preview.
  Duration elapsed([DateTime? now]) {
    if (connectTimeMillis <= 0) return Duration.zero;
    final current = now ?? DateTime.now();
    final diff = current.millisecondsSinceEpoch - connectTimeMillis;
    return diff > 0 ? Duration(milliseconds: diff) : Duration.zero;
  }

  factory CallSnapshot.fromMap(Map<dynamic, dynamic> m) => CallSnapshot(
        sessionId: m['sessionId']?.toString() ?? '',
        state: m['state']?.toString() ?? 'unknown',
        number: m['number']?.toString(),
        callerLabel: m['callerLabel']?.toString(),
        direction: m['direction']?.toString() ?? 'unknown',
        isEmergency: m['isEmergency'] == true,
        connectTimeMillis: (m['connectTimeMillis'] as num?)?.toInt() ?? 0,
        capabilities: _stringList(m['capabilities']),
        canHold: m['canHold'] == true,
        canMerge: m['canMerge'] == true,
        canSwap: m['canSwap'] == true,
        canConference: m['canConference'] == true,
        isConferenceParent: m['isConferenceParent'] == true,
        parentSessionId: m['parentSessionId']?.toString(),
        accountId: m['accountId']?.toString(),
        accountLabel: m['accountLabel']?.toString(),
        isMuted: m['isMuted'] == true,
        audioRoute: m['audioRoute']?.toString() ?? 'unknown',
        revision: (m['revision'] as num?)?.toInt() ?? 0,
      );
}

class PhoneAccount {
  final String id;
  final String label;
  final bool isEnabled;
  final bool isVideoCapable;
  const PhoneAccount(
      {required this.id,
      required this.label,
      this.isEnabled = true,
      this.isVideoCapable = false});
  factory PhoneAccount.fromMap(Map<dynamic, dynamic> m) => PhoneAccount(
        id: m['id']?.toString() ?? '',
        label: m['label']?.toString() ?? 'SIM',
        isEnabled: m['isEnabled'] != false,
        isVideoCapable: m['isVideoCapable'] == true,
      );
}

class AudioEndpoint {
  final String id;
  final String name;
  final String type;
  final bool isCurrent;
  const AudioEndpoint(
      {required this.id,
      required this.name,
      this.type = 'unknown',
      this.isCurrent = false});
  factory AudioEndpoint.fromMap(Map<dynamic, dynamic> m) => AudioEndpoint(
        id: m['id']?.toString() ?? '',
        name: m['name']?.toString() ?? 'Audio',
        type: m['type']?.toString() ?? 'unknown',
        isCurrent: m['isCurrent'] == true,
      );
}

class Contact {
  final String id;
  final String lookupKey;
  final String displayName;
  final List<String> numbers;
  final List<String> labels;
  final String? photoUri;
  final bool isFavorite;
  const Contact({
    required this.id,
    required this.lookupKey,
    required this.displayName,
    this.numbers = const [],
    this.labels = const [],
    this.photoUri,
    this.isFavorite = false,
  });
  factory Contact.fromMap(Map<dynamic, dynamic> m) => Contact(
        id: m['id']?.toString() ?? '',
        lookupKey: m['lookupKey']?.toString() ?? '',
        displayName: m['displayName']?.toString() ?? '',
        numbers: _stringList(m['numbers']),
        labels: _stringList(m['labels']),
        photoUri: m['photoUri']?.toString(),
        isFavorite: m['isFavorite'] == true,
      );
}

class CallLogEntry {
  final String id;
  final String number;
  final String? cachedName;
  final String type; // incoming|outgoing|missed|rejected|blocked|voicemail|unknown
  final DateTime date;
  final int durationSeconds;
  final String? phoneAccountId;
  const CallLogEntry({
    required this.id,
    required this.number,
    this.cachedName,
    this.type = 'unknown',
    required this.date,
    this.durationSeconds = 0,
    this.phoneAccountId,
  });
  String get displayName => cachedName ?? number;
  factory CallLogEntry.fromMap(Map<dynamic, dynamic> m) => CallLogEntry(
        id: m['id']?.toString() ?? '',
        number: m['number']?.toString() ?? '',
        cachedName: m['cachedName']?.toString(),
        type: m['type']?.toString() ?? 'unknown',
        date: DateTime.fromMillisecondsSinceEpoch(
            (m['dateMillis'] as num?)?.toInt() ?? 0),
        durationSeconds: (m['durationSeconds'] as num?)?.toInt() ?? 0,
        phoneAccountId: m['phoneAccountId']?.toString(),
      );
}

class ContactPref {
  final String id;
  final String? lookupKey;
  final List<String> numbers;
  final int? favoriteRank;
  final String? preferredAccount;
  final String? ringtoneRef;
  final String? activePosterId;
  final bool blocked;
  const ContactPref({
    required this.id,
    this.lookupKey,
    this.numbers = const [],
    this.favoriteRank,
    this.preferredAccount,
    this.ringtoneRef,
    this.activePosterId,
    this.blocked = false,
  });
  factory ContactPref.fromMap(Map<dynamic, dynamic> m) => ContactPref(
        id: m['id']?.toString() ?? '',
        lookupKey: m['lookupKey']?.toString(),
        numbers: _stringList(m['numbers']),
        favoriteRank: (m['favoriteRank'] as num?)?.toInt(),
        preferredAccount: m['preferredAccount']?.toString(),
        ringtoneRef: m['ringtoneRef']?.toString(),
        activePosterId: m['activePosterId']?.toString(),
        blocked: m['blocked'] == true,
      );
}

class RecordingItem {
  final String id;
  final String fileName;
  final String? contactLabel;
  final DateTime date;
  final int durationMs;
  final int sizeBytes;
  final String provider;
  final String sourceType;
  const RecordingItem({
    required this.id,
    required this.fileName,
    this.contactLabel,
    required this.date,
    this.durationMs = 0,
    this.sizeBytes = 0,
    this.provider = 'import',
    this.sourceType = 'imported',
  });
  factory RecordingItem.fromMap(Map<dynamic, dynamic> m) => RecordingItem(
        id: m['id']?.toString() ?? '',
        fileName: m['fileName']?.toString() ?? 'recording',
        contactLabel: m['contactLabel']?.toString(),
        date: DateTime.fromMillisecondsSinceEpoch(
            (m['dateMillis'] as num?)?.toInt() ?? 0),
        durationMs: (m['durationMs'] as num?)?.toInt() ?? 0,
        sizeBytes: (m['sizeBytes'] as num?)?.toInt() ?? 0,
        provider: m['provider']?.toString() ?? 'import',
        sourceType: m['sourceType']?.toString() ?? 'imported',
      );
}

class AppSettings {
  final String themeMode; // system | light | dark | amoled
  final double glassIntensity; // 0..1
  final bool reduceMotion;
  final bool haptics;
  final String lockPrivacy; // full | nameOnly | generic
  final String? defaultAccountId;
  final Map<String, String> speedDial;
  final String layout; // classic | unified

  const AppSettings({
    this.themeMode = 'system',
    this.glassIntensity = 0.6,
    this.reduceMotion = false,
    this.haptics = true,
    this.lockPrivacy = 'full',
    this.defaultAccountId,
    this.speedDial = const {},
    this.layout = 'unified',
  });

  AppSettings copyWith({
    String? themeMode,
    double? glassIntensity,
    bool? reduceMotion,
    bool? haptics,
    String? lockPrivacy,
    String? defaultAccountId,
    bool clearDefaultAccount = false,
    Map<String, String>? speedDial,
    String? layout,
  }) =>
      AppSettings(
        themeMode: themeMode ?? this.themeMode,
        glassIntensity: glassIntensity ?? this.glassIntensity,
        reduceMotion: reduceMotion ?? this.reduceMotion,
        haptics: haptics ?? this.haptics,
        lockPrivacy: lockPrivacy ?? this.lockPrivacy,
        defaultAccountId:
            clearDefaultAccount ? null : (defaultAccountId ?? this.defaultAccountId),
        speedDial: speedDial ?? this.speedDial,
        layout: layout ?? this.layout,
      );

  factory AppSettings.fromMap(Map<dynamic, dynamic> m) {
    Map<String, String> speed = const {};
    final rawSpeed = m['speedDial'];
    if (rawSpeed is String && rawSpeed.isNotEmpty && rawSpeed != '{}') {
      try {
        final decoded = jsonDecode(rawSpeed);
        if (decoded is Map) {
          speed = decoded.map((k, v) => MapEntry(k.toString(), v.toString()));
        }
      } catch (_) {
        speed = const {};
      }
    }
    return AppSettings(
      themeMode: m['themeMode']?.toString() ?? 'system',
      glassIntensity: ((m['glassIntensity'] as num?)?.toDouble() ?? 0.6)
          .clamp(0.0, 1.0),
      reduceMotion: m['reduceMotion'] == true,
      haptics: m['haptics'] != false,
      lockPrivacy: m['lockPrivacy']?.toString() ?? 'full',
      defaultAccountId: m['defaultAccountId']?.toString(),
      speedDial: speed,
      layout: m['layout'] == 'classic' ? 'classic' : 'unified',
    );
  }
}

List<String> _stringList(Object? v) {
  if (v is List) return v.map((e) => e.toString()).toList();
  return const [];
}
