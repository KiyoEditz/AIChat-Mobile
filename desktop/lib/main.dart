import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show AssetManifest, rootBundle;
import 'package:http/http.dart' as http;
import 'package:qr_flutter/qr_flutter.dart';
import 'desktop_db.dart';
import 'l10n.dart';

void main() {
  runApp(const AiChatDesktopApp());
}

class CharacterItem {
  String id;
  String name;
  String gender;
  String age;
  String personality;
  String scenario;
  String firstMessage;
  String exampleDialogue;
  String systemPrompt;
  Uint8List? avatarBytes;

  CharacterItem({
    required this.id,
    required this.name,
    this.gender = '',
    this.age = '',
    required this.personality,
    this.scenario = '',
    required this.firstMessage,
    this.exampleDialogue = '',
    required this.systemPrompt,
    this.avatarBytes,
  });
}

class MemoryData {
  List<String> facts;
  List<String> events;
  String summary;

  MemoryData({
    List<String>? facts,
    List<String>? events,
    this.summary = '',
  })  : facts = facts ?? [],
        events = events ?? [];
}

class GroupItem {
  String id;
  String name;
  String scenario;
  List<String> memberIds;

  GroupItem({
    required this.id,
    required this.name,
    required this.scenario,
    required this.memberIds,
  });
}

class PersonaItem {
  String id;
  String name;
  String gender;
  String age;
  String height;
  String weight;
  Map<String, String> extraAttributes;

  PersonaItem({
    required this.id,
    required this.name,
    this.gender = 'Male',
    this.age = '',
    this.height = '',
    this.weight = '',
    Map<String, String>? extraAttributes,
  }) : extraAttributes = extraAttributes ?? {};
}

class ChatSessionItem {
  String id;
  String targetId;
  bool isGroup;
  String title;
  List<ChatMessageItem> messages;

  ChatSessionItem({
    required this.id,
    required this.targetId,
    required this.isGroup,
    required this.title,
    required this.messages,
  });
}

class ChatMessageItem {
  final String id;
  final bool isUser;
  final List<String> alternates;
  int activeIdx;
  String status; // DONE | STREAMING | INTERRUPTED
  String? requestId;
  final String? speakerName;

  ChatMessageItem({
    required this.id,
    required this.isUser,
    required this.alternates,
    this.activeIdx = 0,
    this.status = 'DONE',
    this.requestId,
    this.speakerName,
  });

  String get activeText =>
      alternates.isNotEmpty ? alternates[activeIdx.clamp(0, alternates.length - 1)] : '';
}

class AiChatDesktopApp extends StatefulWidget {
  const AiChatDesktopApp({super.key});

  @override
  State<AiChatDesktopApp> createState() => _AiChatDesktopAppState();
}

class _AiChatDesktopAppState extends State<AiChatDesktopApp> {
  bool _isDark = true;
  Color _accentColor = const Color(0xFF5E9E8B);
  Color _bgColor = const Color(0xFF0E1013);

  @override
  Widget build(BuildContext context) {
    final surface = _isDark
        ? Color.lerp(_bgColor, Colors.white, 0.04)!
        : Colors.white;
    // Calm low-glare text color (matches public/styles.css, avoids harsh pure white)
    final textPrimary = _isDark ? const Color(0xFFD8D5CD) : const Color(0xFF1F2328);
    final subtleBorder = textPrimary.withValues(alpha: 0.09);

    return MaterialApp(
      title: 'AI Character Chat — Local',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: _isDark ? Brightness.dark : Brightness.light,
        useMaterial3: true,
        scaffoldBackgroundColor: _bgColor,
        dividerColor: subtleBorder,
        colorScheme: ColorScheme(
          brightness: _isDark ? Brightness.dark : Brightness.light,
          primary: _accentColor,
          onPrimary: Colors.white,
          secondary: _accentColor,
          onSecondary: Colors.white,
          error: const Color(0xFFD96B6B),
          onError: Colors.white,
          surface: surface,
          onSurface: textPrimary,
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: _isDark ? const Color(0xFF14171C) : const Color(0xFFF3F1EC),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: BorderSide(color: subtleBorder),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: BorderSide(color: _accentColor.withValues(alpha: 0.7)),
          ),
        ),
      ),
      home: DesktopMainScreen(
        isDark: _isDark,
        accentColor: _accentColor,
        bgColor: _bgColor,
        onThemeChanged: (dark, accent, bg) => setState(() {
          _isDark = dark;
          _accentColor = accent;
          _bgColor = bg;
        }),
      ),
    );
  }
}

class DesktopMainScreen extends StatefulWidget {
  final bool isDark;
  final Color accentColor;
  final Color bgColor;
  final void Function(bool dark, Color accent, Color bg) onThemeChanged;

  const DesktopMainScreen({
    super.key,
    required this.isDark,
    required this.accentColor,
    required this.bgColor,
    required this.onThemeChanged,
  });

  @override
  State<DesktopMainScreen> createState() => _DesktopMainScreenState();
}

class _DesktopMainScreenState extends State<DesktopMainScreen> {
  final DesktopL10n _l10n = DesktopL10n();

  int _sidebarTab = 0; // 0 = Characters, 1 = Group Chats
  bool _showSettings = false;
  int _settingsTab = 0;

  String _searchQuery = '';
  final List<CharacterItem> _characters = [];
  final List<GroupItem> _groups = [];
  final List<PersonaItem> _personas = [
    PersonaItem(id: 'default_persona', name: 'User', gender: 'Male', age: '20'),
  ];
  PersonaItem? _selectedPersona;

  CharacterItem? _selectedChar;
  GroupItem? _selectedGroup;
  final List<ChatSessionItem> _sessions = [];
  ChatSessionItem? _activeSession;

  // Memory per targetId
  final Map<String, MemoryData> _memories = {};
  final Map<String, String> _activePersonaPerTarget = {};

  final TextEditingController _inputCtrl = TextEditingController();
  final ScrollController _scrollCtrl = ScrollController();

  // Configuration (matching scripts/settings.html)
  String _baseUrl = '';
  String _apiKey = 'sk-kaggle-local';
  String _modelAlias = 'character1';
  bool _revealApiKey = false;
  String _kaggleUser = '';
  String _kaggleKey = '';
  bool _revealKaggleKey = false;
  String _kaggleKernelSlug = 'aichat-kaggle-server';
  String _kaggleDatasetSlug = 'aichat-kaggle-tunnel';
  bool _heartbeatEnabled = true;
  bool _sseStreamingEnabled = true;
  bool _foregroundEnabled = true;
  bool _recallEnabled = true;
  String _connectionTestMsg = '';

  // Sampler
  double _temperature = 0.8;
  double _topP = 0.95;
  double _dryMultiplier = 0.8;
  int _maxTokens = 1024;

  // Sync QR
  bool _syncExposeTunnel = false;
  bool _syncCheckDiff = true;
  final Map<String, bool> _syncCategories = {
    'Characters': true,
    'Personas': true,
    'Private Chats': true,
    'Group Chats': true,
    'Memory & Summary': true,
    'Avatars (Images)': true,
  };

  // Appearance & Accessibility & Backup
  String _themeMode = 'dark'; // 'system' | 'dark' | 'light'
  String _fontSizePreset = 'medium'; // 'small' | 'medium' | 'large'
  double get _chatFontSize =>
      _fontSizePreset == 'small' ? 14.0 : (_fontSizePreset == 'large' ? 18.0 : 16.0);
  Color _draftAccent = const Color(0xFF5E9E8B);
  Color _draftBg = const Color(0xFF0E1013);
  String _personaExtraKey = 'Pekerjaan';
  String _personaExtraVal = '';
  bool _personaSavedIndicator = false;
  bool _themeSavedIndicator = false;
  String _uiLang = 'ID';
  bool _autoTranslateUi = false;
  String _imageProvider = 'pinterest';
  String _aipackScope = 'full';
  String _aipackPassword = '';
  bool _revealAipackPwd = false;
  bool _aipackSmartImport = true;

  bool _isGenerating = false;

  @override
  void initState() {
    super.initState();
    _selectedPersona = _personas.first;
    _initPersistentState();
  }

