import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;

import 'guest_session.dart';

class AiAccount {
  static const endpoint = String.fromEnvironment('AI_BACKEND_URL');
  static const _authOptions = String.fromEnvironment('AI_FIREBASE_OPTIONS');
  static const _googleClient = String.fromEnvironment('AI_GOOGLE_CLIENT_ID');
  static const _googleServerClient = String.fromEnvironment(
    'AI_GOOGLE_SERVER_CLIENT_ID',
  );
  static const _appleAndroidEnabled = bool.fromEnvironment(
    'AI_APPLE_ANDROID_ENABLED',
  );
  static const _appleEnabled = bool.fromEnvironment('AI_APPLE_ENABLED');

  static bool get offersApple =>
      _appleEnabled &&
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.iOS ||
          (defaultTargetPlatform == TargetPlatform.android &&
              _appleAndroidEnabled));

  static Future<FirebaseAuth>? _initialization;
  static Future<void>? _googleInitialization;

  static Future<FirebaseAuth> get auth => _initialization ??= _initializeAuth();

  static Future<bool> hasSession() async {
    if (endpoint.isEmpty) return false;
    final session = await auth;
    return await session.authStateChanges().first != null;
  }

  static Stream<String?> subscriptionUserIds() async* {
    if (GuestSession.enabled) {
      yield* GuestSession.userIds();
      return;
    }
    if (endpoint.isEmpty) return;
    final session = await auth;
    yield* session.authStateChanges().map((user) => user?.uid).distinct();
  }

  static Future<Map<String, dynamic>> fetchAccount(String userId) =>
      _request(userId, '/account');

  static Future<Map<String, dynamic>> redeemPlaySubscription(
    String userId,
    String purchaseToken,
  ) => _request(
    userId,
    '/subscriptions/play/redeem',
    purchaseToken: purchaseToken,
  );

  static Future<Map<String, dynamic>> _request(
    String userId,
    String path, {
    String? purchaseToken,
  }) async {
    final base = Uri.parse(endpoint);
    final localDebug =
        kDebugMode &&
        {'10.0.2.2', '127.0.0.1', 'localhost'}.contains(base.host);
    if (base.host.isEmpty ||
        (base.scheme != 'https' && !(localDebug && base.scheme == 'http'))) {
      throw const FormatException('backend_url');
    }
    final String? token;
    if (GuestSession.enabled) {
      final guest = await GuestSession.connect();
      token = guest.userId == userId ? guest.bearer : null;
    } else {
      final user = (await auth).currentUser;
      token = user?.uid == userId ? await user?.getIdToken() : null;
    }
    if (token == null) throw const FormatException('sign_in_required');
    final url = base.replace(
      path: base.path.replaceFirst(RegExp(r'/$'), '') + path,
    );
    final headers = {'Authorization': 'Bearer $token'};
    final response =
        await (purchaseToken == null
                ? http.get(url, headers: headers)
                : http.post(
                    url,
                    headers: {...headers, 'Content-Type': 'application/json'},
                    body: jsonEncode({'purchaseToken': purchaseToken}),
                  ))
            .timeout(const Duration(seconds: 24));
    if (response.statusCode != 200) {
      throw const FormatException('account_unavailable');
    }
    return jsonDecode(response.body) as Map<String, dynamic>;
  }

  static Future<FirebaseAuth> _initializeAuth() async {
    if (_authOptions.isEmpty) {
      throw const FormatException('auth_not_configured');
    }
    final json = jsonDecode(_authOptions) as Map<String, dynamic>;
    final app = await Firebase.initializeApp(
      name: 'ai-account',
      options: FirebaseOptions(
        apiKey: json['apiKey'] as String,
        appId: json['appId'] as String,
        messagingSenderId: json['messagingSenderId'] as String,
        projectId: json['projectId'] as String,
        authDomain: json['authDomain'] as String?,
      ),
    );
    return FirebaseAuth.instanceFor(app: app);
  }

  static Future<OAuthCredential> _googleCredential() async {
    final google = GoogleSignIn.instance;
    await (_googleInitialization ??= google.initialize(
      clientId: _googleClient.isEmpty ? null : _googleClient,
      serverClientId: _googleServerClient.isEmpty ? null : _googleServerClient,
    ));
    final account = await google.authenticate();
    final token = account.authentication.idToken;
    if (token == null) throw const FormatException('google_token_missing');
    return GoogleAuthProvider.credential(idToken: token);
  }

  static Future<void> signIn({required bool apple}) async {
    final session = await auth;
    if (kIsWeb) {
      await session.signInWithPopup(
        apple ? AppleAuthProvider() : GoogleAuthProvider(),
      );
    } else if (apple) {
      await session.signInWithProvider(AppleAuthProvider());
    } else {
      await session.signInWithCredential(await _googleCredential());
    }
  }

  static Future<bool> reauthenticateForDeletion() async {
    final session = await auth;
    final user = session.currentUser;
    if (user == null) throw const FormatException('sign_in_required');
    final token = await user.getIdTokenResult();
    final apple = token.signInProvider == 'apple.com';
    if (apple) {
      final provider = AppleAuthProvider();
      final credential = kIsWeb
          ? await user.reauthenticateWithPopup(provider)
          : await user.reauthenticateWithProvider(provider);
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
        final code = credential.additionalUserInfo?.authorizationCode;
        if (code == null) throw const FormatException('apple_code_missing');
        await session.revokeTokenWithAuthorizationCode(code);
      } else {
        final accessToken =
            (credential.credential as OAuthCredential?)?.accessToken;
        if (accessToken == null) {
          throw const FormatException('apple_token_missing');
        }
        await session.revokeAccessToken(accessToken);
      }
    } else if (kIsWeb) {
      await user.reauthenticateWithPopup(GoogleAuthProvider());
    } else {
      await user.reauthenticateWithCredential(await _googleCredential());
    }
    await user.getIdToken(true);
    return apple;
  }

  static Future<void> signOut({bool disconnectGoogle = false}) async {
    await (await auth).signOut();
    if (_googleInitialization != null) {
      try {
        if (disconnectGoogle) {
          await GoogleSignIn.instance.disconnect();
        } else {
          await GoogleSignIn.instance.signOut();
        }
      } on GoogleSignInException {
        // The Firebase session is already closed.
      }
    }
  }
}
