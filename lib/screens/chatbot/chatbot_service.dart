import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';
import '../../providers/ai_usage_provider.dart';
import '../../utils/common_headers.dart';
import '../../utils/api_constants.dart';
import 'chat_models.dart';

class ChatbotService {
  static String get baseUrl => AppConstant.chatbotBaseURL;

  static String _resolveEndpoint(String? page) {
    if (page == 'sub_account' || page == 'location_list') {
      return '/chat_with_agent/sub_account';
    } else if (page == 'location_profile' || page == 'location') {
      return '/chat_with_agent';
    } else if (page == 'purchase' || page == 'purchase_license') {
      return '/chat_with_agent/purchase';
    } else if (page == 'payment-history' || page == 'payment_history') {
      return '/chat_with_agent/payment-history';
    } else if (page == 'monitoringsov' || page == 'monitoring-sov') {
      return '/chat_with_agent/monitoringsov';
    } else if (page == 'sovlist') {
      return '/chat_with_agent/sovlist';
    } else if (page == 'activity') {
      return '/chat_with_agent/activity';
    }
    return '/chat_with_agent/dashboard';
  }

  static Future<Map<String, dynamic>> fetchHistoryAndBalance({
    BuildContext? context,
    String? page,
    String? activeConversationId,
    String? subAccountId,
    String? locationId,
  }) async {
    try {
      final endpoint = _resolveEndpoint(page);
      final queryParams = <String, String>{
        'include_latest': 'true',
      };
      if (activeConversationId != null && activeConversationId.isNotEmpty) {
        queryParams['active_conversation_id'] = activeConversationId;
      }
      if (subAccountId != null && subAccountId.isNotEmpty) {
        queryParams['sub_account_id'] = subAccountId;
      }
      if (locationId != null && locationId.isNotEmpty) {
        queryParams['location_id'] = locationId;
      }

      final uri = Uri.parse('$baseUrl$endpoint').replace(queryParameters: queryParams);
      final headers = await CommonHeaders.createHeaders();
      headers['Content-Type'] = 'application/json';

      final response = await http.get(uri, headers: headers);
      if (response.statusCode == 200) {
        final resMap = json.decode(response.body) as Map<String, dynamic>;
        if (context != null && resMap.containsKey('ai_balance') && resMap['ai_balance'] is Map) {
          try {
            Provider.of<AiUsageProvider>(context, listen: false).setFromClaims(
              Map<String, dynamic>.from(resMap['ai_balance']),
            );
          } catch (_) {}
        }
        return resMap;
      }
    } catch (e) {
      debugPrint('Error fetching chat history: $e');
    }
    return {};
  }

  static Future<AgentChatResponse> sendMessage({
    BuildContext? context,
    required String message,
    required String conversationId,
    required String page,
    Map<String, dynamic>? extraContext,
    String? draftAction,
    String? draftId,
    String? fileName,
    String? rawText,
  }) async {
    try {
      final endpoint = _resolveEndpoint(page);
      final uri = Uri.parse('$baseUrl$endpoint');
      final headers = await CommonHeaders.createHeaders();
      headers['Content-Type'] = 'application/json';

      final contextPayload = <String, dynamic>{
        'page': page,
        ...?extraContext,
      };

      final payload = <String, dynamic>{
        'message': message,
        'conversation_id': conversationId,
        'context': contextPayload,
      };

      if (draftAction != null) payload['draft_action'] = draftAction;
      if (draftId != null) payload['draft_id'] = draftId;
      if (fileName != null) payload['file_name'] = fileName;
      if (rawText != null) payload['raw_text'] = rawText;

      final response = await http.post(
        uri,
        headers: headers,
        body: jsonEncode(payload),
      );

      final statusCode = response.statusCode;
      final bodyMap = json.decode(response.body) as Map<String, dynamic>;

      if (statusCode == 402) {
        if (context != null) {
          try {
            Provider.of<AiUsageProvider>(context, listen: false).markExhausted();
          } catch (_) {}
        }
        return AgentChatResponse(
          text: bodyMap['error']?.toString() ?? "You're out of AI tokens.",
          sessionEnded: false,
          error: 'ai_tokens_exhausted',
          statusCode: 402,
        );
      }

      final chatResponse = AgentChatResponse.fromJson(bodyMap, statusCode: statusCode);
      if (context != null && chatResponse.usage != null) {
        try {
          Provider.of<AiUsageProvider>(context, listen: false).setFromChatReply(chatResponse.usage);
        } catch (_) {}
      }

      return chatResponse;
    } catch (e) {
      debugPrint('Error sending chat message: $e');
      return AgentChatResponse(
        text: 'Sorry, I ran into an error connecting to RiskBuddy. Please try again.',
        error: e.toString(),
        statusCode: 500,
      );
    }
  }
}