  Future<void> _initPersistentState() async {
    final savedSettings = await DesktopDb.getAllSettings();
    if (savedSettings.isNotEmpty) {
      _baseUrl = savedSettings['baseUrl'] ?? _baseUrl;
      _apiKey = savedSettings['apiKey']?.isNotEmpty == true ? savedSettings['apiKey']! : _apiKey;
      _kaggleUser = savedSettings['kaggleUser'] ?? _kaggleUser;
      _kaggleKey = savedSettings['kaggleKey'] ?? _kaggleKey;
      _uiLang = savedSettings['uiLang'] ?? _uiLang;
      _imageProvider = savedSettings['imageProvider'] ?? _imageProvider;
      _autoTranslateUi = savedSettings['autoTranslateUi'] == 'true';
    }
    await _l10n.load(_uiLang);

    var dbChars = await DesktopDb.getCharacters();
    if (dbChars.isEmpty) {
      await _seedDefaultCharactersToDb();
      dbChars = await DesktopDb.getCharacters();
    }

    final loadedChars = dbChars.map((r) {
      final b64 = (r['avatarBase64'] ?? '').toString();
      Uint8List? bytes;
      if (b64.isNotEmpty) {
        try {
          bytes = base64Decode(b64);
        } catch (_) {}
      }
      return CharacterItem(
        id: r['id'] as String,
        name: r['name'] as String,
        gender: (r['gender'] ?? '') as String,
        age: (r['age'] ?? '') as String,
        personality: (r['personality'] ?? '') as String,
        scenario: (r['scenario'] ?? '') as String,
        firstMessage: (r['firstMessage'] ?? '') as String,
        exampleDialogue: (r['exampleDialogue'] ?? '') as String,
        systemPrompt: (r['systemPrompt'] ?? '') as String,
        avatarBytes: bytes,
      );
    }).toList();

    final dbSessions = await DesktopDb.getSessions();
    final loadedSessions = <ChatSessionItem>[];
    for (final s in dbSessions) {
      final sId = s['id'] as String;
      final dbMsgs = await DesktopDb.getMessages(sId);
      final msgs = dbMsgs.map((m) {
        final alts = (jsonDecode(m['alternatesJson'] as String) as List).map((e) => e.toString()).toList();
        return ChatMessageItem(
          id: m['id'] as String,
          isUser: (m['isUser'] as int) == 1,
          alternates: alts,
          activeIdx: m['activeIdx'] as int,
          status: m['status'] as String,
          requestId: (m['requestId'] ?? '').toString().isEmpty ? null : m['requestId'] as String,
          speakerName: (m['speakerName'] ?? '').toString().isEmpty ? null : m['speakerName'] as String,
        );
      }).toList();
      loadedSessions.add(
        ChatSessionItem(
          id: sId,
          targetId: s['targetId'] as String,
          isGroup: (s['isGroup'] as int) == 1,
          title: s['title'] as String,
          messages: msgs,
        ),
      );
    }

    final dbMems = await DesktopDb.getMemories();
    for (final m in dbMems) {
      final tid = m['targetId'] as String;
      List<String> facts = [];
      List<String> events = [];
      try {
        final fRaw = (m['factsJson'] ?? '').toString();
        if (fRaw.isNotEmpty) facts = (jsonDecode(fRaw) as List).map((e) => e.toString()).toList();
      } catch (_) {}
      try {
        final eRaw = (m['eventsJson'] ?? '').toString();
        if (eRaw.isNotEmpty) events = (jsonDecode(eRaw) as List).map((e) => e.toString()).toList();
      } catch (_) {}
      _memories[tid] = MemoryData(
        facts: facts,
        events: events,
        summary: (m['summary'] ?? '') as String,
      );
      final pid = (m['activePersonaId'] ?? '') as String;
      if (pid.isNotEmpty) _activePersonaPerTarget[tid] = pid;
    }

    if (mounted) {
      setState(() {
        _characters
          ..clear()
          ..addAll(loadedChars);
        _sessions
          ..clear()
          ..addAll(loadedSessions);
        // Never auto-select a character on startup; show Welcome Screen
        _selectedChar = null;
        _selectedGroup = null;
        _activeSession = null;
      });
    }
  }

  Future<void> _seedDefaultCharactersToDb() async {
    try {
      final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
      final charAssets = manifest
          .listAssets()
          .where((p) => p.startsWith('assets/default_characters/') && p.endsWith('.json'))
          .toList();

      for (final assetPath in charAssets) {
        final raw = await rootBundle.loadString(assetPath);
        final map = jsonDecode(raw) as Map<String, dynamic>;
        final avatarStr = (map['avatar'] ?? '').toString();
        final b64 = avatarStr.contains('base64,') ? avatarStr.split('base64,').last : '';
        await DesktopDb.upsertCharacter(
          id: (map['id'] ?? '').toString(),
          name: (map['name'] ?? 'Character').toString(),
          gender: (map['gender'] ?? '').toString(),
          age: (map['age'] ?? '').toString(),
          personality: (map['personality'] ?? '').toString(),
          scenario: (map['scenario'] ?? '').toString(),
          firstMessage: (map['firstMessage'] ?? '').toString(),
          exampleDialogue: (map['exampleDialogue'] ?? '').toString(),
          systemPrompt: (map['systemPrompt'] ?? '').toString(),
          avatarBase64: b64,
        );
      }
    } catch (_) {}
  }

  String _activeUserName(String targetId) {
    final pid = _activePersonaPerTarget[targetId];
    if (pid != null) {
      final found = _personas.where((p) => p.id == pid).firstOrNull;
      if (found != null) return found.name;
    }
    return _personas.firstOrNull?.name ?? 'User';
  }

  void _openCharacter(CharacterItem char, {bool forceNewSession = false}) {
    _selectedChar = char;
    _selectedGroup = null;
    final existing = _sessions.where((s) => !s.isGroup && s.targetId == char.id).toList();
    if (existing.isEmpty || forceNewSession) {
      final userName = _activeUserName(char.id);
      final msgs = <ChatMessageItem>[];
      if (char.firstMessage.isNotBlank) {
        msgs.add(
          ChatMessageItem(
            id: 'g_${DateTime.now().millisecondsSinceEpoch}',
            isUser: false,
            alternates: [char.firstMessage.replaceAll(RegExp(r'\{\{user\}\}', caseSensitive: false), userName)],
          ),
        );
      }
      final newSess = ChatSessionItem(
        id: 'sess_${DateTime.now().millisecondsSinceEpoch}',
        targetId: char.id,
        isGroup: false,
        title: 'New Chat',
        messages: msgs,
      );
      _sessions.insert(0, newSess);
      _activeSession = newSess;
      DesktopDb.upsertSession(id: newSess.id, targetId: newSess.targetId, isGroup: false, title: newSess.title);
      for (final m in msgs) {
        DesktopDb.upsertMessage(
          id: m.id,
          sessionId: newSess.id,
          isUser: m.isUser,
          alternates: m.alternates,
          activeIdx: m.activeIdx,
          status: m.status,
        );
      }
    } else {
      _activeSession = existing.first;
    }
    setState(() => _showSettings = false);
  }

  void _openGroup(GroupItem group, {bool forceNewSession = false}) {
    _selectedGroup = group;
    _selectedChar = null;
    final existing = _sessions.where((s) => s.isGroup && s.targetId == group.id).toList();
    if (existing.isEmpty || forceNewSession) {
      final newSess = ChatSessionItem(
        id: 'gsess_${DateTime.now().millisecondsSinceEpoch}',
        targetId: group.id,
        isGroup: true,
        title: 'New Chat',
        messages: [],
      );
      _sessions.insert(0, newSess);
      _activeSession = newSess;
      DesktopDb.upsertSession(id: newSess.id, targetId: newSess.targetId, isGroup: true, title: newSess.title);
    } else {
      _activeSession = existing.first;
    }
    setState(() => _showSettings = false);
  }

  Future<void> _sendMessage() async {
    final text = _inputCtrl.text.trim();
    final sess = _activeSession;
    if (text.isEmpty || sess == null || _isGenerating) return;
    _inputCtrl.clear();

    if (sess.messages.where((m) => m.isUser).isEmpty) {
      sess.title = text.length > 28 ? '${text.substring(0, 28)}…' : text;
      DesktopDb.upsertSession(id: sess.id, targetId: sess.targetId, isGroup: sess.isGroup, title: sess.title);
    }

    final userMsg = ChatMessageItem(
      id: 'u_${DateTime.now().millisecondsSinceEpoch}',
      isUser: true,
      alternates: [text],
    );
    setState(() {
      sess.messages.add(userMsg);
      _isGenerating = true;
    });
    DesktopDb.upsertMessage(
      id: userMsg.id,
      sessionId: sess.id,
      isUser: true,
      alternates: userMsg.alternates,
      activeIdx: 0,
      status: 'DONE',
    );
    _scrollToBottom();

    await _generateReply(sess, text);
  }

