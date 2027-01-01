import 'dart:math';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../../core/network/dio_client.dart';
import '../../core/theme/app_theme.dart';
import '../../models/agent_message.dart';
import '../../models/menu_item.dart';
import '../../models/order_draft.dart';
import '../../providers/auth_provider.dart';
import '../../providers/cart_provider.dart';
import '../../providers/locale_provider.dart';
import '../../providers/menu_provider.dart';
import '../../providers/orders_provider.dart';
import '../../services/agent_service.dart';
import '../../services/feature_services.dart';
import '../../widgets/chat/order_draft_card.dart';
import '../../widgets/common/dish_image.dart';
import '../../widgets/common/state_views.dart';
import '../../core/utils/formatters.dart';

/// Multilingual & Voice-Enabled AI Ordering Assistant (backend Gemini tool calling).
/// Voice transcriptions ALWAYS populate the editable input field — never auto-ordering!
class AssistantScreen extends StatefulWidget {
  const AssistantScreen({super.key});

  @override
  State<AssistantScreen> createState() => _AssistantScreenState();
}

class _AssistantScreenState extends State<AssistantScreen> with SingleTickerProviderStateMixin {
  final _inputCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();
  final SpeechToText _speech = SpeechToText();

  late final AnimationController _micPulse;
  bool _speechReady = false;
  bool _listening = false;
  String? _detectedLocale;
  String? _voiceNotice;

  String _sessionId = '';
  final List<AgentMessage> _messages = <AgentMessage>[];
  final Map<int, bool> _messageFeedback = <int, bool>{};
  OrderDraft? _activeDraft;
  String? _loadedForUserId;
  bool _loadingHistory = false;
  bool _sending = false;
  bool _confirming = false;
  String? _apiError;

  @override
  void initState() {
    super.initState();
    _sessionId = _makeSessionId();
    _micPulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
  }

  List<String> _promptsFor(String lang) {
    if (lang == 'ur') {
      return const <String>[
        'مجھے دو زنگر برگر چاہئیں، ایک میں میونیز نہ ڈالیں، بجٹ 2000 روپے ہے۔',
        'کون سے واؤچرز دستیاب ہیں؟',
        '600 روپے سے کم میں اچھا کھانا تجویز کریں۔',
      ];
    }
    if (lang == 'roman_ur') {
      return const <String>[
        'Aaj ki exclusive deals aur combo sets kya hain?',
        'Mujhe do zinger burger chahiye, ek mein mayonnaise mat dalna, budget 2000.',
        'Kya koi voucher ya extra toppings available hain?',
        '1000 rupay ke andar BBQ meal suggest karein.',
      ];
    }
    return const <String>[
      'What exclusive deals and combo sets are live right now?',
      'I want two Zinger Burgers, no mayo in one, budget Rs. 2,000',
      'What discount vouchers & extra toppings are available?',
      'Suggest a filling meal for one person under Rs. 600',
    ];
  }

  String _sessionKey(String userId) => 'orderyar_mob_agent_session_$userId';

