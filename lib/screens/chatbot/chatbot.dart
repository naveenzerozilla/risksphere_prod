import 'dart:convert';
import 'dart:math' as math;
import 'package:file_picker/file_picker.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:provider/provider.dart';

import '../../design_system/primitives/app_colors.dart';
import '../../providers/ai_usage_provider.dart';
import '../../providers/user_profile_provider.dart';
import '../../screens/payments/purchase_license.dart';
import '../../service/shared_preference_service.dart';

import 'chat_models.dart';
import 'chat_session_manager.dart';
import 'chat_widgets.dart';
import 'chatbot_service.dart';
import 'formatted_chat_text.dart';

class _ChatbotContent extends StatefulWidget {
  final String? locationId;
  final String? page;
  final String? monitoringSovId;
  final String? eventType;
  final String? accountId;
  final String? subAccountId;

  const _ChatbotContent({
    this.locationId,
    this.page,
    this.monitoringSovId,
    this.eventType,
    this.accountId,
    this.subAccountId,
  });

  @override
  State<_ChatbotContent> createState() => _ChatbotContentState();
}

class _ChatbotContentState extends State<_ChatbotContent> {
  final TextEditingController _controller = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  String _conversationId = '';
  bool _isInitialLoading = true;
  bool _isTyping = false;
  bool _hasText = false;
  bool _showHistory = false;
  bool _isHistoryLoading = false;

  AiBalance _localAiBalance = const AiBalance();
  OverallUsage _overallUsage = const OverallUsage();
  List<ChatMessage> _messages = [];
  List<ConversationSession> _historySessions = [];
  final Set<String> _uploadedFileKeys = {};
  String? _activeDraftId;

  AiBalance get _aiBalance {
    try {
      final providerBalance = Provider.of<AiUsageProvider>(context).balance;
      if (providerBalance.leftTokens > 0 || providerBalance.exhausted) {
        return providerBalance;
      }
    } catch (_) {}
    return _localAiBalance;
  }

  bool get _isFreeChatPage {
    final p = (widget.page ?? 'dashboard').toLowerCase();
    return p == 'purchase' ||
        p == 'purchase_license' ||
        p == 'payment-history' ||
        p == 'payment_history';
  }

  bool get _isBlocked => _aiBalance.exhausted && !_isFreeChatPage;

  bool get _showSuggestions =>
      _messages.where((m) => !m.isBot && !m.isSystem).isEmpty;

  @override
  void initState() {
    super.initState();
    _initChat();
    _controller.addListener(_onTextChanged);
  }

  void _onTextChanged() {
    final hasText = _controller.text.trim().isNotEmpty;
    if (hasText != _hasText) setState(() => _hasText = hasText);
  }