  Future<void> _generateReply(ChatSessionItem sess, String lastUserText, {ChatMessageItem? regenerateMsg}) async {
    if (_baseUrl.isEmpty) {
      setState(() {
        sess.messages.add(
          ChatMessageItem(
            id: 'a_${DateTime.now().millisecondsSinceEpoch}',
            isUser: false,
            alternates: ['*Belum terhubung ke server LLM.* Buka **Settings → Configuration** untuk mengisi URL Cloudflare Tunnel atau Kaggle Token.'],
          ),
        );
        _isGenerating = false;
      });
      _scrollToBottom();
      return;
    }

    CharacterItem? responder = _selectedChar;
    if (sess.isGroup && _selectedGroup != null) {
      final members = _characters.where((c) => _selectedGroup!.memberIds.contains(c.id)).toList();
      responder = members.where((c) => lastUserText.toLowerCase().contains('@${c.name.toLowerCase()}')).firstOrNull ??
          (members.isNotEmpty ? members[Random().nextInt(members.length)] : null);
    }
    if (responder == null) {
      setState(() => _isGenerating = false);
      return;
    }

    final reqId = 'req_${DateTime.now().millisecondsSinceEpoch}_${Random().nextInt(9999)}';
    final aiMsg = regenerateMsg ??
        ChatMessageItem(
          id: 'a_${DateTime.now().millisecondsSinceEpoch}',
          isUser: false,
          alternates: [''],
          status: 'STREAMING',
          requestId: reqId,
          speakerName: sess.isGroup ? responder.name : null,
        );

    setState(() {
      if (regenerateMsg != null) {
        regenerateMsg.alternates.add('');
        regenerateMsg.activeIdx = regenerateMsg.alternates.length - 1;
        regenerateMsg.status = 'STREAMING';
        regenerateMsg.requestId = reqId;
      } else {
        sess.messages.add(aiMsg);
      }
      _isGenerating = true;
    });

    try {
      final userName = _activeUserName(sess.targetId);
      final memData = _memories[sess.targetId];
      final memParts = <String>[];
      if (memData != null) {
        if (memData.facts.isNotEmpty) memParts.add('Facts: ${memData.facts.join('; ')}');
        if (memData.events.isNotEmpty) memParts.add('Events: ${memData.events.join('; ')}');
        if (memData.summary.isNotBlank) memParts.add('Summary: ${memData.summary}');
      }
      final memText = memParts.join('\n');
      final sysPrompt = '${responder.systemPrompt}\n${responder.personality}'
              '${responder.scenario.isNotBlank ? '\n[Scenario]\n${responder.scenario}' : ''}'
              '${responder.exampleDialogue.isNotBlank ? '\n[Example Dialogue]\n${responder.exampleDialogue}' : ''}'
              '${memText.isNotBlank ? '\n[Memory]\n$memText' : ''}'
          .replaceAll(RegExp(r'\{\{user\}\}', caseSensitive: false), userName);

      final client = http.Client();
      final req = http.Request('POST', Uri.parse('${_baseUrl.replaceAll(RegExp(r'/+$'), '')}/v1/chat/completions'));
      req.headers['Authorization'] = 'Bearer $_apiKey';
      req.headers['Content-Type'] = 'application/json';
      req.headers['x-request-id'] = reqId;
      req.body = jsonEncode({
        'model': _modelAlias,
        'stream': _sseStreamingEnabled,
        'temperature': _temperature,
        'top_p': _topP,
        'dry_multiplier': _dryMultiplier,
        'max_tokens': _maxTokens,
        'messages': [
          {'role': 'system', 'content': sysPrompt},
          ...sess.messages.where((m) => m != aiMsg).map((m) => {'role': m.isUser ? 'user' : 'assistant', 'content': m.activeText}),
        ],
      });

      final streamed = await client.send(req);
      final buffer = StringBuffer();
      await for (final chunk in streamed.stream.transform(utf8.decoder)) {
        for (final line in chunk.split('\n')) {
          if (!line.startsWith('data:')) continue;
          final payload = line.substring(5).trim();
          if (payload == '[DONE]') {
            aiMsg.status = 'DONE';
            continue;
          }
          try {
            final data = jsonDecode(payload);
            final token = data['choices']?[0]?['delta']?['content'] ?? '';
            if (token is String && token.isNotEmpty) {
              buffer.write(token);
              setState(() => aiMsg.alternates[aiMsg.activeIdx] = buffer.toString());
              _scrollToBottom();
            }
          } catch (_) {}
        }
      }
      setState(() => aiMsg.status = 'DONE');
      DesktopDb.upsertMessage(
        id: aiMsg.id,
        sessionId: sess.id,
        isUser: false,
        alternates: aiMsg.alternates,
        activeIdx: aiMsg.activeIdx,
        status: aiMsg.status,
        requestId: aiMsg.requestId,
        speakerName: aiMsg.speakerName,
      );
      client.close();
    } catch (_) {
      setState(() => aiMsg.status = 'INTERRUPTED');
      DesktopDb.upsertMessage(
        id: aiMsg.id,
        sessionId: sess.id,
        isUser: false,
        alternates: aiMsg.alternates,
        activeIdx: aiMsg.activeIdx,
        status: 'INTERRUPTED',
        requestId: aiMsg.requestId,
        speakerName: aiMsg.speakerName,
      );
    } finally {
      setState(() => _isGenerating = false);
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(
          _scrollCtrl.position.maxScrollExtent,
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_showSettings) {
      return _buildFullSettingsPage();
    }

    final sidebarBg = widget.isDark ? const Color(0xFF13161B) : const Color(0xFFF1EFEA);
    final borderCol = Theme.of(context).dividerColor;
    final activeTargetId = _selectedChar?.id ?? _selectedGroup?.id;
    final targetSessions = activeTargetId == null
        ? <ChatSessionItem>[]
        : _sessions.where((s) => s.targetId == activeTargetId).toList();

    return Scaffold(
      body: Row(
        children: [
          // ═══ SIDEBAR (Matches public/index.html 1:1) ═══
          Container(
            width: 280,
            decoration: BoxDecoration(
              color: sidebarBg,
              border: Border(right: BorderSide(color: borderCol)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 10, 10),
                  child: Row(
                    children: [
                      Text('✦', style: TextStyle(color: widget.accentColor, fontSize: 18)),
                      const SizedBox(width: 8),
                      const Text('AI Chat', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                      const Spacer(),
                      IconButton(
                        tooltip: 'Settings',
                        icon: const Icon(Icons.settings_outlined, size: 19),
                        onPressed: () => setState(() => _showSettings = true),
                      ),
                    ],
                  ),
                ),

                // Tabs
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: _SidebarTabButton(
                          label: _l10n.t('sidebar.tab_characters', 'Characters'),
                          active: _sidebarTab == 0,
                          accent: widget.accentColor,
                          onTap: () => setState(() => _sidebarTab = 0),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: _SidebarTabButton(
                          label: _l10n.t('sidebar.tab_groups', 'Group Chats'),
                          active: _sidebarTab == 1,
                          accent: widget.accentColor,
                          onTap: () => setState(() => _sidebarTab = 1),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),

                // + New Character / + New Group button
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () => _sidebarTab == 0 ? _showCharacterDialog() : _showGroupDialog(),
                      icon: const Icon(Icons.add, size: 16),
                      label: Text(_sidebarTab == 0 ? 'New Character' : 'New Group', style: const TextStyle(fontSize: 13)),
                      style: OutlinedButton.styleFrom(
                        side: BorderSide(color: borderCol),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),

                // Search
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: TextField(
                    onChanged: (v) => setState(() => _searchQuery = v),
                    style: const TextStyle(fontSize: 13),
                    decoration: InputDecoration(
                      isDense: true,
                      prefixIcon: const Icon(Icons.search, size: 16),
                      hintText: _sidebarTab == 0 ? 'Search characters…' : 'Search groups…',
                      contentPadding: const EdgeInsets.symmetric(vertical: 8),
                    ),
                  ),
                ),
                const SizedBox(height: 8),

                // Character / Group List
                Expanded(
                  flex: 3,
                  child: _sidebarTab == 0
                      ? ListView(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          children: _characters
                              .where((c) => c.name.toLowerCase().contains(_searchQuery.toLowerCase()))
                              .map((c) {
                            final selected = _selectedChar?.id == c.id;
                            return ListTile(
                              dense: true,
                              selected: selected,
                              selectedTileColor: widget.accentColor.withValues(alpha: 0.14),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                              leading: CircleAvatar(
                                radius: 17,
                                backgroundImage: c.avatarBytes != null ? MemoryImage(c.avatarBytes!) : null,
                                child: c.avatarBytes == null ? Text(c.name.substring(0, 1).toUpperCase()) : null,
                              ),
                              title: Text(c.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                              subtitle: Text(c.personality, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11)),
                              onTap: () => _openCharacter(c),
                            );
                          }).toList(),
                        )
                      : ListView(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          children: _groups
                              .where((g) => g.name.toLowerCase().contains(_searchQuery.toLowerCase()))
                              .map((g) {
                            final selected = _selectedGroup?.id == g.id;
                            return ListTile(
                              dense: true,
                              selected: selected,
                              selectedTileColor: widget.accentColor.withValues(alpha: 0.14),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                              leading: const CircleAvatar(radius: 17, child: Icon(Icons.group, size: 17)),
                              title: Text(g.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                              subtitle: Text(g.scenario, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11)),
                              onTap: () => _openGroup(g),
                            );
                          }).toList(),
                        ),
                ),

                // Chat History section in Sidebar
                if (targetSessions.isNotEmpty) ...[
                  Divider(height: 1, color: borderCol),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 10, 14, 4),
                    child: Text(
                      'CHAT HISTORY',
                      style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, letterSpacing: 0.8, color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.5)),
                    ),
                  ),
                  Expanded(
                    flex: 2,
                    child: ListView(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      children: targetSessions.map((s) {
                        final isCurrent = _activeSession?.id == s.id;
                        return ListTile(
                          dense: true,
                          selected: isCurrent,
                          selectedTileColor: widget.accentColor.withValues(alpha: 0.12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          leading: const Icon(Icons.chat_bubble_outline, size: 15),
                          title: Text(s.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5)),
                          trailing: IconButton(
                            icon: const Icon(Icons.delete_outline, size: 15),
                            onPressed: () {
                              DesktopDb.deleteSession(s.id);
                              setState(() {
                                _sessions.remove(s);
                                if (_activeSession == s) _activeSession = null;
                              });
                            },
                          ),
                          onTap: () => setState(() => _activeSession = s),
                        );
                      }).toList(),
                    ),
                  ),
                ],
              ],
            ),
          ),

