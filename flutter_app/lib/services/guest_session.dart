import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

typedef DeviceSession = ({String userId, String bearer});

class GuestSession {
  static const endpoint = String.fromEnvironment('AI_BACKEND_URL');
  static const _playProject = String.fromEnvironment(
    'PLAY_INTEGRITY_CLOUD_PROJECT_NUMBER',
  );
  static const _channel = MethodChannel('banknote_guide/platform');
  static const _sessionKey = 'ai_guest_session_v1';
  static const _installationKey = 'ai_guest_installation_v1';
  static final _changes = StreamController<String?>.broadcast(sync: true);
  static DeviceSession? _session;
  static Future<DeviceSession>? _connecting;

  static bool get isSupported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  static String? get userId => _session?.userId;

  static Stream<String?> userIds() async* {
    yield (await _readSaved())?.userId;
    yield* _changes.stream;
  }

  static Future<DeviceSession?> _readSaved() async {
    if (_session case final current?) return current;
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList(_sessionKey);
    if (raw == null || raw.length != 2) return null;
    return _session ??= (userId: raw[0], bearer: raw[1]);
  }

  static Future<DeviceSession> connect() =>
      _connecting ??= _connect().whenComplete(() => _connecting = null);

  static Future<DeviceSession> _connect() async {
    if (await _readSaved() case final saved?) return saved;
    final base = Uri.parse(endpoint);
    final localDebug =
        kDebugMode &&
        {'localhost', '127.0.0.1', '10.0.2.2'}.contains(base.host);
    if (base.host.isEmpty ||
        (base.scheme != 'https' && !(localDebug && base.scheme == 'http'))) {
      throw const FormatException('backend_url');
    }
    final prefs = await SharedPreferences.getInstance();
    final number = int.tryParse(_playProject);
    final proof = await _channel
        .invokeMapMethod<String, dynamic>('guestDeviceProof', {
          if (number != null) 'cloudProjectNumber': number,
        })
        .timeout(const Duration(seconds: 20));
    if (proof == null) throw const FormatException('guest_unavailable');
    if (proof['platform'] == 'ios') {
      var installation = prefs.getString(_installationKey);
      if (installation == null) {
        final random = Random.secure();
        installation = base64Url
            .encode(List.generate(32, (_) => random.nextInt(256)))
            .replaceAll('=', '');
        await prefs.setString(_installationKey, installation);
      }
      proof['installationId'] = installation;
    }
    final response = await http
        .post(
          base.replace(
            path: '${base.path.replaceFirst(RegExp(r'/$'), '')}/guest/session',
          ),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode(proof),
        )
        .timeout(const Duration(seconds: 25));
    final result = jsonDecode(response.body) as Map<String, dynamic>;
    if (response.statusCode != 200) throw FormatException('${result['error']}');
    final session = (
      userId: result['userId'] as String,
      bearer: result['bearer'] as String,
    );
    await prefs.setStringList(_sessionKey, [session.userId, session.bearer]);
    _session = session;
    _changes.add(session.userId);
    return session;
  }

  static Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_sessionKey);
    _session = null;
    _changes.add(null);
  }
}
