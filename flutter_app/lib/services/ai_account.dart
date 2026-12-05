import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'guest_session.dart';

class AiAccount {
  static const endpoint = GuestSession.endpoint;

  static Stream<String?> subscriptionUserIds() => GuestSession.userIds();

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

  static Future<Map<String, dynamic>> redeemAppleSubscription(
    String userId,
    String signedTransaction, {
    required bool restore,
  }) => _request(
    userId,
    '/subscriptions/apple/redeem',
    body: {'signedTransaction': signedTransaction, 'restore': restore},
  );

  static Future<Map<String, dynamic>> _request(
    String userId,
    String path, {
    String? purchaseToken,
    Map<String, dynamic>? body,
  }) async {
    final base = Uri.parse(endpoint);
    final localDebug =
        kDebugMode &&
        {'10.0.2.2', '127.0.0.1', 'localhost'}.contains(base.host);
    if (base.host.isEmpty ||
        (base.scheme != 'https' && !(localDebug && base.scheme == 'http'))) {
      throw const FormatException('backend_url');
    }
    final guest = await GuestSession.connect();
    if (guest.userId != userId) {
      throw const FormatException('guest_session_changed');
    }
    final url = base.replace(
      path: base.path.replaceFirst(RegExp(r'/$'), '') + path,
    );
    final headers = {'Authorization': 'Bearer ${guest.bearer}'};
    final response =
        await (purchaseToken == null && body == null
                ? http.get(url, headers: headers)
                : http.post(
                    url,
                    headers: {...headers, 'Content-Type': 'application/json'},
                    body: jsonEncode(body ?? {'purchaseToken': purchaseToken}),
                  ))
            .timeout(const Duration(seconds: 24));
    if (response.statusCode != 200) {
      throw const FormatException('account_unavailable');
    }
    return jsonDecode(response.body) as Map<String, dynamic>;
  }
}