          // ═══ MAIN AREA (Welcome Screen or Active Chat) ═══
          Expanded(
            child: _activeSession == null ? _buildWelcomeScreen() : _buildChatView(),
          ),
        ],
      ),
    );
  }

  Widget _buildWelcomeScreen() {
    final textPrimary = Theme.of(context).colorScheme.onSurface;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('✦', style: TextStyle(fontSize: 40, color: widget.accentColor)),
              const SizedBox(height: 12),
              const Text('AI Character Chat', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              Text(
                'Pilih karakter di sidebar kiri untuk memulai obrolan, buat karakter baru, atau atur koneksi Kaggle di Settings.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14, height: 1.5, color: textPrimary.withValues(alpha: 0.72)),
              ),
              const SizedBox(height: 24),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                alignment: WrapAlignment.center,
                children: [
                  FilledButton.icon(
                    onPressed: () => _showCharacterDialog(),
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('New Character'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => setState(() => _showSettings = true),
                    icon: const Icon(Icons.settings_outlined, size: 18),
                    label: const Text('Open Settings'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildChatView() {
    final sess = _activeSession!;
    final title = _selectedChar?.name ?? _selectedGroup?.name ?? 'Chat';
    final borderCol = Theme.of(context).dividerColor;

    return Column(
      children: [
        // Top Header (matches web: Avatar + Name + Edit + Memory + Sampler + New Chat)
        Container(
          height: 58,
          padding: const EdgeInsets.symmetric(horizontal: 18),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: borderCol)),
          ),
          child: Row(
            children: [
              if (_selectedChar != null)
                CircleAvatar(
                  radius: 17,
                  backgroundImage: _selectedChar!.avatarBytes != null ? MemoryImage(_selectedChar!.avatarBytes!) : null,
                  child: _selectedChar!.avatarBytes == null ? Text(title.substring(0, 1).toUpperCase()) : null,
                )
              else
                const CircleAvatar(radius: 17, child: Icon(Icons.group, size: 17)),
              const SizedBox(width: 10),
              Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                  Text(
                    _isGenerating ? 'Generating…' : (_baseUrl.isEmpty ? 'Offline (Belum terhubung Kaggle)' : '● Connected'),
                    style: TextStyle(fontSize: 11, color: widget.accentColor),
                  ),
                ],
              ),
              const Spacer(),
              IconButton(
                tooltip: 'New Chat',
                icon: const Icon(Icons.add_comment_outlined, size: 19),
                onPressed: () {
                  if (_selectedChar != null) _openCharacter(_selectedChar!, forceNewSession: true);
                  if (_selectedGroup != null) _openGroup(_selectedGroup!, forceNewSession: true);
                },
              ),
              if (_selectedChar != null)
                IconButton(
                  tooltip: 'Edit Character',
                  icon: const Icon(Icons.edit_outlined, size: 19),
                  onPressed: () => _showCharacterDialog(existing: _selectedChar),
                ),
              IconButton(
                tooltip: 'View Memory',
                icon: const Icon(Icons.schedule, size: 19),
                onPressed: () => _showMemoryModal(sess),
              ),
            ],
          ),
        ),

        // Messages List
        Expanded(
          child: ListView.builder(
            controller: _scrollCtrl,
            padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 16),
            itemCount: sess.messages.length,
            itemBuilder: (context, idx) {
              final msg = sess.messages[idx];
              return _EditorialBubble(
                msg: msg,
                fontSize: _chatFontSize,
                accent: widget.accentColor,
                onPrevAlt: msg.alternates.length > 1 && msg.activeIdx > 0
                    ? () => setState(() => msg.activeIdx--)
                    : null,
                onNextAlt: msg.alternates.length > 1 && msg.activeIdx < msg.alternates.length - 1
                    ? () => setState(() => msg.activeIdx++)
                    : null,
                onRegenerate: !msg.isUser && !_isGenerating
                    ? () => _generateReply(sess, '', regenerateMsg: msg)
                    : null,
                onEdit: () => _showEditMessageDialog(msg),
                onDelete: () {
                  DesktopDb.deleteMessage(msg.id);
                  setState(() => sess.messages.remove(msg));
                },
              );
            },
          ),
        ),

        // Calm Input Bar (matches web)
        Container(
          padding: const EdgeInsets.fromLTRB(24, 10, 24, 18),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: borderCol),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: TextField(
                    controller: _inputCtrl,
                    minLines: 1,
                    maxLines: 5,
                    onSubmitted: (_) => _sendMessage(),
                    style: TextStyle(fontSize: 14.5, color: Theme.of(context).colorScheme.onSurface),
                    decoration: InputDecoration(
                      hintText: 'Tulis pesan untuk $title…',
                      filled: false,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(vertical: 10),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  onPressed: _isGenerating ? null : _sendMessage,
                  icon: const Icon(Icons.arrow_upward, size: 18),
                  tooltip: 'Send',
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // ═══ FULL SETTINGS PAGE (Matches scripts/settings.html 1:1) ═══
  Widget _buildFullSettingsPage() {
    final borderCol = Theme.of(context).dividerColor;
    final tabs = [
      (Icons.dns_outlined, 'Configuration'),
      (Icons.qr_code_2, 'Sync (QR)'),
      (Icons.person_outline, 'Persona'),
      (Icons.palette_outlined, 'Appearance'),
      (Icons.accessibility_new, 'Accessibility'),
      (Icons.notifications_outlined, 'Notifications'),
      (Icons.inventory_2_outlined, '.AIPack Backup'),
    ];

    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1020),
          child: Column(
            children: [
              // Topbar matching settings.html
              Container(
                height: 60,
                padding: const EdgeInsets.symmetric(horizontal: 20),
                decoration: BoxDecoration(border: Border(bottom: BorderSide(color: borderCol))),
                child: Row(
                  children: [
                    IconButton(
                      icon: const Icon(Icons.arrow_back),
                      onPressed: () => setState(() => _showSettings = false),
                    ),
                    const SizedBox(width: 8),
                    const Text('Settings', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Left Nav
                    SizedBox(
                      width: 220,
                      child: ListView.builder(
                        padding: const EdgeInsets.all(14),
                        itemCount: tabs.length,
                        itemBuilder: (context, i) {
                          final active = _settingsTab == i;
                          return ListTile(
                            dense: true,
                            selected: active,
                            selectedTileColor: widget.accentColor.withValues(alpha: 0.14),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            leading: Icon(tabs[i].$1, size: 18),
                            title: Text(tabs[i].$2, style: TextStyle(fontSize: 13.5, fontWeight: active ? FontWeight.w600 : FontWeight.w400)),
                            onTap: () => setState(() => _settingsTab = i),
                          );
                        },
                      ),
                    ),
                    VerticalDivider(width: 1, color: borderCol),
                    // Right Panel
                    Expanded(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.all(28),
                        child: _buildSettingsTabContent(),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSettingsTabContent() {
    switch (_settingsTab) {
      case 0: // Configuration (matching scripts/settings.html)
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _badge('1. DIRECT LLM CONNECTION'),
            const Text('Backend Connection (Manual / Tunnel)', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
            const SizedBox(height: 12),
            TextFormField(
              initialValue: _baseUrl,
              onChanged: (v) {
                _baseUrl = v.trim();
                DesktopDb.setSetting('baseUrl', _baseUrl);
              },
              decoration: const InputDecoration(labelText: 'Backend Base URL (https://xxxx.trycloudflare.com)'),
            ),
            const SizedBox(height: 12),
            TextFormField(
              initialValue: _apiKey,
              obscureText: !_revealApiKey,
              onChanged: (v) {
                _apiKey = v.trim();
                DesktopDb.setSetting('apiKey', _apiKey);
              },
              decoration: InputDecoration(
                labelText: 'API Key',
                suffixIcon: TextButton(
                  onPressed: () => setState(() => _revealApiKey = !_revealApiKey),
                  child: Text(_revealApiKey ? 'Hide' : 'Reveal'),
                ),
              ),
            ),
            const SizedBox(height: 12),
            TextFormField(
              initialValue: _modelAlias,
              onChanged: (v) => _modelAlias = v.trim(),
              decoration: const InputDecoration(labelText: 'Model Alias'),
            ),
            const Divider(height: 36),
            _badge('2. KAGGLE REMOTE RUNNER (NO BROWSER)'),
            const Text('Kaggle Token & Auto-Tunnel', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    initialValue: _kaggleUser,
                    onChanged: (v) {
                      _kaggleUser = v.trim();
                      DesktopDb.setSetting('kaggleUser', _kaggleUser);
                    },
                    decoration: const InputDecoration(labelText: 'Kaggle Username'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    initialValue: _kaggleKey,
                    obscureText: !_revealKaggleKey,
                    onChanged: (v) {
                      _kaggleKey = v.trim();
                      DesktopDb.setSetting('kaggleKey', _kaggleKey);
                    },
                    decoration: InputDecoration(
                      labelText: 'Kaggle API Token / Key',
                      suffixIcon: TextButton(
                        onPressed: () => setState(() => _revealKaggleKey = !_revealKaggleKey),
                        child: Text(_revealKaggleKey ? 'Hide' : 'Reveal'),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    initialValue: _kaggleKernelSlug,
                    onChanged: (v) => _kaggleKernelSlug = v.trim(),
                    decoration: const InputDecoration(labelText: 'Kernel Slug'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    initialValue: _kaggleDatasetSlug,
                    onChanged: (v) => _kaggleDatasetSlug = v.trim(),
                    decoration: const InputDecoration(labelText: 'Tunnel Dataset Slug'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            SwitchListTile(
              title: const Text('Heartbeat Otomatis (60 detik)'),
              subtitle: const Text('Menjaga watchdog 30 menit Kaggle agar GPU tidak mati saat app aktif.'),
              value: _heartbeatEnabled,
              onChanged: (v) => setState(() => _heartbeatEnabled = v),
            ),
            const Divider(height: 36),
            _badge('3. STREAMING & NETWORK RESILIENCE'),
            SwitchListTile(
              title: const Text('SSE Token Streaming'),
              value: _sseStreamingEnabled,
              onChanged: (v) => setState(() => _sseStreamingEnabled = v),
            ),
            SwitchListTile(
              title: const Text('Recall Chat dari Kaggle Gateway (Unique Request ID)'),
              subtitle: const Text('Memulihkan hasil utuh jika koneksi terputus di tengah generasi.'),
              value: _recallEnabled,
              onChanged: (v) => setState(() => _recallEnabled = v),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                OutlinedButton(
                  onPressed: () async {
                    if (_baseUrl.isEmpty) {
                      setState(() => _connectionTestMsg = 'Isi Backend Base URL terlebih dahulu.');
                      return;
                    }
                    try {
                      final r = await http.get(Uri.parse('$_baseUrl/health'));
                      setState(() => _connectionTestMsg = 'Status HTTP ${r.statusCode}');
                    } catch (e) {
                      setState(() => _connectionTestMsg = 'Gagal: $e');
                    }
                  },
                  child: const Text('Test Connection'),
                ),
                const SizedBox(width: 10),
                if (_connectionTestMsg.isNotEmpty) Text(_connectionTestMsg, style: TextStyle(color: widget.accentColor)),
              ],
            ),
          ],
        );

      case 1: // Sync (QR)
        final qrData = jsonEncode({
          'url': 'http://192.168.1.15:48321/sync',
          'token': 'ephem_desktop_${DateTime.now().millisecondsSinceEpoch}',
          'deviceName': 'Windows-Desktop',
        });
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _badge('LOCAL-FIRST NETWORK SYNC'),
            const Text('Sync PC ↔ Android (QR & Streaming)', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Theme.of(context).dividerColor),
              ),
              child: Row(
                children: [
                  Container(
                    color: Colors.white,
                    padding: const EdgeInsets.all(10),
                    child: QrImageView(data: qrData, size: 220),
                  ),
                  const SizedBox(width: 20),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Mode Penerima (Receive)', style: TextStyle(fontWeight: FontWeight.w600)),
                        const SizedBox(height: 6),
                        const Text('Scan QR ini dari aplikasi Android. Token kedaluwarsa dalam 5 menit.'),
                        CheckboxListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Ekspos via Cloudflare Tunnel (beda Wi-Fi)', style: TextStyle(fontSize: 13)),
                          value: _syncExposeTunnel,
                          onChanged: (v) => setState(() => _syncExposeTunnel = v ?? false),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 32),
            const Text('Mode Pengirim (Pilih Data)', style: TextStyle(fontWeight: FontWeight.w600)),
            ..._syncCategories.keys.map((k) => CheckboxListTile(
                  dense: true,
                  title: Text(k),
                  value: _syncCategories[k],
                  onChanged: (v) => setState(() => _syncCategories[k] = v ?? true),
                )),
            SwitchListTile(
              title: const Text('Cek Duplikat & Diff Otomatis (SHA-256)'),
              value: _syncCheckDiff,
              onChanged: (v) => setState(() => _syncCheckDiff = v),
            ),
          ],
        );

      case 2: // Persona (Matches public/settings.html 1:1)
        final activeP = _selectedPersona ?? _personas.first;
        final activeIdx = _personas.indexOf(activeP) + 1;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('User Personas', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
                      const SizedBox(height: 4),
                      Text(
                        'Manage the identities you use when conversing with characters or groups. Each character or group can remember a specific persona.',
                        style: TextStyle(fontSize: 13, color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7)),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                OutlinedButton(
                  onPressed: () {
                    final newP = PersonaItem(id: 'persona_${DateTime.now().millisecondsSinceEpoch}', name: 'New Persona');
                    setState(() {
                      _personas.add(newP);
                      _selectedPersona = newP;
                      _personaSavedIndicator = false;
                    });
                  },
                  child: const Text('+ New Persona'),
                ),
              ],
            ),
            const SizedBox(height: 16),
            // Horizontal Persona Selector Cards
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: _personas.map((p) {
                final isSel = p.id == activeP.id;
                return InkWell(
                  onTap: () => setState(() {
                    _selectedPersona = p;
                    _personaSavedIndicator = false;
                  }),
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    width: 170,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: isSel ? widget.accentColor.withValues(alpha: 0.14) : Theme.of(context).colorScheme.surface,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: isSel ? widget.accentColor : Theme.of(context).dividerColor,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5)),
                        const SizedBox(height: 2),
                        Text(
                          '${p.gender}${p.age.isNotEmpty ? ' • ${p.age}' : ''}',
                          style: TextStyle(fontSize: 11.5, color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.65)),
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 16),
            // Persona Editor Card
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Theme.of(context).dividerColor),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      _badge('Persona #$activeIdx'),
                      const Spacer(),
                      if (_personas.length > 1)
                        OutlinedButton(
                          style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFFD96B6B)),
                          onPressed: () {
                            setState(() {
                              _personas.remove(activeP);
                              _selectedPersona = _personas.first;
                            });
                          },
                          child: const Text('Delete Persona'),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Container(
                        width: 72,
                        height: 72,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: Theme.of(context).dividerColor),
                          color: widget.accentColor.withValues(alpha: 0.10),
                        ),
                        alignment: Alignment.center,
                        child: Text(activeP.name.isNotEmpty ? activeP.name.substring(0, 1).toUpperCase() : 'U',
                            style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w600)),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: TextFormField(
                          key: ValueKey('pname_${activeP.id}'),
                          initialValue: activeP.name,
                          onChanged: (v) => activeP.name = v,
                          decoration: const InputDecoration(
                            labelText: 'Name',
                            helperText: 'Used by characters to address you in conversation',
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          key: ValueKey('page_${activeP.id}'),
                          initialValue: activeP.age,
                          onChanged: (v) => activeP.age = v,
                          decoration: const InputDecoration(labelText: 'Age', hintText: '20'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          key: ValueKey('pgender_${activeP.id}'),
                          initialValue: activeP.gender,
                          decoration: const InputDecoration(labelText: 'Gender'),
                          items: const [
                            DropdownMenuItem(value: 'Male', child: Text('Male')),
                            DropdownMenuItem(value: 'Female', child: Text('Female')),
                            DropdownMenuItem(value: 'Non-binary', child: Text('Non-binary')),
                          ],
                          onChanged: (v) => setState(() => activeP.gender = v ?? 'Male'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          key: ValueKey('pheight_${activeP.id}'),
                          initialValue: activeP.height,
                          onChanged: (v) => activeP.height = v,
                          decoration: const InputDecoration(labelText: 'Height (cm)', hintText: '175'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextFormField(
                          key: ValueKey('pweight_${activeP.id}'),
                          initialValue: activeP.weight,
                          onChanged: (v) => activeP.weight = v,
                          decoration: const InputDecoration(labelText: 'Weight (kg)', hintText: '65'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  const Text('Additional Attributes (Optional)', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 8),
                  if (activeP.extraAttributes.isNotEmpty)
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: activeP.extraAttributes.entries
                          .map((e) => Chip(
                                label: Text('${e.key}: ${e.value}'),
                                onDeleted: () => setState(() => activeP.extraAttributes.remove(e.key)),
                              ))
                          .toList(),
                    ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      SizedBox(
                        width: 150,
                        child: DropdownButtonFormField<String>(
                          initialValue: _personaExtraKey,
                          items: const [
                            DropdownMenuItem(value: 'Pekerjaan', child: Text('Occupation')),
                            DropdownMenuItem(value: 'Hobi', child: Text('Hobby')),
                            DropdownMenuItem(value: 'Status', child: Text('Status')),
                            DropdownMenuItem(value: 'Kepribadian', child: Text('Personality')),
                          ],
                          onChanged: (v) => setState(() => _personaExtraKey = v ?? 'Pekerjaan'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          onChanged: (v) => _personaExtraVal = v,
                          decoration: const InputDecoration(hintText: 'Attribute value...'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton(
                        onPressed: () {
                          if (_personaExtraVal.trim().isEmpty) return;
                          setState(() {
                            activeP.extraAttributes[_personaExtraKey] = _personaExtraVal.trim();
                            _personaExtraVal = '';
                          });
                        },
                        child: const Text('+ Add'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      FilledButton(
                        onPressed: () => setState(() => _personaSavedIndicator = true),
                        child: const Text('Save Persona'),
                      ),
                      const SizedBox(width: 12),
                      if (_personaSavedIndicator)
                        Text('● Saved', style: TextStyle(color: widget.accentColor, fontSize: 13)),
                    ],
                  ),
                ],
              ),
            ),
          ],
        );

      case 3: // Appearance (Matches public/settings.html 1:1)
        final palettes = [
          ('Obsidian & Verdigris (Default)', true, const Color(0xFF5E9E8B), const Color(0xFF0E1013)),
          ('Slate & Nord Blue', true, const Color(0xFF6488A8), const Color(0xFF0F1318)),
          ('Warm Peat & Amber', true, const Color(0xFFC88A4B), const Color(0xFF141210)),
          ('Deep Forest & Moss', true, const Color(0xFF689D6A), const Color(0xFF101412)),
          ('Crimson Ink & Rose', true, const Color(0xFFB86B77), const Color(0xFF141012)),
          ('Alabaster & Deep Pine (Light)', false, const Color(0xFF2F6F5E), const Color(0xFFF6F7F8)),
        ];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Appearance & Theme', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            Text(
              'Calm, low-glare surfaces designed for long reading sessions. System mode is the default; switch modes or customize the surface and accent colors below.',
              style: TextStyle(fontSize: 13, color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7)),
            ),
            const SizedBox(height: 18),
            // Theme segmented bar: System | Dark | Light
            Row(
              children: [
                const SizedBox(width: 90, child: Text('Theme:', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500))),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'system', label: Text('System')),
                    ButtonSegment(value: 'dark', label: Text('Dark')),
                    ButtonSegment(value: 'light', label: Text('Light')),
                  ],
                  selected: {_themeMode},
                  onSelectionChanged: (s) {
                    final m = s.first;
                    setState(() => _themeMode = m);
                    final isDark = m != 'light';
                    widget.onThemeChanged(isDark, _draftAccent, isDark ? const Color(0xFF0E1013) : const Color(0xFFF8F6F1));
                  },
                ),
              ],
            ),
            const SizedBox(height: 14),
            // Font size segmented bar: Small | Medium | Large
            Row(
              children: [
                const SizedBox(width: 90, child: Text('Font size:', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500))),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'small', label: Text('Small')),
                    ButtonSegment(value: 'medium', label: Text('Medium')),
                    ButtonSegment(value: 'large', label: Text('Large')),
                  ],
                  selected: {_fontSizePreset},
                  onSelectionChanged: (s) => setState(() => _fontSizePreset = s.first),
                ),
              ],
            ),
            const SizedBox(height: 18),
            // Picker cards: Primary accent & Base surface
            Row(
              children: [
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.surface,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Theme.of(context).dividerColor),
                    ),
                    child: Row(
                      children: [
                        Container(width: 34, height: 34, decoration: BoxDecoration(color: _draftAccent, borderRadius: BorderRadius.circular(8))),
                        const SizedBox(width: 12),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Primary accent', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                            Text('#${_draftAccent.toARGB32().toRadixString(16).substring(2).toUpperCase()}',
                                style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.65))),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.surface,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Theme.of(context).dividerColor),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: _draftBg,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: Theme.of(context).dividerColor),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Base surface', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                            Text('#${_draftBg.toARGB32().toRadixString(16).substring(2).toUpperCase()}',
                                style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.65))),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            // Curated palettes swatches (two-tone circles matching settings.html)
            Row(
              children: [
                const Text('Curated palettes:', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500)),
                const SizedBox(width: 12),
                ...palettes.map((p) {
                  return Padding(
                    padding: const EdgeInsets.only(right: 10),
                    child: Tooltip(
                      message: p.$1,
                      child: InkWell(
                        onTap: () {
                          setState(() {
                            _themeMode = p.$2 ? 'dark' : 'light';
                            _draftAccent = p.$3;
                            _draftBg = p.$4;
                            _themeSavedIndicator = false;
                          });
                          widget.onThemeChanged(p.$2, p.$3, p.$4);
                        },
                        borderRadius: BorderRadius.circular(999),
                        child: Container(
                          width: 30,
                          height: 30,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [p.$3, p.$4],
                              stops: const [0.5, 0.5],
                            ),
                            border: Border.all(color: Theme.of(context).dividerColor, width: 1.5),
                          ),
                        ),
                      ),
                    ),
                  );
                }),
              ],
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                FilledButton(
                  onPressed: () {
                    DesktopDb.setSetting('themeMode', _themeMode);
                    DesktopDb.setSetting('fontSizePreset', _fontSizePreset);
                    setState(() => _themeSavedIndicator = true);
                  },
                  child: const Text('Apply & Save'),
                ),
                const SizedBox(width: 10),
                OutlinedButton(
                  onPressed: () {
                    setState(() {
                      _themeMode = 'dark';
                      _fontSizePreset = 'medium';
                      _draftAccent = const Color(0xFF5E9E8B);
                      _draftBg = const Color(0xFF0E1013);
                    });
                    widget.onThemeChanged(true, _draftAccent, _draftBg);
                  },
                  child: const Text('Reset to Default'),
                ),
                const SizedBox(width: 12),
                if (_themeSavedIndicator)
                  Text('● Saved', style: TextStyle(color: widget.accentColor, fontSize: 13)),
              ],
            ),
            const SizedBox(height: 22),
            const Text('Live preview', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Theme.of(context).dividerColor),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _EditorialBubble(
                    msg: ChatMessageItem(
                      id: 'prev1',
                      isUser: false,
                      alternates: ['The rain outside has settled into a quiet mist. Tell me what you would like to explore next.'],
                    ),
                    fontSize: _chatFontSize,
                    accent: widget.accentColor,
                    onEdit: () {},
                    onDelete: () {},
                  ),
                  _EditorialBubble(
                    msg: ChatMessageItem(
                      id: 'prev2',
                      isUser: true,
                      alternates: ['Let\'s review the notes from our last chapter.'],
                    ),
                    fontSize: _chatFontSize,
                    accent: widget.accentColor,
                    onEdit: () {},
                    onDelete: () {},
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      FilledButton(onPressed: () {}, child: const Text('Send')),
                      const SizedBox(width: 8),
                      OutlinedButton(onPressed: () {}, child: const Text('Regenerate')),
                      const SizedBox(width: 10),
                      Chip(label: const Text('● Connected', style: TextStyle(fontSize: 11.5))),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            DropdownButtonFormField<String>(
              initialValue: _uiLang,
              decoration: const InputDecoration(labelText: 'UI Language (12 Languages)'),
              items: ['ID', 'EN', 'JP', 'KO', 'ZH', 'AR', 'DE', 'ES', 'FR', 'HI', 'PT', 'RU']
                  .map((l) => DropdownMenuItem(value: l, child: Text(l)))
                  .toList(),
              onChanged: (v) async {
                final code = v ?? 'ID';
                await _l10n.load(code);
                await DesktopDb.setSetting('uiLang', code);
                setState(() => _uiLang = code);
              },
            ),
          ],
        );

      case 4: // Accessibility
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Accessibility', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
            const SizedBox(height: 12),
            SwitchListTile(
              title: const Text('Auto-Translate UI (Package)'),
              subtitle: const Text('Menerjemahkan UI otomatis dari package bahasa yang sudah ada.'),
              value: _autoTranslateUi,
              onChanged: (v) => setState(() => _autoTranslateUi = v),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _imageProvider,
              decoration: const InputDecoration(labelText: 'Image Search Provider (Default: Pinterest)'),
              items: const [
                DropdownMenuItem(value: 'pinterest', child: Text('Pinterest (Default)')),
                DropdownMenuItem(value: 'wikimedia', child: Text('Wikimedia Commons')),
              ],
              onChanged: (v) => setState(() => _imageProvider = v ?? 'pinterest'),
            ),
          ],
        );

      case 5: // Notifications
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _badge('IN-APP RICH INBOX'),
            const Text('Notifications & Dev Messages', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _badge('CHANGELOG • v2.0.0'),
                    const Text('Desktop Standalone & Portable + Full Settings Parity', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 6),
                    const Text('Tampilan telah diselaraskan dengan prototype settings.html, termasuk Chat History, Memory, Sampler DRY, dan Welcome Menu.'),
                  ],
                ),
              ),
            ),
          ],
        );

      default: // .AIPack Backup
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _badge('ENCRYPTED ARCHIVE (.AIPACK)'),
            const Text('Export & Import .AIPack', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _aipackScope,
              decoration: const InputDecoration(labelText: 'Cakupan Export'),
              items: const [
                DropdownMenuItem(value: 'full', child: Text('Full App Backup (Semua Karakter, Chat, Persona, Memori)')),
                DropdownMenuItem(value: 'characters', child: Text('Karakter Terpilih Saja')),
              ],
              onChanged: (v) => setState(() => _aipackScope = v ?? 'full'),
            ),
            const SizedBox(height: 12),
            TextFormField(
              initialValue: _aipackPassword,
              obscureText: !_revealAipackPwd,
              onChanged: (v) => _aipackPassword = v,
              decoration: InputDecoration(
                labelText: 'Sandi Enkripsi .AIPack (Opsional — Selalu Aktif)',
                suffixIcon: TextButton(
                  onPressed: () => setState(() => _revealAipackPwd = !_revealAipackPwd),
                  child: Text(_revealAipackPwd ? 'Hide' : 'Reveal'),
                ),
              ),
            ),
            const SizedBox(height: 12),
            SwitchListTile(
              title: const Text('Mode Import Cerdas'),
              subtitle: const Text('Otomatis mendeteksi sandi dan melewati item duplikat.'),
              value: _aipackSmartImport,
              onChanged: (v) => setState(() => _aipackSmartImport = v),
            ),
          ],
        );
    }
  }

  Widget _badge(String text) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: widget.accentColor.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(text, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: widget.accentColor)),
    );
  }

  // ═══ MODALS (Matches public/index.html 1:1) ═══
  void _showCharacterDialog({CharacterItem? existing}) {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    String gender = existing?.gender ?? '';
    if (!['', 'male', 'female', 'non-binary'].contains(gender.toLowerCase())) gender = '';
    gender = gender.toLowerCase();
    final ageCtrl = TextEditingController(text: existing?.age ?? '');
    final persCtrl = TextEditingController(text: existing?.personality ?? '');
    final scenCtrl = TextEditingController(text: existing?.scenario ?? '');
    final firstCtrl = TextEditingController(text: existing?.firstMessage ?? '');
    final exCtrl = TextEditingController(text: existing?.exampleDialogue ?? '');
    final sysCtrl = TextEditingController(text: existing?.systemPrompt ?? '');
    Uint8List? draftAvatarBytes = existing?.avatarBytes;
    bool showSearchPanel = false;
    final searchCtrl = TextEditingController();
    List<String> searchResults = [];
    int searchIdx = 0;
    String searchStatus = '';

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(existing == null ? 'Create New Character' : 'Edit Character'),
          content: SizedBox(
            width: 640,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: TextField(
                          controller: nameCtrl,
                          decoration: const InputDecoration(labelText: 'Character Name', hintText: 'E.g.: Luna, Sakura, Aiden...'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: gender,
                          decoration: const InputDecoration(labelText: 'Gender'),
                          items: const [
                            DropdownMenuItem(value: '', child: Text('Not specified')),
                            DropdownMenuItem(value: 'male', child: Text('Male')),
                            DropdownMenuItem(value: 'female', child: Text('Female')),
                            DropdownMenuItem(value: 'non-binary', child: Text('Non-binary')),
                          ],
                          onChanged: (v) => setLocal(() => gender = v ?? ''),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: ageCtrl,
                          decoration: const InputDecoration(labelText: 'Age', hintText: 'E.g.: 18, 20s...'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Column(
                        children: [
                          Container(
                            width: 60,
                            height: 60,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: Theme.of(ctx).dividerColor),
                              image: draftAvatarBytes != null
                                  ? DecorationImage(image: MemoryImage(draftAvatarBytes!), fit: BoxFit.cover)
                                  : null,
                            ),
                            alignment: Alignment.center,
                            child: draftAvatarBytes == null
                                ? const Icon(Icons.person_outline, size: 24)
                                : null,
                          ),
                          TextButton(
                            onPressed: () => setLocal(() => showSearchPanel = !showSearchPanel),
                            child: const Text('Search', style: TextStyle(fontSize: 11.5)),
                          ),
                        ],
                      ),
                    ],
                  ),
                  if (showSearchPanel) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: Theme.of(ctx).dividerColor),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Search Avatar (${_imageProvider.toUpperCase()})', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: searchCtrl,
                                  decoration: const InputDecoration(hintText: 'Search keyword...'),
                                ),
                              ),
                              const SizedBox(width: 8),
                              OutlinedButton(
                                onPressed: () async {
                                  final q = Uri.encodeComponent(searchCtrl.text.trim());
                                  if (q.isEmpty) return;
                                  setLocal(() => searchStatus = 'Searching...');
                                  try {
                                    if (_imageProvider == 'wikimedia') {
                                      final r = await http.get(Uri.parse(
                                          'https://commons.wikimedia.org/w/api.php?action=query&generator=search&gsrsearch=$q&gsrnamespace=6&gsrlimit=15&prop=imageinfo&iiprop=url&format=json'));
                                      final pages = (jsonDecode(r.body)['query']?['pages'] as Map?) ?? {};
                                      searchResults = pages.values
                                          .map((p) => p['imageinfo']?[0]?['url']?.toString() ?? '')
                                          .where((u) => u.isNotEmpty)
                                          .toList();
                                    } else {
                                      final r = await http.get(
                                        Uri.parse(
                                            'https://www.pinterest.com/resource/BaseSearchResource/get/?data=${Uri.encodeComponent('{"options":{"query":"${searchCtrl.text.trim()}"}}')}'),
                                        headers: {'X-Requested-With': 'XMLHttpRequest', 'User-Agent': 'Mozilla/5.0'},
                                      );
                                      final matches = RegExp(r'https://i\.pinimg\.com/originals/[^"\\]+\.(?:jpg|jpeg|png|webp)').allMatches(r.body);
                                      searchResults = matches.map((m) => m.group(0)!).toSet().take(15).toList();
                                    }
                                    searchIdx = 0;
                                    setLocal(() => searchStatus = searchResults.isEmpty ? 'No results.' : '1 / ${searchResults.length}');
                                  } catch (e) {
                                    setLocal(() => searchStatus = 'Error: $e');
                                  }
                                },
                                child: const Text('Search'),
                              ),
                            ],
                          ),
                          if (searchResults.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                IconButton(
                                  onPressed: () => setLocal(() {
                                    searchIdx = (searchIdx - 1).clamp(0, searchResults.length - 1);
                                    searchStatus = '${searchIdx + 1} / ${searchResults.length}';
                                  }),
                                  icon: const Icon(Icons.chevron_left),
                                ),
                                Expanded(
                                  child: Image.network(searchResults[searchIdx], height: 110, fit: BoxFit.contain,
                                      errorBuilder: (_, __, ___) => const Text('Preview unavailable')),
                                ),
                                IconButton(
                                  onPressed: () => setLocal(() {
                                    searchIdx = (searchIdx + 1).clamp(0, searchResults.length - 1);
                                    searchStatus = '${searchIdx + 1} / ${searchResults.length}';
                                  }),
                                  icon: const Icon(Icons.chevron_right),
                                ),
                                FilledButton(
                                  onPressed: () async {
                                    try {
                                      final r = await http.get(Uri.parse(searchResults[searchIdx]));
                                      setLocal(() => draftAvatarBytes = r.bodyBytes);
                                    } catch (_) {}
                                  },
                                  child: const Text('Use This Image'),
                                ),
                              ],
                            ),
                          ],
                          if (searchStatus.isNotEmpty) Text(searchStatus, style: const TextStyle(fontSize: 11)),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  TextField(
                    controller: persCtrl,
                    maxLines: 4,
                    decoration: const InputDecoration(
                      labelText: 'Personality & Description',
                      helperText: 'More details produce more consistent responses.',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: scenCtrl,
                    maxLines: 3,
                    decoration: const InputDecoration(labelText: 'Scenario / Setting'),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: firstCtrl,
                    maxLines: 3,
                    decoration: const InputDecoration(labelText: 'First Message'),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: exCtrl,
                    maxLines: 3,
                    decoration: const InputDecoration(labelText: 'Example Dialogue (optional)'),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: sysCtrl,
                    maxLines: 3,
                    decoration: const InputDecoration(labelText: 'Additional System Prompt (optional)'),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            if (existing != null)
              TextButton(
                style: TextButton.styleFrom(foregroundColor: const Color(0xFFD96B6B)),
                onPressed: () {
                  DesktopDb.deleteCharacter(existing.id);
                  setState(() {
                    _characters.remove(existing);
                    if (_selectedChar == existing) {
                      _selectedChar = null;
                      _activeSession = null;
                    }
                  });
                  Navigator.pop(ctx);
                },
                child: const Text('Delete'),
              ),
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(
              onPressed: () {
                if (nameCtrl.text.trim().isEmpty) return;
                setState(() {
                  if (existing != null) {
                    existing.name = nameCtrl.text.trim();
                    existing.gender = gender;
                    existing.age = ageCtrl.text.trim();
                    existing.personality = persCtrl.text;
                    existing.scenario = scenCtrl.text;
                    existing.firstMessage = firstCtrl.text;
                    existing.exampleDialogue = exCtrl.text;
                    existing.systemPrompt = sysCtrl.text;
                    existing.avatarBytes = draftAvatarBytes;
                    DesktopDb.upsertCharacter(
                      id: existing.id,
                      name: existing.name,
                      gender: existing.gender,
                      age: existing.age,
                      personality: existing.personality,
                      scenario: existing.scenario,
                      firstMessage: existing.firstMessage,
                      exampleDialogue: existing.exampleDialogue,
                      systemPrompt: existing.systemPrompt,
                      avatarBase64: draftAvatarBytes != null ? base64Encode(draftAvatarBytes!) : null,
                    );
                  } else {
                    final newC = CharacterItem(
                      id: 'char_${DateTime.now().millisecondsSinceEpoch}',
                      name: nameCtrl.text.trim(),
                      gender: gender,
                      age: ageCtrl.text.trim(),
                      personality: persCtrl.text,
                      scenario: scenCtrl.text,
                      firstMessage: firstCtrl.text,
                      exampleDialogue: exCtrl.text,
                      systemPrompt: sysCtrl.text,
                      avatarBytes: draftAvatarBytes,
                    );
                    DesktopDb.upsertCharacter(
                      id: newC.id,
                      name: newC.name,
                      gender: newC.gender,
                      age: newC.age,
                      personality: newC.personality,
                      scenario: newC.scenario,
                      firstMessage: newC.firstMessage,
                      exampleDialogue: newC.exampleDialogue,
                      systemPrompt: newC.systemPrompt,
                      avatarBase64: draftAvatarBytes != null ? base64Encode(draftAvatarBytes!) : null,
                    );
                    _characters.insert(0, newC);
                    _openCharacter(newC);
                  }
                });
                Navigator.pop(ctx);
              },
              child: const Text('Save Character'),
            ),
          ],
        ),
      ),
    );
  }

  void _showGroupDialog() {
    final nameCtrl = TextEditingController();
    final scenCtrl = TextEditingController();
    final selected = <String>{};

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('New Group Chat'),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Group Name')),
                  const SizedBox(height: 10),
                  TextField(controller: scenCtrl, maxLines: 2, decoration: const InputDecoration(labelText: 'Scenario')),
                  const SizedBox(height: 10),
                  ..._characters.take(8).map((c) => CheckboxListTile(
                        dense: true,
                        title: Text(c.name),
                        value: selected.contains(c.id),
                        onChanged: (v) => setLocal(() => v == true ? selected.add(c.id) : selected.remove(c.id)),
                      )),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(
              onPressed: () {
                if (nameCtrl.text.trim().isEmpty || selected.isEmpty) return;
                final g = GroupItem(
                  id: 'grp_${DateTime.now().millisecondsSinceEpoch}',
                  name: nameCtrl.text.trim(),
                  scenario: scenCtrl.text,
                  memberIds: selected.toList(),
                );
                setState(() => _groups.insert(0, g));
                _openGroup(g);
                Navigator.pop(ctx);
              },
              child: const Text('Create'),
            ),
          ],
        ),
      ),
    );
  }

  void _showMemoryModal(ChatSessionItem sess) {
    final existing = _memories[sess.targetId] ?? MemoryData();
    final draftFacts = List<String>.from(existing.facts);
    final draftEvents = List<String>.from(existing.events);
    final summaryCtrl = TextEditingController(text: existing.summary);
    final factCtrl = TextEditingController();
    final eventCtrl = TextEditingController();
    String draftPersonaId = _activePersonaPerTarget[sess.targetId] ?? _personas.first.id;
    final targetName = _selectedChar?.name ?? _selectedGroup?.name ?? 'Character';

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) {
          final activeP = _personas.where((p) => p.id == draftPersonaId).firstOrNull ?? _personas.first;
          return AlertDialog(
            title: Text('Memory — $targetName'),
            content: SizedBox(
              width: 620,
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // 1. Remembered Facts
                    const Text('Remembered Facts', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 6),
                    if (draftFacts.isNotEmpty)
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: draftFacts
                            .map((f) => Chip(
                                  label: Text(f, style: const TextStyle(fontSize: 12)),
                                  onDeleted: () => setLocal(() => draftFacts.remove(f)),
                                ))
                            .toList(),
                      ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: factCtrl,
                            decoration: const InputDecoration(hintText: 'Add new fact...'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        OutlinedButton(
                          onPressed: () {
                            if (factCtrl.text.trim().isEmpty) return;
                            setLocal(() {
                              draftFacts.add(factCtrl.text.trim());
                              factCtrl.clear();
                            });
                          },
                          child: const Text('+ Add'),
                        ),
                      ],
                    ),
                    const Divider(height: 24),

                    // 2. User Persona (Draft-Safe + Manage in Settings)
                    Row(
                      children: [
                        const Text('User Persona', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                        const Spacer(),
                        TextButton(
                          onPressed: () {
                            Navigator.pop(ctx);
                            setState(() {
                              _showSettings = true;
                              _settingsTab = 2; // Jump to Persona tab
                            });
                          },
                          child: const Text('Manage in Settings', style: TextStyle(fontSize: 12)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: _personas.map((p) {
                        final selected = p.id == draftPersonaId;
                        return ChoiceChip(
                          label: Text(p.name),
                          selected: selected,
                          onSelected: (_) => setLocal(() => draftPersonaId = p.id),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Theme.of(ctx).dividerColor),
                      ),
                      child: Text(
                        '${activeP.name} • ${activeP.gender}'
                        '${activeP.age.isNotEmpty ? ' • Age ${activeP.age}' : ''}'
                        '${activeP.height.isNotEmpty ? ' • ${activeP.height}cm' : ''}'
                        '${activeP.weight.isNotEmpty ? ' • ${activeP.weight}kg' : ''}',
                        style: const TextStyle(fontSize: 12.5),
                      ),
                    ),
                    const Divider(height: 24),

                    // 3. Important Events
                    const Text('Important Events', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 6),
                    if (draftEvents.isNotEmpty)
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: draftEvents
                            .map((ev) => Chip(
                                  label: Text(ev, style: const TextStyle(fontSize: 12)),
                                  onDeleted: () => setLocal(() => draftEvents.remove(ev)),
                                ))
                            .toList(),
                      ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: eventCtrl,
                            decoration: const InputDecoration(hintText: 'Add event...'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        OutlinedButton(
                          onPressed: () {
                            if (eventCtrl.text.trim().isEmpty) return;
                            setLocal(() {
                              draftEvents.add(eventCtrl.text.trim());
                              eventCtrl.clear();
                            });
                          },
                          child: const Text('+ Add'),
                        ),
                      ],
                    ),
                    const Divider(height: 24),

                    // 4. Chat Summaries
                    const Text('Chat Summaries', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 6),
                    TextField(
                      controller: summaryCtrl,
                      maxLines: 3,
                      decoration: const InputDecoration(hintText: 'Conversation summary...'),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              OutlinedButton(
                onPressed: _baseUrl.isEmpty
                    ? null
                    : () async {
                        // AI Summarize Chat via llama-server
                        try {
                          final transcript = sess.messages
                              .take(25)
                              .map((m) => '[${m.isUser ? activeP.name : targetName}]: ${m.activeText}')
                              .join('\n');
                          final resp = await http.post(
                            Uri.parse('${_baseUrl.replaceAll(RegExp(r'/+$'), '')}/v1/chat/completions'),
                            headers: {'Authorization': 'Bearer $_apiKey', 'Content-Type': 'application/json'},
                            body: jsonEncode({
                              'model': _modelAlias,
                              'stream': false,
                              'messages': [
                                {'role': 'system', 'content': 'Summarize key facts and events concisely in 3-5 sentences.'},
                                {'role': 'user', 'content': transcript},
                              ],
                            }),
                          );
                          final body = jsonDecode(resp.body);
                          final text = body['choices']?[0]?['message']?['content']?.toString() ?? '';
                          if (text.isNotEmpty) setLocal(() => summaryCtrl.text = text.trim());
                        } catch (_) {}
                      },
                child: const Text('AI Summarize Chat'),
              ),
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
              FilledButton(
                onPressed: () {
                  DesktopDb.saveMemory(
                    targetId: sess.targetId,
                    facts: draftFacts,
                    events: draftEvents,
                    summary: summaryCtrl.text.trim(),
                    personaId: draftPersonaId,
                  );
                  setState(() {
                    _memories[sess.targetId] = MemoryData(
                      facts: draftFacts,
                      events: draftEvents,
                      summary: summaryCtrl.text.trim(),
                    );
                    _activePersonaPerTarget[sess.targetId] = draftPersonaId;
                  });
                  Navigator.pop(ctx);
                },
                child: const Text('Save Memory'),
              ),
            ],
          );
        },
      ),
    );
  }

  void _showEditMessageDialog(ChatMessageItem msg) {
    final ctrl = TextEditingController(text: msg.activeText);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Edit Message'),
        content: SizedBox(
          width: 460,
          child: TextField(controller: ctrl, maxLines: 6),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () {
              setState(() => msg.alternates[msg.activeIdx] = ctrl.text);
              Navigator.pop(ctx);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }
}

class _SidebarTabButton extends StatelessWidget {
  final String label;
  final bool active;
  final Color accent;
  final VoidCallback onTap;

  const _SidebarTabButton({
    required this.label,
    required this.active,
    required this.accent,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: active ? accent.withValues(alpha: 0.16) : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: active ? accent.withValues(alpha: 0.4) : Colors.transparent),
        ),
        child: Text(label, style: TextStyle(fontSize: 12.5, fontWeight: active ? FontWeight.w600 : FontWeight.w500)),
      ),
    );
  }
}