  @override
  void dispose() {
    _controller.removeListener(_onTextChanged);
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _initChat() async {
    setState(() => _isInitialLoading = true);
    final convId = await ChatSessionManager.getSharedConversationId();
    final cachedTokensStr = await SharedPreferenceService.getAiAssistantTokens();
    if (cachedTokensStr != null && cachedTokensStr.isNotEmpty) {
      final cachedTokens = int.tryParse(cachedTokensStr) ?? 0;
      if (cachedTokens > 0) {
        final initialBal = AiBalance(
          leftCredits: (cachedTokens / 1000),
          totalCredits: (cachedTokens / 1000),
          leftTokens: cachedTokens,
          exhausted: false,
          canChat: true,
        );
        setState(() {
          _localAiBalance = initialBal;
        });
        try {
          Provider.of<AiUsageProvider>(context, listen: false).setFromClaims({
            'left_credits': (cachedTokens / 1000),
            'total_credits': (cachedTokens / 1000),
            'left_tokens': cachedTokens,
          });
        } catch (_) {}
      }
    }
    setState(() => _conversationId = convId);
    await _loadInitialData(convId);
    if (mounted) {
      setState(() => _isInitialLoading = false);
    }
  }

  String _getWelcomeMessage() {
    String userName = '';
    try {
      final userProfile =
          Provider.of<UserProfileProvider>(context, listen: false);
      userName = userProfile.userData.name ??
          userProfile.userData.displayName ??
          FirebaseAuth.instance.currentUser?.displayName ??
          '';
    } catch (_) {
      userName = FirebaseAuth.instance.currentUser?.displayName ?? '';
    }
    userName = userName.trim();

    final greeting = userName.isNotEmpty
        ? "Hi $userName, I'm RiskBuddy."
        : "Hi, I'm RiskBuddy.";
    final p = (widget.page ?? 'dashboard').toLowerCase();

    if (p == 'purchase' || p == 'purchase_license') {
      return "$greeting I can explain the Basic Package, price any license by subscription type and location count, show the licenses you already own, and help with sharing locations.";
    } else if (p == 'payment-history' || p == 'payment_history') {
      return "$greeting I can summarise your payments, break down spend by license or period, and explain any transaction or invoice.";
    } else if (p == 'sovlist') {
      return "$greeting I can summarise your SOVs, rank them by hazard, geocode or data completeness score, show details and sharing for a specific SOV, and find locations that appear in more than one SOV.";
    } else if (p == 'sub_account' || p == 'location_list') {
      return "$greeting I can help you find locations, filter results, upload SOV files, and explain scores. Tell me what you're looking for and I'll assist.";
    } else if (p == 'location_profile' || p == 'location') {
      return "$greeting I can help with location details, media, and risk insights for this site. Ask about past incidents, scores, or how to improve safety.";
    } else if (p == 'monitoringsov' || p == 'monitoring-sov') {
      return "$greeting I can summarise your monitored events across Hurricane, Earthquake, Wildfire, and Climate, show event details, and list impacted locations for your monitoring SOV.";
    } else if (p == 'activity') {
      return "$greeting I can help summarize your team activities, score updates, or natural hazard alerts. What would you like to check?";
    }

    return "$greeting I'm your RiskSphere guide. Whether you're new to the platform or need step-by-step help, ask me anything—from high-level overviews of RiskSphere to detailed questions about SOVs, Locations, Hazard Scores, Event Monitoring, or Licenses.";
  }

  List<String> _getSuggestionChips() {
    final p = (widget.page ?? 'dashboard').toLowerCase();
    if (p == 'purchase' || p == 'purchase_license') {
      return [
        "Explain the Basic Package",
        "What licenses do I currently own?",
        "Compare Location Processing and Improvement packages",
      ];
    } else if (p == 'payment-history' || p == 'payment_history') {
      return [
        "Summarize my recent payments",
        "Show my spending breakdown",
        "Find transactions for this month",
      ];
    } else if (p == 'sovlist') {
      return [
        "Summarize my SOVs and portfolio risk",
        "Which of my SOVs have I shared?",
        "Which locations are common across my SOVs?",
      ];
    } else if (p == 'sub_account' || p == 'location_list') {
      return [
        "Tell me about my locations",
        "Top 5 best locations by Hazard Score",
        "Top 5 worst locations by Hazard Score",
      ];
    } else if (p == 'location_profile' || p == 'location') {
      return [
        "Tell me about this location",
        "What are the top risks for this location?",
        "How can I improve this location?",
      ];
    } else if (p == 'monitoringsov' || p == 'monitoring-sov') {
      return [
        "Summarize my monitored events and impacted locations",
        "Which event impacted the most locations?",
        "Show active wildfire events",
      ];
    }
    return [
      "What is RiskSphere and what can I do here?",
      "How do Hazard Scores work? Is score 1 high or low risk?",
      "Who uses RiskSphere and what problems does it solve?",
    ];
  }

  Future<void> _loadInitialData(String convId) async {
    final historyData = await ChatbotService.fetchHistoryAndBalance(
      context: context,
      page: widget.page,
      activeConversationId: convId,
      subAccountId: widget.subAccountId,
      locationId: widget.locationId,
    );

    if (!mounted) return;

    if (historyData.containsKey('ai_balance') &&
        historyData['ai_balance'] is Map) {
      final aiMap = Map<String, dynamic>.from(historyData['ai_balance']);
      if (aiMap.containsKey('left_credits') || aiMap.containsKey('left_tokens')) {
        final balanceObj = AiBalance.fromJson(aiMap);
        setState(() {
          _localAiBalance = balanceObj;
        });
        try {
          Provider.of<AiUsageProvider>(context, listen: false)
              .setFromClaims(aiMap);
        } catch (_) {}
      }
    }

    if (historyData.containsKey('overall_usage') &&
        historyData['overall_usage'] is Map) {
      setState(() {
        _overallUsage = OverallUsage.fromJson(
            Map<String, dynamic>.from(historyData['overall_usage']));
      });
    }

    if (historyData.containsKey('conversations') &&
        historyData['conversations'] is List) {
      final List<ConversationSession> sessions = [];
      for (final s in historyData['conversations']) {
        if (s is Map) {
          sessions
              .add(ConversationSession.fromJson(Map<String, dynamic>.from(s)));
        }
      }
      setState(() => _historySessions = sessions);
    }

    if (historyData.containsKey('latest') && historyData['latest'] is Map) {
      final latestMap = historyData['latest'] as Map;
      final rawMsgs = latestMap['messages'];
      if (rawMsgs is List && rawMsgs.isNotEmpty) {
        final List<ChatMessage> loaded = [];
        for (final m in rawMsgs) {
          if (m is Map) {
            loaded.add(ChatMessage.fromJson(Map<String, dynamic>.from(m)));
          }
        }
        setState(() => _messages = loaded);
        _scrollToBottom();
        return;
      }
    }

    if (_messages.isEmpty) {
      setState(() {
        _messages = [
          ChatMessage(
            id: 'welcome',
            text: _getWelcomeMessage(),
            isBot: true,
            timestamp: DateTime.now(),
          )
        ];
      });
    }
  }

  String _formatMessageTime(ChatMessage message) {
    if (message.displayTime != null && message.displayTime!.isNotEmpty) {
      return message.displayTime!;
    }
    final dt = message.timestamp;
    final hour = dt.hour.toString().padLeft(2, '0');
    final minute = dt.minute.toString().padLeft(2, '0');
    return "$hour:$minute";
  }

  Future<void> _sendMessageText(String text,
      {String? draftAction, String? fileName, String? rawText}) async {
    if (_isBlocked || text.trim().isEmpty) return;

    final userMessageText = text.trim();
    final userMsg = ChatMessage(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      text: userMessageText,
      isBot: false,
      timestamp: DateTime.now(),
    );

    setState(() {
      _messages.add(userMsg);
      _isTyping = true;
    });

    _controller.clear();
    _scrollToBottom();

    await ChatSessionManager.updateLastActivity();

    String userName = '';
    try {
      final userProfile =
          Provider.of<UserProfileProvider>(context, listen: false);
      userName = userProfile.userData.name ??
          userProfile.userData.displayName ??
          FirebaseAuth.instance.currentUser?.displayName ??
          '';
    } catch (_) {
      userName = FirebaseAuth.instance.currentUser?.displayName ?? '';
    }

    final extraContext = <String, dynamic>{
      'user_name': userName,
      'account_id': widget.accountId ?? '',
      'sub_account_id': widget.subAccountId ?? '',
      'location_id': widget.locationId ?? '',
      'monitoring_sov_id': widget.monitoringSovId ?? '',
      'event_type': widget.eventType ?? '',
    };

    final response = await ChatbotService.sendMessage(
      context: context,
      message: userMessageText,
      conversationId: _conversationId,
      page: widget.page ?? 'dashboard',
      extraContext: extraContext,
      draftAction: draftAction,
      draftId: _activeDraftId,
      fileName: fileName,
      rawText: rawText,
    );

    if (!mounted) return;

    setState(() {
      _isTyping = false;
    });

    if (response.statusCode == 402) {
      setState(() {
        _localAiBalance = const AiBalance(
          leftCredits: 0,
          leftTokens: 0,
          exhausted: true,
          lowBalance: false,
          canChat: false,
        );
      });
      return;
    }

    if (response.usage != null) {
      final u = response.usage!;
      setState(() {
        _localAiBalance = AiBalance(
          leftCredits: u.leftCredits ?? _localAiBalance.leftCredits,
          totalCredits: _localAiBalance.totalCredits,
          leftTokens: u.leftTokens ?? _localAiBalance.leftTokens,
          lowBalance: _localAiBalance.lowBalance,
          exhausted: (u.leftCredits ?? 1) <= 0,
          canChat: true,
        );
      });
    }

    if (response.draftId != null && response.draftId!.isNotEmpty) {
      _activeDraftId = response.draftId;
    }

    final botMsg = ChatMessage(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      text: response.text.isNotEmpty
          ? response.text
          : 'I processed your request.',
      isBot: true,
      timestamp: DateTime.now(),
      widgets: response.widgets,
      usage: response.usage,
      draftId: response.draftId,
    );

    setState(() {
      _messages.add(botMsg);
    });

    _scrollToBottom();

    if (response.sessionEnded) {
      final newConvId = await ChatSessionManager.rotateSharedConversationId();
      setState(() {
        _conversationId = newConvId;
        _messages.add(ChatMessage(
          id: 'ended_${DateTime.now().millisecondsSinceEpoch}',
          text:
              'This conversation session has ended. Your next message will start a new session.',
          isBot: true,
          timestamp: DateTime.now(),
          isSystem: true,
        ));
      });
      _scrollToBottom();
    }
  }

  Future<void> _pickAndUploadSovFile() async {
    if (_isBlocked) return;
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['csv', 'xlsx', 'xls', 'txt'],
        withData: true,
      );

      if (result == null || result.files.isEmpty) return;
      final file = result.files.first;

      final fileKey = '${file.name.trim().toLowerCase()}:${file.size}';
      if (_uploadedFileKeys.contains(fileKey)) {
        setState(() {
          _messages.add(ChatMessage(
            id: DateTime.now().millisecondsSinceEpoch.toString(),
            text:
                "❌ Duplicate file detected: '${file.name}' has already been uploaded. Please upload a different file.",
            isBot: true,
            timestamp: DateTime.now(),
            isSystem: true,
          ));
        });
        _scrollToBottom();
        return;
      }
      _uploadedFileKeys.add(fileKey);

      String rawText = '';
      if (file.bytes != null) {
        rawText = utf8.decode(file.bytes!, allowMalformed: true);
      }

      await _sendMessageText(
        "Uploaded file: ${file.name}",
        draftAction: 'upload_sov',
        fileName: file.name,
        rawText: rawText,
      );
    } catch (e) {
      debugPrint('File pick error: $e');
    }
  }

  void _startNewConversation() async {
    HapticFeedback.lightImpact();
    final newConvId = await ChatSessionManager.rotateSharedConversationId();
    setState(() {
      _conversationId = newConvId;
      _activeDraftId = null;
      _uploadedFileKeys.clear();
      _showHistory = false;
      _messages = [
        ChatMessage(
          id: 'welcome',
          text: _getWelcomeMessage(),
          isBot: true,
          timestamp: DateTime.now(),
        )
      ];
    });
  }

  Future<void> _loadHistorySession(ConversationSession session) async {
    HapticFeedback.lightImpact();
    setState(() {
      _conversationId = session.conversationId;
      _showHistory = false;
      _isHistoryLoading = true;
    });

    final historyData = await ChatbotService.fetchHistoryAndBalance(
      context: context,
      page: widget.page,
      activeConversationId: session.conversationId,
      subAccountId: widget.subAccountId,
      locationId: widget.locationId,
    );

    if (!mounted) return;

    if (historyData.containsKey('latest') && historyData['latest'] is Map) {
      final latestMap = historyData['latest'] as Map;
      final rawMsgs = latestMap['messages'];
      if (rawMsgs is List) {
        final List<ChatMessage> loaded = [];
        for (final m in rawMsgs) {
          if (m is Map) {
            loaded.add(ChatMessage.fromJson(Map<String, dynamic>.from(m)));
          }
        }
        setState(() {
          _messages = loaded;
          _isHistoryLoading = false;
        });
        _scrollToBottom();
        return;
      }
    }

    setState(() => _isHistoryLoading = false);
  }

  void _scrollToBottom() {
    Future.delayed(const Duration(milliseconds: 300), () {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewPadding.bottom;

    return Column(
      children: [
        /// ── Header ──
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Row(
            children: [
              const CircleAvatar(
                radius: 16,
                backgroundColor: AppColors.primaryMain,
                child: Icon(Icons.smart_toy, color: Colors.white, size: 16),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text(
                          "RiskBuddy",
                          style: TextStyle(
                              color: Colors.white,
                              fontSize: 14,
                              fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: AiBalanceChip(
                            balance: _aiBalance,
                            onTap: () {
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                    builder: (_) =>
                                        const PurchaseLicensePage()),
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 1),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SvgPicture.asset(
                          "assets/images/ai.svg",
                          colorFilter: const ColorFilter.mode(
                              AppColors.primaryMain, BlendMode.srcIn),
                          width: 10,
                          height: 10,
                        ),
                        const SizedBox(width: 4),
                        const Expanded(
                          child: Text(
                            "Smarter decisions, lower risk.",
                            style: TextStyle(color: Colors.grey, fontSize: 10),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    constraints:
                        const BoxConstraints(minWidth: 28, minHeight: 28),
                    padding: EdgeInsets.zero,
                    icon: Icon(
                      _showHistory
                          ? Icons.chat_bubble_outline
                          : Icons.history_rounded,
                      color: Colors.grey.shade400,
                      size: 18,
                    ),
                    onPressed: () =>
                        setState(() => _showHistory = !_showHistory),
                    tooltip: _showHistory ? 'View Chat' : 'History',
                  ),
                  IconButton(
                    constraints:
                        const BoxConstraints(minWidth: 28, minHeight: 28),
                    padding: EdgeInsets.zero,
                    icon: Icon(Icons.add_comment_outlined,
                        color: Colors.grey.shade400, size: 18),
                    onPressed: _startNewConversation,
                    tooltip: 'New Conversation',
                  ),
                  IconButton(
                    constraints:
                        const BoxConstraints(minWidth: 28, minHeight: 28),
                    padding: EdgeInsets.zero,
                    icon: const Icon(Icons.close, color: Colors.grey, size: 18),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ],
          ),
        ),

        const Divider(color: Color(0xFF2A2A2A), height: 1),

        if (_overallUsage.totalTokens > 0 && !_showHistory)
          OverallTokenBar(
            inputTokens: _overallUsage.inputTokens,
            outputTokens: _overallUsage.outputTokens,
            totalTokens: _overallUsage.totalTokens,
          ),

        /// ── Body: History List or Messages ──
        if (_showHistory)
          Expanded(child: _buildHistoryView())
        else if (_isInitialLoading)
          Expanded(child: _buildChatShimmerLoader())
        else
          Expanded(
            child: Stack(
              children: [
                Column(
                  children: [
                    Expanded(
                      child: ListView.builder(
                        controller: _scrollController,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 10),
                        itemCount: _messages.length + (_isTyping ? 1 : 0),
                        itemBuilder: (context, index) {
                          if (_isTyping && index == _messages.length) {
                            return const Align(
                              alignment: Alignment.centerLeft,
                              child: ChatbotTypingIndicator(),
                            );
                          }

                          final message = _messages[index];
                          final isBot = message.isBot;
                          final isSys = message.isSystem;

                          if (isSys) {
                            return Container(
                              margin: const EdgeInsets.symmetric(vertical: 8),
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.05),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                message.text,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 11,
                                    fontStyle: FontStyle.italic),
                              ),
                            );
                          }

                          return Column(
                            crossAxisAlignment: isBot
                                ? CrossAxisAlignment.start
                                : CrossAxisAlignment.end,
                            children: [
                              Container(
                                margin: const EdgeInsets.symmetric(vertical: 4),
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 14, vertical: 10),
                                constraints: BoxConstraints(
                                  maxWidth:
                                      MediaQuery.of(context).size.width * 0.8,
                                ),
                                decoration: BoxDecoration(
                                  color: isBot
                                      ? const Color(0xFF1E1E1E)
                                      : const Color(0xFF2D2D2D),
                                  borderRadius: BorderRadius.circular(16),
                                  border: isBot
                                      ? Border.all(
                                          color: Colors.white
                                              .withValues(alpha: 0.05))
                                      : null,
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    if (isBot)
                                      FormattedChatText(text: message.text)
                                    else
                                      Text(
                                        message.text,
                                        style: const TextStyle(
                                            color: Colors.white, fontSize: 13),
                                      ),
                                    if (message.widgets.isNotEmpty)
                                      ...message.widgets
                                          .map((w) => RichWidgetRenderer(
                                                widgetData: w,
                                                onAction: (action, data) {
                                                  if (action == 'import_sov') {
                                                    _sendMessageText(
                                                        'Proceed to import file: ${data['file_name']}');
                                                  }
                                                },
                                              )),
                                  ],
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.only(
                                    bottom: 4, left: 4, right: 4),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      _formatMessageTime(message),
                                      style: const TextStyle(
                                          color: Colors.grey, fontSize: 10),
                                    ),
                                    if (isBot &&
                                        message.usage != null &&
                                        message.usage!.totalTokens > 0) ...[
                                      const SizedBox(width: 4),
                                      Text(
                                        '· ${message.usage!.totalTokens} tokens',
                                        style: const TextStyle(
                                            color: Colors.grey, fontSize: 10),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                    ),

                    /// ── Suggestions ──
                    if (_showSuggestions)
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 6),
                        child: Row(
                          children: _getSuggestionChips()
                              .map(
                                (chip) => Padding(
                                  padding: const EdgeInsets.only(right: 8),
                                  child: ActionChip(
                                    backgroundColor: const Color(0xFF252525),
                                    side: BorderSide(
                                        color: AppColors.primaryMain
                                            .withValues(alpha: 0.3)),
                                    label: Text(chip,
                                        style: const TextStyle(
                                            color: Colors.white70,
                                            fontSize: 11)),
                                    onPressed: () => _sendMessageText(chip),
                                  ),
                                ),
                              )
                              .toList(),
                        ),
                      ),

                    /// ── Out Of Tokens Banner ──
                    if (_isBlocked) const OutOfTokensBanner(),
                  ],
                ),
                if (_isHistoryLoading)
                  Container(
                    color: Colors.black54,
                    child: const Center(
                      child: CircularProgressIndicator(
                          color: AppColors.primaryMain),
                    ),
                  ),
              ],
            ),
          ),

        /// ── Input Footer ──
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          color: Colors.black,
          child: Container(
            height: 48,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: const Color(0xFF2A2A2A),
              borderRadius: BorderRadius.circular(30),
              border: Border.all(
                  color: _isBlocked
                      ? Colors.redAccent.withValues(alpha: 0.4)
                      : const Color(0xFF3A3A3A),
                  width: 1),
            ),
            child: Row(
              children: [
                if (widget.page == 'sub_account' ||
                    widget.page == 'location_list')
                  IconButton(
                    icon: const Icon(Icons.attach_file_rounded,
                        color: Colors.grey, size: 20),
                    onPressed: _isBlocked ? null : _pickAndUploadSovFile,
                    tooltip: 'Attach SOV file',
                  ),
                Expanded(
                  child: TextField(
                    controller: _controller,
                    enabled: !_isBlocked,
                    style: const TextStyle(color: Colors.white, fontSize: 14),
                    decoration: InputDecoration(
                      hintText: _isBlocked
                          ? "Out of tokens. Purchase tokens to resume."
                          : "Ask RiskBuddy...",
                      hintStyle: TextStyle(
                          color: _isBlocked
                              ? Colors.redAccent.shade100
                              : Colors.grey,
                          fontSize: 13),
                      border: InputBorder.none,
                      isCollapsed: true,
                    ),
                    onSubmitted: (val) => _sendMessageText(val),
                  ),
                ),
                GestureDetector(
                  onTap: (_hasText && !_isBlocked)
                      ? () => _sendMessageText(_controller.text)
                      : null,
                  child: Icon(
                    Icons.telegram_sharp,
                    color: (_hasText && !_isBlocked)
                        ? AppColors.primaryMain
                        : Colors.grey,
                    size: 36,
                  ),
                ),
              ],
            ),
          ),
        ),
        SizedBox(height: math.max(10.0, bottomInset)),
      ],
    );
  }

  Widget _buildChatShimmerLoader() {
    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      itemCount: 4,
      itemBuilder: (context, index) {
        final isBot = index % 2 == 0;
        return Container(
          margin: const EdgeInsets.symmetric(vertical: 8),
          alignment: isBot ? Alignment.centerLeft : Alignment.centerRight,
          child: Container(
            width: MediaQuery.of(context).size.width * (isBot ? 0.72 : 0.55),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFF1E1E1E),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.white.withValues(alpha: 0.05)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: double.infinity,
                  height: 10,
                  decoration: BoxDecoration(
                    color: Colors.white12,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  width: MediaQuery.of(context).size.width * 0.4,
                  height: 10,
                  decoration: BoxDecoration(
                    color: Colors.white12,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildHistoryView() {
    if (_historySessions.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.history_toggle_off_rounded, color: Colors.grey, size: 40),
            const SizedBox(height: 10),
            const Text('No previous conversations found.', style: TextStyle(color: Colors.grey, fontSize: 13)),
            const SizedBox(height: 14),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.primaryMain,
                side: const BorderSide(color: AppColors.primaryMain),
              ),
              onPressed: () => setState(() => _showHistory = false),
              icon: const Icon(Icons.arrow_back_rounded, size: 16),
              label: const Text('Back to Chat', style: TextStyle(fontSize: 12)),
            ),
          ],
        ),
      );
    }

    return Column(
      children: [
        /// ── History Top Bar ──
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          color: const Color(0xFF181818),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              InkWell(
                onTap: () => setState(() => _showHistory = false),
                child: Row(
                  children: const [
                    Icon(Icons.arrow_back_ios_new_rounded, color: AppColors.primaryMain, size: 14),
                    SizedBox(width: 6),
                    Text(
                      'Previous Conversations',
                      style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.white10,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '${_historySessions.length} sessions',
                  style: const TextStyle(color: Colors.grey, fontSize: 11, fontWeight: FontWeight.w500),
                ),
              ),
            ],
          ),
        ),

        if (_overallUsage.totalTokens > 0)
          OverallTokenBar(
            inputTokens: _overallUsage.inputTokens,
            outputTokens: _overallUsage.outputTokens,
            totalTokens: _overallUsage.totalTokens,
          ),

        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            itemCount: _historySessions.length,
            itemBuilder: (context, index) {
              final session = _historySessions[index];
              final isCurrent = session.conversationId == _conversationId;
              final dateStr = session.formattedCreateTime;

              return Card(
                margin: const EdgeInsets.symmetric(vertical: 6),
                color: isCurrent ? const Color(0xFF282828) : const Color(0xFF1E1E1E),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(
                    color: isCurrent ? AppColors.primaryMain : Colors.white.withValues(alpha: 0.08),
                    width: isCurrent ? 1.5 : 1,
                  ),
                ),
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => _loadHistorySession(session),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              dateStr.isNotEmpty ? dateStr : 'Session #${_historySessions.length - index}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                              ),
                            ),
                            if (isCurrent)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                decoration: BoxDecoration(
                                  color: Colors.green.withValues(alpha: 0.2),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: Colors.green.withValues(alpha: 0.5)),
                                ),
                                child: const Text(
                                  'Active',
                                  style: TextStyle(color: Colors.green, fontSize: 10, fontWeight: FontWeight.bold),
                                ),
                              )
                            else
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                decoration: BoxDecoration(
                                  color: AppColors.primaryMain.withValues(alpha: 0.15),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: AppColors.primaryMain.withValues(alpha: 0.3)),
                                ),
                                child: Text(
                                  session.formattedTotalTokens,
                                  style: const TextStyle(color: AppColors.primaryMain, fontSize: 10, fontWeight: FontWeight.bold),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              '${session.turnCount} turns',
                              style: const TextStyle(color: Colors.white70, fontSize: 11),
                            ),
                            Text(
                              'In: ${session.inputTokens}  ·  Out: ${session.outputTokens}',
                              style: const TextStyle(color: Colors.grey, fontSize: 11),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class ChatbotBottomSheet extends StatefulWidget {
  final String? locationId;
  final String? page;
  final String? monitoringSovId;
  final String? eventType;
  final String? accountId;
  final String? subAccountId;

  const ChatbotBottomSheet({
    super.key,
    this.locationId,
    this.page,
    this.monitoringSovId,
    this.eventType,
    this.accountId,
    this.subAccountId,
  });

  @override
  State<ChatbotBottomSheet> createState() => ChatbotBottomSheetState();
}

class ChatbotBottomSheetState extends State<ChatbotBottomSheet> {
  bool _isFullScreen = false;

  @override
  Widget build(BuildContext context) {
    final screenHeight = MediaQuery.of(context).size.height;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
      ),
      child: Padding(
        padding: MediaQuery.of(context).viewInsets,
        child: Container(
          height: _isFullScreen ? screenHeight : screenHeight * 0.58,
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.95),
            borderRadius: _isFullScreen ? BorderRadius.zero : const BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: SafeArea(
            top: _isFullScreen,
            bottom: true,
            child: Column(
              children: [
                GestureDetector(
                  onTap: () => setState(() => _isFullScreen = !_isFullScreen),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Column(
                      children: [
                        Container(
                          width: 40,
                          height: 4,
                          decoration: BoxDecoration(
                            color: Colors.grey.shade600,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Icon(
                          _isFullScreen
                              ? Icons.keyboard_arrow_down
                              : Icons.keyboard_arrow_up,
                          color: Colors.grey,
                          size: 18,
                        ),
                      ],
                    ),
                  ),
                ),
                Expanded(
                  child: _ChatbotContent(
                    locationId: widget.locationId,
                    page: widget.page,
                    monitoringSovId: widget.monitoringSovId,
                    eventType: widget.eventType,
                    accountId: widget.accountId,
                    subAccountId: widget.subAccountId,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
