import 'dart:math';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ChatSessionManager {
  static const int sessionTtlMs = 30 * 60 * 1000; // 30 minutes

  static String _getUserUid() {
    return FirebaseAuth.instance.currentUser?.uid ?? 'anon';
  }

  static String _getConvKey() => 'riskbuddy_active_conv_v1:${_getUserUid()}';
  static String _getTsKey() => 'riskbuddy_active_conv_ts_v1:${_getUserUid()}';

  static String generateConversationId() {
    final timestamp = DateTime.now().millisecondsSinceEpoch.toRadixString(36);
    final random = Random();
    final randomStr = List.generate(8, (_) => random.nextInt(36).toRadixString(36)).join();
    return '$timestamp$randomStr';
  }

  static Future<String> getSharedConversationId() async {
    final prefs = await SharedPreferences.getInstance();
    final convKey = _getConvKey();
    final tsKey = _getTsKey();

    final existingId = prefs.getString(convKey);
    final lastActivity = prefs.getInt(tsKey) ?? 0;
    final now = DateTime.now().millisecondsSinceEpoch;

    if (existingId != null && existingId.isNotEmpty && (now - lastActivity) < sessionTtlMs) {
      return existingId;
    }

    final newId = generateConversationId();
    await prefs.setString(convKey, newId);
    await prefs.setInt(tsKey, now);
    return newId;
  }

  static Future<void> updateLastActivity() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_getTsKey(), DateTime.now().millisecondsSinceEpoch);
  }

  static Future<String> rotateSharedConversationId() async {
    final prefs = await SharedPreferences.getInstance();
    final newId = generateConversationId();
    await prefs.setString(_getConvKey(), newId);
    await prefs.setInt(_getTsKey(), DateTime.now().millisecondsSinceEpoch);
    return newId;
  }

  static Future<void> clearSession() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_getConvKey());
    await prefs.remove(_getTsKey());
  }
}