class _EditorialBubble extends StatelessWidget {
  final ChatMessageItem msg;
  final double fontSize;
  final Color accent;
  final VoidCallback? onPrevAlt;
  final VoidCallback? onNextAlt;
  final VoidCallback? onRegenerate;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const _EditorialBubble({
    required this.msg,
    required this.fontSize,
    required this.accent,
    this.onPrevAlt,
    this.onNextAlt,
    this.onRegenerate,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final textPrimary = Theme.of(context).colorScheme.onSurface;
    final bg = msg.isUser ? accent.withValues(alpha: 0.14) : Theme.of(context).colorScheme.surface;
    final border = msg.isUser ? accent.withValues(alpha: 0.30) : textPrimary.withValues(alpha: 0.08);

    return Align(
      alignment: msg.isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Column(
        crossAxisAlignment: msg.isUser ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          Container(
            constraints: const BoxConstraints(maxWidth: 720),
            margin: const EdgeInsets.only(top: 8, bottom: 2),
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: msg.isUser
                  ? const BorderRadius.only(
                      topLeft: Radius.circular(12),
                      topRight: Radius.circular(12),
                      bottomLeft: Radius.circular(12),
                      bottomRight: Radius.circular(4),
                    )
                  : const BorderRadius.only(
                      topLeft: Radius.circular(3),
                      topRight: Radius.circular(12),
                      bottomLeft: Radius.circular(3),
                      bottomRight: Radius.circular(12),
                    ),
              border: msg.isUser
                  ? Border.all(color: border)
                  : Border(
                      left: BorderSide(color: accent, width: 2.5),
                      top: BorderSide(color: border),
                      right: BorderSide(color: border),
                      bottom: BorderSide(color: border),
                    ),
            ),
            child: SelectableText.rich(
              _parseEditorialText(msg.activeText, textPrimary, msg.isUser),
            ),
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (msg.alternates.length > 1) ...[
                IconButton(icon: const Icon(Icons.chevron_left, size: 16), onPressed: onPrevAlt),
                Text('${msg.activeIdx + 1}/${msg.alternates.length}', style: const TextStyle(fontSize: 11)),
                IconButton(icon: const Icon(Icons.chevron_right, size: 16), onPressed: onNextAlt),
              ],
              if (onRegenerate != null)
                IconButton(tooltip: 'Regenerate', icon: const Icon(Icons.refresh, size: 15), onPressed: onRegenerate),
              IconButton(tooltip: 'Edit', icon: const Icon(Icons.edit_outlined, size: 15), onPressed: onEdit),
              IconButton(tooltip: 'Delete', icon: const Icon(Icons.delete_outline, size: 15), onPressed: onDelete),
            ],
          ),
        ],
      ),
    );
  }

  TextSpan _parseEditorialText(String input, Color textPrimary, bool isUser) {
    final baseStyle = TextStyle(
      fontFamily: isUser ? null : 'Georgia',
      fontSize: fontSize,
      height: isUser ? 1.58 : 1.65,
      color: textPrimary,
    );
    final spans = <InlineSpan>[];
    final regex = RegExp(r'(`[^`]+`|\*\*[^*]+\*\*|\*[^*]+\*)');
    var last = 0;
    for (final m in regex.allMatches(input)) {
      if (m.start > last) spans.add(TextSpan(text: input.substring(last, m.start)));
      final tok = m.group(0)!;
      if (tok.startsWith('`')) {
        spans.add(TextSpan(
          text: tok.substring(1, tok.length - 1),
          style: TextStyle(fontFamily: 'Consolas', backgroundColor: textPrimary.withValues(alpha: 0.08)),
        ));
      } else if (tok.startsWith('**')) {
        spans.add(TextSpan(
          text: tok.substring(2, tok.length - 2),
          style: const TextStyle(fontWeight: FontWeight.w600),
        ));
      } else if (tok.startsWith('*')) {
        spans.add(TextSpan(
          text: tok.substring(1, tok.length - 1),
          style: TextStyle(fontStyle: FontStyle.italic, color: textPrimary.withValues(alpha: 0.60)),
        ));
      }
      last = m.end;
    }
    if (last < input.length) spans.add(TextSpan(text: input.substring(last)));
    return TextSpan(style: baseStyle, children: spans);
  }
}

extension on String {
  bool get isNotBlank => trim().isNotEmpty;
}