  Future<void> _restoreSessionIfNeeded(String userId) async {
    if (_loadedForUserId == userId) return;
    _loadedForUserId = userId;
    final agentService = context.read<AgentService>();
    setState(() => _loadingHistory = true);
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_sessionKey(userId));
      final id = (saved != null && saved.isNotEmpty) ? saved : _makeSessionId();
      await prefs.setString(_sessionKey(userId), id);
      _sessionId = id;
      final session = await agentService.fetchSession(id);
      if (mounted) {
        setState(() {
          _messages
            ..clear()
            ..addAll(session.messages);
          _activeDraft =
              session.draft?.status == 'awaiting_confirmation' ? session.draft : null;
        });
      }
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loadingHistory = false);
    }
  }

  Future<void> _toggleVoice() async {
    final localeProv = context.read<LocaleProvider>();

    if (_listening) {
      await _speech.stop();
      _micPulse.stop();
      setState(() => _listening = false);
      return;
    }

    setState(() => _voiceNotice = null);
    if (!_speechReady) {
      try {
        _speechReady = await _speech.initialize(
          debugLogging: false,
          options: [SpeechToText.androidIntentLookup],
          onError: (err) {
            if (mounted) {
              _micPulse.stop();
              setState(() {
                _listening = false;
                if (err.permanent) _speechReady = false;
                _voiceNotice = _friendlyVoiceError(err.errorMsg);
              });
            }
          },
          onStatus: (status) {
            if (mounted && (status == 'done' || status == 'notListening')) {
              _micPulse.stop();
              setState(() => _listening = false);
            }
          },
        );
      } catch (_) {
        _speechReady = false;
        if (mounted) {
          setState(() => _voiceNotice = 'Voice input is unavailable right now. You can type your order instead.');
        }
        return;
      }
    }

    if (!_speechReady) {
      if (mounted) {
        setState(() {
          _voiceNotice =
              'Please allow Microphone access in Settings > Apps > Orderyar > Permissions, and ensure Google Voice Typing is enabled.';
        });
      }
      return;
    }

    // Only force an explicit localeId for Urdu script mode when installed;
    // leaving it null on English / Roman Urdu lets Android pick its active working engine reliably.
    String? chosenLocaleId;
    if (localeProv.code == 'ur') {
      try {
        final locales = await _speech.locales();
        final urMatch = locales.where((l) => l.localeId.toLowerCase().startsWith('ur')).toList();
        if (urMatch.isNotEmpty) {
          chosenLocaleId = urMatch.first.localeId;
        } else if (mounted) {
          setState(() {
            _voiceNotice =
                'Urdu voice pack not installed on this phone — using your default voice language.';
          });
        }
      } catch (_) {
        chosenLocaleId = null;
      }
    }

    setState(() {
      _listening = true;
      _detectedLocale = chosenLocaleId ?? 'Auto';
    });
    _micPulse.repeat(reverse: true);

    try {
      await _speech.listen(
        listenOptions: SpeechListenOptions(
          listenFor: const Duration(seconds: 30),
          pauseFor: const Duration(seconds: 5),
          partialResults: true,
          cancelOnError: false,
          listenMode: ListenMode.dictation,
          localeId: chosenLocaleId,
        ),
        onResult: (result) {
          if (!mounted) return;
          // Put recognized speech into the EDITABLE text box; NEVER auto-send or auto-confirm!
          setState(() {
            _inputCtrl.text = result.recognizedWords;
            _inputCtrl.selection = TextSelection.fromPosition(
              TextPosition(offset: _inputCtrl.text.length),
            );
          });
        },
      );
    } catch (_) {
      _micPulse.stop();
      if (mounted) {
        setState(() {
          _listening = false;
          _voiceNotice = 'Could not start microphone. Please allow Microphone permission and try again.';
        });
      }
    }
  }

  String _friendlyVoiceError(String code) {
    final c = code.toLowerCase();
    if (c.contains('permission')) {
      return 'Microphone permission denied. Enable it in Settings > Apps > Orderyar > Permissions.';
    }
    if (c.contains('no_match') || c.contains('speech_timeout')) {
      return 'Did not catch that. Tap the mic and speak clearly near your phone.';
    }
    if (c.contains('language')) {
      return 'Selected voice language is not installed on this phone — try switching to English or installing Google speech pack.';
    }
    if (c.contains('network')) {
      return 'Voice recognition needs an internet connection right now.';
    }
    return 'Voice recognition could not start ($code). You can type your order instead.';
  }

  Future<void> _startNewChat() async {
    final userId = context.read<AuthProvider>().user?.id;
    final nextId = _makeSessionId();
    if (userId != null) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_sessionKey(userId), nextId);
    }
    setState(() {
      _sessionId = nextId;
      _messages.clear();
      _activeDraft = null;
      _apiError = null;
    });
  }

  @override
  void dispose() {
    _speech.stop();
    _micPulse.dispose();
    _inputCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  String _makeSessionId() {
    final rand = Random().nextInt(99999).toString().padLeft(5, '0');
    return 'mob-${DateTime.now().millisecondsSinceEpoch.toRadixString(36)}-$rand';
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(
          _scrollCtrl.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _send([String? preset]) async {
    final text = (preset ?? _inputCtrl.text).trim();
    if (text.isEmpty || _sending) return;

    if (_listening) {
      await _speech.stop();
      _micPulse.stop();
      setState(() => _listening = false);
    }

    if (!mounted) return;
    final localeCode = context.read<LocaleProvider>().code;
    final cart = context.read<CartProvider>();
    final agentService = context.read<AgentService>();

    setState(() {
      _apiError = null;
      _sending = true;
      _inputCtrl.clear();
      _messages.add(AgentMessage(role: 'user', text: text, createdAt: DateTime.now()));
    });
    _scrollToBottom();

    try {
      final res = await agentService.sendMessage(
        message: text,
        sessionId: _sessionId,
        language: localeCode,
        orderType: cart.orderType,
        tableNumber: cart.tableNumber,
      );
      final reply = res['reply']?.toString().trim() ?? '';
      if (reply.isEmpty) {
        throw Exception('Received an empty response from the AI ordering agent.');
      }
      final tools = (res['tools_used'] as List<dynamic>? ?? const <dynamic>[])
          .map((e) => e is Map<String, dynamic> ? (e['tool_name']?.toString() ?? '') : '')
          .where((n) => n.isNotEmpty)
          .toList();
      final rawDraft = res['draft'] as Map<String, dynamic>?;
      final parsedDraft = rawDraft != null ? OrderDraft.fromJson(rawDraft) : null;
      final sugItems = (res['suggested_items'] as List<dynamic>? ?? const <dynamic>[])
          .whereType<Map<String, dynamic>>()
          .map(SuggestedItemCard.fromJson)
          .toList();
      final sugDeals = (res['suggested_deals'] as List<dynamic>? ?? const <dynamic>[])
          .whereType<Map<String, dynamic>>()
          .map(SuggestedDealCard.fromJson)
          .toList();

      if (mounted) {
        setState(() {
          _messages.add(
            AgentMessage(
              role: 'assistant',
              text: reply,
              createdAt: DateTime.now(),
              toolsUsed: tools,
              suggestedItems: sugItems,
              suggestedDeals: sugDeals,
            ),
          );
          _activeDraft =
              parsedDraft?.status == 'awaiting_confirmation' ? parsedDraft : null;
        });
      }
    } catch (err) {
      if (mounted) setState(() => _apiError = DioClient.extractErrorMessage(err));
    } finally {
      if (mounted) {
        setState(() => _sending = false);
        _scrollToBottom();
      }
    }
  }

  Future<void> _confirmDraft() async {
    if (_activeDraft == null || _confirming) return;
    final cart = context.read<CartProvider>();
    final agentService = context.read<AgentService>();
    setState(() => _confirming = true);
    try {
      final order = await agentService.confirmDraft(
        sessionId: _sessionId,
        draftId: _activeDraft!.draftId,
        orderType: _activeDraft!.orderType,
        tableNumber: _activeDraft!.tableNumber ?? cart.tableNumber,
        qrToken: cart.qrToken,
        voucherCode: _activeDraft!.voucherCode,
        notes: _activeDraft!.orderNotes,
      );
      if (mounted) {
        setState(() => _activeDraft = null);
        final ordersProvider = context.read<OrdersProvider>();
        ordersProvider.recordConfirmedOrder(order);
        ordersProvider.loadOrders(silent: true);
        context.go('/order-confirmation', extra: order);
      }
    } catch (err) {
      if (mounted) setState(() => _apiError = DioClient.extractErrorMessage(err));
    } finally {
      if (mounted) setState(() => _confirming = false);
    }
  }

  /// Strip raw markdown asterisks, backticks, and any leaked tool/function names.
  String _cleanAiText(String raw) {
    var cleaned = raw;
    cleaned = cleaned.replaceAll(
      RegExp(
        r'\b(get_menu|check_stock|calculate_bill|getBill|create_order|get_order_status|get_available_vouchers|get_sales_report|update_order_status)\s*\([^)]*\)',
        caseSensitive: false,
      ),
      '',
    );
    cleaned = cleaned.replaceAll('**', '');
    cleaned = cleaned.replaceAll('`', '');
    cleaned = cleaned.replaceAll(RegExp(r'^\s*#{1,6}\s*', multiLine: true), '');
    cleaned = cleaned.replaceAll(RegExp(r'^\s*\*\s+', multiLine: true), '• ');
    cleaned = cleaned.replaceAll('*', '');
    cleaned = cleaned.replaceAll(RegExp(r'\n{3,}'), '\n\n');
    return cleaned.trim();
  }

  void _addDraftToCart() {
    final draft = _activeDraft;
    if (draft == null || draft.items.isEmpty) return;
    final cart = context.read<CartProvider>();
    final menuItems = context.read<MenuProvider>().items;
    cart.setOrderType(draft.orderType);
    if (draft.orderNotes != null && draft.orderNotes!.trim().isNotEmpty) {
      cart.setOrderNotes(draft.orderNotes!.trim());
    }
    int addedCount = 0;
    for (final line in draft.items) {
      final matched = menuItems.where((m) => m.id == line.menuItemId).toList();
      final item = matched.isNotEmpty
          ? matched.first
          : MenuItem(
              id: line.menuItemId,
              name: line.name,
              slug: line.menuItemId,
              description: '',
              categoryId: '',
              price: line.unitPrice,
              currency: 'PKR',
              isAvailable: line.isAvailable,
              imageUrl: '',
              stockQuantity: line.availableStock,
            );
      cart.addItem(item, quantity: line.quantity, notes: line.notes);
      addedCount += line.quantity;
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('Added $addedCount item(s) to your cart.'),
          action: SnackBarAction(
            label: 'Open Cart',
            textColor: AppTheme.goldAccent,
            onPressed: () => context.push('/cart'),
          ),
        ),
      );
  }

  Future<void> _sendAiFeedback(int msgIndex, String replyText, bool helpful) async {
    String? comment;
    if (!helpful) {
      final ctrl = TextEditingController();
      comment = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('How can we improve?', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
          content: TextField(
            controller: ctrl,
            maxLines: 2,
            maxLength: 300,
            decoration: const InputDecoration(hintText: 'Optional note about this reply...'),
          ),
          actions: <Widget>[
            TextButton(onPressed: () => Navigator.pop(ctx, ''), child: const Text('Skip')),
            ElevatedButton(onPressed: () => Navigator.pop(ctx, ctrl.text.trim()), child: const Text('Send')),
          ],
        ),
      );
      if (comment == null || !mounted) return;
    }
    if (!mounted) return;
    try {
      await context.read<FeedbackService>().submitAiFeedback(
            sessionId: _sessionId,
            helpful: helpful,
            messageSnippet: _cleanAiText(replyText),
            comment: comment,
          );
      if (mounted) {
        setState(() => _messageFeedback[msgIndex] = helpful);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(helpful ? 'Glad that helped!' : 'Thanks — we will keep improving!')),
        );
      }
    } catch (err) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(DioClient.extractErrorMessage(err))),
        );
      }
    }
  }

  Future<void> _cancelDraft() async {
    try {
      await context.read<AgentService>().discardDraft(_sessionId);
      if (mounted) setState(() => _activeDraft = null);
    } catch (err) {
      if (mounted) setState(() => _apiError = DioClient.extractErrorMessage(err));
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final localeProv = context.watch<LocaleProvider>();
    final s = localeProv.strings;

    if (!auth.isAuthenticated) {
      return Scaffold(
        appBar: AppBar(title: Text(s.aiTitle)),
        body: EmptyStateView(
          icon: Icons.auto_awesome_rounded,
          title: 'Sign in to chat with Orderyar AI',
          subtitle: 'Verified identity protects every budget draft and order confirmation.',
          action: ElevatedButton(
            onPressed: () => context.push('/login'),
            child: Text(s.signIn),
          ),
        ),
      );
    }

    if (auth.user != null && _loadedForUserId != auth.user!.id && !_loadingHistory) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && auth.user != null) {
          _restoreSessionIfNeeded(auth.user!.id);
        }
      });
    }

    final prompts = _promptsFor(localeProv.code);

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: <Widget>[
            Container(
              height: 40,
              width: 40,
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: AppTheme.amberWarm, width: 1.5),
              ),
              child: ClipOval(
                child: Image.asset(
                  'assets/images/orderyar_mascot.jpg',
                  fit: BoxFit.cover,
                ),
              ),
            ),
            const SizedBox(width: 10),
            const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text('Orderyar Host', style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800)),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Icon(Icons.circle, size: 7, color: AppTheme.herb),
                    SizedBox(width: 4),
                    Text(
                      'Ready to recommend',
                      style: TextStyle(fontSize: 11, color: AppTheme.herb, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
        actions: <Widget>[
          IconButton(
            tooltip: 'New chat',
            onPressed: _startNewChat,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: Column(
        children: <Widget>[
          Expanded(
            child: ListView(
              controller: _scrollCtrl,
              padding: const EdgeInsets.all(16),
              children: <Widget>[
                if (_messages.isEmpty)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        children: <Widget>[
                          Container(
                            height: 82,
                            width: 82,
                            padding: const EdgeInsets.all(3),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(color: AppTheme.amberWarm, width: 2),
                              boxShadow: AppTheme.softShadow(false),
                            ),
                            child: ClipOval(
                              child: Image.asset(
                                'assets/images/orderyar_mascot.jpg',
                                fit: BoxFit.cover,
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          Text(s.askAiBanner, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                          const SizedBox(height: 6),
                          Text(
                            s.askAiSubtitle,
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 12.5, color: AppTheme.muted),
                          ),
                          const SizedBox(height: 14),
                          ...prompts.map(
                            (p) => Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: SizedBox(
                                width: double.infinity,
                                child: OutlinedButton(
                                  onPressed: () => _send(p),
                                  child: Text(p, textAlign: TextAlign.center, style: const TextStyle(fontSize: 12)),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ..._messages.asMap().entries.map(
                  (entry) {
                    final msgIdx = entry.key;
                    final msg = entry.value;
                    final voted = _messageFeedback[msgIdx];
                    return Align(
                      alignment: msg.isUser ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.82),
                        child: Column(
                          crossAxisAlignment:
                              msg.isUser ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                          children: <Widget>[
                            Builder(
                              builder: (ctx) {
                                final isDark = Theme.of(ctx).brightness == Brightness.dark;
                                final displayText = msg.isUser ? msg.text : _cleanAiText(msg.text);
                                return Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                                  decoration: BoxDecoration(
                                    color: msg.isUser
                                        ? AppTheme.saffron
                                        : (isDark ? const Color(0xFF2E2429) : Colors.white),
                                    borderRadius: BorderRadius.only(
                                      topLeft: const Radius.circular(20),
                                      topRight: const Radius.circular(20),
                                      bottomLeft: Radius.circular(msg.isUser ? 20 : 6),
                                      bottomRight: Radius.circular(msg.isUser ? 6 : 20),
                                    ),
                                    border: msg.isUser
                                        ? Border.all(color: AppTheme.amberWarm.withValues(alpha: 0.45))
                                        : Border.all(color: isDark ? AppTheme.darkBorder : AppTheme.sandBorder, width: 1.2),
                                    boxShadow: AppTheme.softShadow(isDark),
                                  ),
                                  child: Text(
                                    displayText,
                                    style: TextStyle(
                                      color: msg.isUser
                                          ? Colors.white
                                          : (isDark ? AppTheme.darkText : AppTheme.espresso),
                                      fontSize: 15.0,
                                      fontWeight: FontWeight.w500,
                                      height: 1.48,
                                    ),
                                  ),
                                );
                              },
                            ),
                            if (!msg.isUser)
                              Padding(
                                padding: const EdgeInsets.only(top: 2, left: 4),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: <Widget>[
                                    IconButton(
                                      visualDensity: VisualDensity.compact,
                                      constraints: const BoxConstraints(),
                                      padding: const EdgeInsets.all(6),
                                      tooltip: 'Helpful',
                                      onPressed: voted != null ? null : () => _sendAiFeedback(msgIdx, msg.text, true),
                                      icon: Icon(
                                        voted == true ? Icons.thumb_up_rounded : Icons.thumb_up_outlined,
                                        size: 14,
                                        color: voted == true ? AppTheme.herb : AppTheme.muted,
                                      ),
                                    ),
                                    IconButton(
                                      visualDensity: VisualDensity.compact,
                                      constraints: const BoxConstraints(),
                                      padding: const EdgeInsets.all(6),
                                      tooltip: 'Needs improvement',
                                      onPressed: voted != null ? null : () => _sendAiFeedback(msgIdx, msg.text, false),
                                      icon: Icon(
                                        voted == false ? Icons.thumb_down_rounded : Icons.thumb_down_outlined,
                                        size: 14,
                                        color: voted == false ? Colors.red.shade600 : AppTheme.muted,
                                      ),
                                    ),
                                    if (voted != null)
                                      const Text(
                                        'Thanks for your feedback!',
                                        style: TextStyle(fontSize: 10.5, color: AppTheme.muted),
                                      ),
                                  ],
                                ),
                              ),
                            if (!msg.isUser && msg.suggestedDeals.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 10),
                                child: SizedBox(
                                  height: 156,
                                  child: ListView.separated(
                                    scrollDirection: Axis.horizontal,
                                    itemCount: msg.suggestedDeals.length,
                                    separatorBuilder: (_, _) => const SizedBox(width: 10),
                                    itemBuilder: (ctx, i) {
                                      final d = msg.suggestedDeals[i];
                                      final isDark = Theme.of(ctx).brightness == Brightness.dark;
                                      return Container(
                                        width: 226,
                                        decoration: BoxDecoration(
                                          color: isDark ? AppTheme.darkSurface : Colors.white,
                                          borderRadius: BorderRadius.circular(16),
                                          border: Border.all(color: AppTheme.amberWarm, width: 1.3),
                                        ),
                                        clipBehavior: Clip.antiAlias,
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: <Widget>[
                                            SizedBox(
                                              height: 76,
                                              width: double.infinity,
                                              child: d.imageUrl != null && d.imageUrl!.isNotEmpty
                                                  ? DishImage(url: d.imageUrl!, fit: BoxFit.cover)
                                                  : Image.asset('assets/posters/promo_late_night.jpg', fit: BoxFit.cover),
                                            ),
                                            Expanded(
                                              child: Padding(
                                                padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
                                                child: Column(
                                                  crossAxisAlignment: CrossAxisAlignment.start,
                                                  children: <Widget>[
                                                    Text(d.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800)),
                                                    const Spacer(),
                                                    Row(
                                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                                      children: <Widget>[
                                                        Text(
                                                          AppFormatters.formatPkr(d.dealPrice),
                                                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: AppTheme.crimsonPrice),
                                                        ),
                                                        Text(
                                                          'SAVE ${d.savingsPercent.round()}%',
                                                          style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: AppTheme.herb),
                                                        ),
                                                      ],
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      );
                                    },
                                  ),
                                ),
                              ),
                            if (!msg.isUser && msg.suggestedItems.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 10),
                                child: SizedBox(
                                  height: 172,
                                  child: ListView.separated(
                                    scrollDirection: Axis.horizontal,
                                    itemCount: msg.suggestedItems.length,
                                    separatorBuilder: (_, _) => const SizedBox(width: 10),
                                    itemBuilder: (ctx, i) {
                                      final it = msg.suggestedItems[i];
                                      final isDark = Theme.of(ctx).brightness == Brightness.dark;
                                      return InkWell(
                                        borderRadius: BorderRadius.circular(16),
                                        onTap: () => context.push('/menu/${it.menuItemId}'),
                                        child: Container(
                                          width: 172,
                                          decoration: BoxDecoration(
                                            color: isDark ? AppTheme.darkSurface : Colors.white,
                                            borderRadius: BorderRadius.circular(16),
                                            border: Border.all(color: isDark ? AppTheme.darkBorder : AppTheme.sandBorder),
                                          ),
                                          clipBehavior: Clip.antiAlias,
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: <Widget>[
                                              SizedBox(
                                                height: 82,
                                                width: double.infinity,
                                                child: DishImage(url: it.imageUrl ?? '', fit: BoxFit.cover),
                                              ),
                                              Expanded(
                                                child: Padding(
                                                  padding: const EdgeInsets.fromLTRB(9, 6, 9, 7),
                                                  child: Column(
                                                    crossAxisAlignment: CrossAxisAlignment.start,
                                                    children: <Widget>[
                                                      Text(it.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.2, fontWeight: FontWeight.w800)),
                                                      if (it.addonSummary != null)
                                                        Text('+ ${it.addonSummary}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 9.8, color: AppTheme.muted)),
                                                      const Spacer(),
                                                      Row(
                                                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                                        children: <Widget>[
                                                          Text(
                                                            AppFormatters.formatPkr(it.effectivePrice),
                                                            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: AppTheme.crimsonPrice),
                                                          ),
                                                          GestureDetector(
                                                            onTap: () {
                                                              final menuItems = context.read<MenuProvider>().items;
                                                              final matched = menuItems.where((m) => m.id == it.menuItemId);
                                                              final ok = matched.isNotEmpty
                                                                  ? context.read<CartProvider>().addItem(matched.first)
                                                                  : false;
                                                              ScaffoldMessenger.of(context).showSnackBar(
                                                                SnackBar(
                                                                  content: Text(ok ? 'Added ${it.name} to cart!' : 'Tap card to customize ${it.name}'),
                                                                ),
                                                              );
                                                            },
                                                            child: Container(
                                                              padding: const EdgeInsets.all(5),
                                                              decoration: const BoxDecoration(color: AppTheme.saffron, shape: BoxShape.circle),
                                                              child: const Icon(Icons.add_rounded, size: 15, color: Colors.white),
                                                            ),
                                                          ),
                                                        ],
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
                if (_sending)
                  const Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Padding(
                      padding: EdgeInsets.symmetric(vertical: 8),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          OrderyarLogoLoader(size: 30),
                          SizedBox(width: 8),
                          Text(
                            'Checking fresh menu, deals & add-ons...',
                            style: TextStyle(fontSize: 13, color: AppTheme.muted, fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                    ),
                  ),
                if (_apiError != null)
                  Container(
                    margin: const EdgeInsets.symmetric(vertical: 8),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppTheme.amberSoft,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFFF0D3A0)),
                    ),
                    child: Text(_apiError!, style: const TextStyle(fontSize: 12.5, color: Color(0xFF7A4B06))),
                  ),
                if (_activeDraft != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: OrderDraftCard(
                      draft: _activeDraft!,
                      confirming: _confirming,
                      onConfirm: _confirmDraft,
                      onCancel: _cancelDraft,
                      onAddToCart: _addDraftToCart,
                      onSelectAlternative: (alt) => _send('Please swap in ${alt.name} instead.'),
                    ),
                  ),
              ],
            ),
          ),
          if (_voiceNotice != null)
            Container(
              width: double.infinity,
              color: AppTheme.amberSoft,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              child: Text(_voiceNotice!, style: const TextStyle(fontSize: 11.5, color: Color(0xFF7A4B06))),
            ),
          if (_listening)
            Container(
              width: double.infinity,
              color: AppTheme.saffronSoft,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              child: Row(
                children: <Widget>[
                  const Icon(Icons.graphic_eq_rounded, color: AppTheme.saffron, size: 16),
                  const SizedBox(width: 8),
                  Text(
                    '${s.listening}${_detectedLocale != null ? ' ($_detectedLocale)' : ''}',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppTheme.saffron),
                  ),
                ],
              ),
            ),
          SafeArea(
            top: false,
            child: Container(
              margin: const EdgeInsets.only(bottom: 78),
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
              decoration: BoxDecoration(
                color: Theme.of(context).brightness == Brightness.dark
                    ? AppTheme.darkSurface
                    : Colors.white,
                border: Border(
                  top: BorderSide(
                    color: Theme.of(context).brightness == Brightness.dark
                        ? AppTheme.darkBorder
                        : AppTheme.sandBorder,
                  ),
                ),
              ),
              child: Row(
                children: <Widget>[
                  AnimatedBuilder(
                    animation: _micPulse,
                    builder: (_, child) => Transform.scale(
                      scale: _listening ? 1.0 + (_micPulse.value * 0.14) : 1.0,
                      child: child,
                    ),
                    child: IconButton.filled(
                      style: IconButton.styleFrom(
                        backgroundColor: _listening ? Colors.red.shade600 : AppTheme.saffron,
                        foregroundColor: Colors.white,
                      ),
                      tooltip: 'Voice order',
                      onPressed: _sending ? null : _toggleVoice,
                      icon: Icon(_listening ? Icons.stop_rounded : Icons.mic_rounded, size: 20),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _inputCtrl,
                      minLines: 1,
                      maxLines: 3,
                      onSubmitted: (_) => _send(),
                      decoration: InputDecoration(
                        hintText: s.aiInputHint,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    style: IconButton.styleFrom(backgroundColor: AppTheme.saffron),
                    onPressed: _sending ? null : () => _send(),
                    icon: const Icon(Icons.send_rounded, color: Colors.white, size: 20),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
