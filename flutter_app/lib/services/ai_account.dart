import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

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
