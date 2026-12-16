import 'package:flutter/foundation.dart';
import '../screens/chatbot/chat_models.dart';

class AiUsageProvider extends ChangeNotifier {
  AiBalance _balance = const AiBalance();

  AiBalance get balance => _balance;
  bool get exhausted => _balance.exhausted;
  bool get lowBalance => _balance.lowBalance;

  void setFromClaims(Map<String, dynamic>? rawMap) {
    if (rawMap == null || rawMap.isEmpty) return;
    Map<String, dynamic> targetMap = rawMap;
    if (rawMap['ai_assistant'] is Map) {
      targetMap = Map<String, dynamic>.from(rawMap['ai_assistant']);
    } else if (rawMap['data'] is Map && rawMap['data']['ai_assistant'] is Map) {
      targetMap = Map<String, dynamic>.from(rawMap['data']['ai_assistant']);
    }

    // Do not overwrite balance if map does not contain left_credits or left_tokens
    if (!targetMap.containsKey('left_credits') && !targetMap.containsKey('left_tokens')) {
      return;
    }

    _balance = AiBalance.fromJson(targetMap);
    notifyListeners();
  }

  void setFromChatReply(TokenUsage? usage) {
    if (usage == null) return;
    final leftCreds = usage.leftCredits ?? _balance.leftCredits;
    final leftTokens = usage.leftTokens ?? (leftCreds * 1000).round();
    final isExhausted = leftCreds <= 0 && leftTokens <= 0;

    _balance = AiBalance(
      leftCredits: leftCreds,
      totalCredits: _balance.totalCredits,
      leftTokens: leftTokens,
      lowBalance: _balance.totalCredits > 0 && leftCreds < (_balance.totalCredits * 0.1),
      exhausted: isExhausted,
      canChat: !isExhausted,
    );
    notifyListeners();
  }

  void markExhausted() {
    _balance = const AiBalance(
      leftCredits: 0,
      totalCredits: 0,
      leftTokens: 0,
      lowBalance: false,
      exhausted: true,
      canChat: false,
    );
    notifyListeners();
  }

  void reset() {
    _balance = const AiBalance();
    notifyListeners();
  }
}
