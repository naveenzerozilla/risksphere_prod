import 'package:flutter/foundation.dart';

class AiBalance {
  final double leftCredits;
  final double totalCredits;
  final int leftTokens;
  final bool lowBalance;
  final bool exhausted;
  final bool canChat;

  const AiBalance({
    this.leftCredits = 0.0,
    this.totalCredits = 0.0,
    this.leftTokens = 0,
    this.lowBalance = false,
    this.exhausted = false,
    this.canChat = true,
  });

  factory AiBalance.fromJson(Map<String, dynamic> json) {
    final leftCreds = (json['left_credits'] as num?)?.toDouble() ?? 0.0;
    final totalCreds = (json['total_credits'] as num?)?.toDouble() ?? 0.0;
    final tokens = (json['left_tokens'] as num?)?.toInt() ?? (leftCreds * 1000).round();
    final isExhausted = leftCreds <= 0 && tokens <= 0;
    final isLow = json['low_balance'] == true || (totalCreds > 0 && leftCreds < (totalCreds * 0.1));
    final can = json['can_chat'] == true || json['can_chat'] == null;

    return AiBalance(
      leftCredits: leftCreds,
      totalCredits: totalCreds,
      leftTokens: tokens,
      lowBalance: isLow,
      exhausted: isExhausted,
      canChat: can,
    );
  }

  factory AiBalance.fromClaims(Map<String, dynamic>? aiAssistantMap) {
    if (aiAssistantMap == null || aiAssistantMap.isEmpty) {
      return const AiBalance();
    }
    return AiBalance.fromJson(aiAssistantMap);
  }

  Map<String, dynamic> toJson() => {
        'left_credits': leftCredits,
        'total_credits': totalCredits,
        'left_tokens': leftTokens,
        'low_balance': lowBalance,
        'exhausted': exhausted,
        'can_chat': canChat,
      };

  String get formattedTokens {
    if (leftTokens >= 1000000) {
      return '${(leftTokens / 1000000).toStringAsFixed(1)}M';
    } else if (leftTokens >= 1000) {
      return '${(leftTokens / 1000).toStringAsFixed(0)}K';
    }
    return '$leftTokens';
  }
}

class TokenUsage {
  final int billedTokens;
  final double creditsCharged;
  final bool free;
  final int inputTokens;
  final int outputTokens;
  final int totalTokens;
  final double? leftCredits;
  final int? leftTokens;
  final String? usageId;

  const TokenUsage({
    this.billedTokens = 0,
    this.creditsCharged = 0.0,
    this.free = false,
    this.inputTokens = 0,
    this.outputTokens = 0,
    this.totalTokens = 0,
    this.leftCredits,
    this.leftTokens,
    this.usageId,
  });

  factory TokenUsage.fromJson(Map<String, dynamic> json) {
    return TokenUsage(
      billedTokens: (json['billed_tokens'] as num?)?.toInt() ?? 0,
      creditsCharged: (json['credits_charged'] as num?)?.toDouble() ?? 0.0,
      free: json['free'] == true,
      inputTokens: (json['input_tokens'] as num?)?.toInt() ?? 0,
      outputTokens: (json['output_tokens'] as num?)?.toInt() ?? 0,
      totalTokens: (json['total_tokens'] as num?)?.toInt() ?? 0,
      leftCredits: (json['left_credits'] as num?)?.toDouble(),
      leftTokens: (json['left_tokens'] as num?)?.toInt(),
      usageId: json['usage_id']?.toString(),
    );
  }
}

class OverallUsage {
  final int inputTokens;
  final int outputTokens;
  final int totalTokens;

  const OverallUsage({
    this.inputTokens = 0,
    this.outputTokens = 0,
    this.totalTokens = 0,
  });

  factory OverallUsage.fromJson(Map<String, dynamic> json) {
    return OverallUsage(
      inputTokens: (json['input_tokens'] as num?)?.toInt() ?? 0,
      outputTokens: (json['output_tokens'] as num?)?.toInt() ?? 0,
      totalTokens: (json['total_tokens'] as num?)?.toInt() ?? 0,
    );
  }
}

class ChatWidgetData {
  final String type;
  final Map<String, dynamic> data;

  const ChatWidgetData({
    required this.type,
    required this.data,
  });

  factory ChatWidgetData.fromJson(Map<String, dynamic> json) {
    return ChatWidgetData(
      type: json['type']?.toString() ?? 'unknown',
      data: (json['data'] is Map) ? Map<String, dynamic>.from(json['data']) : <String, dynamic>{},
    );
  }
}

class ChatMessage {
  final String id;
  final String text;
  final bool isBot;
  final DateTime timestamp;
  final String? displayTime;
  final List<ChatWidgetData> widgets;
  final TokenUsage? usage;
  final bool isSystem;
  final String? draftId;

  ChatMessage({
    required this.id,
    required this.text,
    required this.isBot,
    required this.timestamp,
    this.displayTime,
    this.widgets = const [],
    this.usage,
    this.isSystem = false,
    this.draftId,
  });

  factory ChatMessage.fromJson(Map<String, dynamic> json) {
    final sender = json['sender']?.toString().toLowerCase() ?? json['role']?.toString().toLowerCase();
    final isBot = json['isBot'] == true || sender == 'bot' || sender == 'assistant';
    final isSystem = json['isSystem'] == true || sender == 'system';

    final rawWidgets = json['widgets'];
    final List<ChatWidgetData> parsedWidgets = [];
    if (rawWidgets is List) {
      for (final w in rawWidgets) {
        if (w is Map) {
          parsedWidgets.add(ChatWidgetData.fromJson(Map<String, dynamic>.from(w)));
        }
      }
    } else if (json['widget'] is Map) {
      final w = json['widget'] as Map;
      parsedWidgets.add(ChatWidgetData.fromJson(Map<String, dynamic>.from(w)));
    }

    final rawTs = json['timestamp']?.toString();
    DateTime parsedDt = DateTime.now();
    String? dispTime;

    if (rawTs != null && rawTs.isNotEmpty) {
      final dt = DateTime.tryParse(rawTs);
      if (dt != null) {
        parsedDt = dt;
      } else {
        dispTime = rawTs;
      }
    }

    return ChatMessage(
      id: json['id']?.toString() ?? DateTime.now().millisecondsSinceEpoch.toString(),
      text: json['text']?.toString() ?? json['message']?.toString() ?? '',
      isBot: isBot,
      timestamp: parsedDt,
      displayTime: dispTime,
      widgets: parsedWidgets,
      usage: json['usage'] is Map ? TokenUsage.fromJson(Map<String, dynamic>.from(json['usage'])) : null,
      isSystem: isSystem,
      draftId: json['draft_id']?.toString(),
    );
  }
}

class ConversationSession {
  final String conversationId;
  final String? sessionId;
  final String? createTime;
  final String? updateTime;
  final int turnCount;
  final int inputTokens;
  final int outputTokens;
  final int totalTokens;

  const ConversationSession({
    required this.conversationId,
    this.sessionId,
    this.createTime,
    this.updateTime,
    this.turnCount = 0,
    this.inputTokens = 0,
    this.outputTokens = 0,
    this.totalTokens = 0,
  });

  factory ConversationSession.fromJson(Map<String, dynamic> json) {
    return ConversationSession(
      conversationId: json['conversation_id']?.toString() ?? json['session_id']?.toString() ?? '',
      sessionId: json['session_id']?.toString(),
      createTime: json['create_time']?.toString(),
      updateTime: json['update_time']?.toString(),
      turnCount: (json['turn_count'] as num?)?.toInt() ?? 0,
      inputTokens: (json['input_tokens'] as num?)?.toInt() ?? 0,
      outputTokens: (json['output_tokens'] as num?)?.toInt() ?? 0,
      totalTokens: (json['total_tokens'] as num?)?.toInt() ?? 0,
    );
  }

  String get formattedTotalTokens {
    if (totalTokens >= 1000000) {
      return '${(totalTokens / 1000000).toStringAsFixed(1)}M tokens';
    } else if (totalTokens >= 1000) {
      return '${(totalTokens / 1000).toStringAsFixed(1)}K tokens';
    }
    return '$totalTokens tokens';
  }

  String get formattedCreateTime {
    if (createTime == null || createTime!.isEmpty) return '';
    final dt = DateTime.tryParse(createTime!);
    if (dt == null) return createTime!;
    final months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    final hour = dt.hour.toString().padLeft(2, '0');
    final minute = dt.minute.toString().padLeft(2, '0');
    return '${months[dt.month - 1]} ${dt.day}, $hour:$minute';
  }
}

class AgentChatResponse {
  final String text;
  final List<ChatWidgetData> widgets;
  final bool sessionEnded;
  final String? draftId;
  final bool locationUpdated;
  final String? navigateTo;
  final TokenUsage? usage;
  final String? error;
  final int statusCode;

  const AgentChatResponse({
    required this.text,
    this.widgets = const [],
    this.sessionEnded = false,
    this.draftId,
    this.locationUpdated = false,
    this.navigateTo,
    this.usage,
    this.error,
    this.statusCode = 200,
  });

  factory AgentChatResponse.fromJson(Map<String, dynamic> json, {int statusCode = 200}) {
    final rawWidgets = json['widgets'];
    final List<ChatWidgetData> parsedWidgets = [];
    if (rawWidgets is List) {
      for (final w in rawWidgets) {
        if (w is Map) {
          parsedWidgets.add(ChatWidgetData.fromJson(Map<String, dynamic>.from(w)));
        }
      }
    } else if (json['widget'] is Map) {
      parsedWidgets.add(ChatWidgetData.fromJson(Map<String, dynamic>.from(json['widget'])));
    }

    return AgentChatResponse(
      text: json['text']?.toString() ?? '',
      widgets: parsedWidgets,
      sessionEnded: json['session_ended'] == true,
      draftId: json['draft_id']?.toString(),
      locationUpdated: json['location_updated'] == true,
      navigateTo: json['navigate_to']?.toString(),
      usage: json['usage'] is Map ? TokenUsage.fromJson(Map<String, dynamic>.from(json['usage'])) : null,
      error: json['error']?.toString(),
      statusCode: statusCode,
    );
  }
}
