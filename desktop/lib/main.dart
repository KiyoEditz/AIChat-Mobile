import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show AssetManifest, rootBundle;
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'desktop_db.dart';
import 'l10n.dart';
import 'theme_tokens.dart';
import 'widgets/donate_view.dart';
import 'widgets/editorial_bubble.dart';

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
  final String? speakerId;
  final int createdAt;

  ChatMessageItem({
    required this.id,
    required this.isUser,
    required this.alternates,
    this.activeIdx = 0,
    this.status = 'DONE',
    this.requestId,
    this.speakerName,
    this.speakerId,
    int? createdAt,
  }) : createdAt = createdAt ?? DateTime.now().millisecondsSinceEpoch;

  String get activeText =>
      alternates.isNotEmpty ? alternates[activeIdx.clamp(0, alternates.length - 1)] : '';

  String get timeLabel {
    final dt = DateTime.fromMillisecondsSinceEpoch(createdAt);
    return '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
  }
}

class AiChatDesktopApp extends StatefulWidget {
  const AiChatDesktopApp({super.key});

  @override
  State<AiChatDesktopApp> createState() => _AiChatDesktopAppState();
}

class _AiChatDesktopAppState extends State<AiChatDesktopApp> {
  Color _accentColor = AiThemeTokens.darkDefaultAccent;
  Color _bgColor = AiThemeTokens.darkDefaultBg;

  @override
  Widget build(BuildContext context) {
    final tokens = AiThemeTokens(bgBase: _bgColor, accentBase: _accentColor);

    return MaterialApp(
      title: 'AI Character Chat — Local',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: tokens.isLight ? Brightness.light : Brightness.dark,
        useMaterial3: true,
        fontFamily: 'Segoe UI',
        scaffoldBackgroundColor: tokens.bgPrimary,
        dividerColor: tokens.borderColor,
        colorScheme: ColorScheme(
          brightness: tokens.isLight ? Brightness.light : Brightness.dark,
          primary: tokens.accentPrimary,
          onPrimary: tokens.textOnAccent,
          secondary: tokens.accentPrimary,
          onSecondary: tokens.textOnAccent,
          error: tokens.danger,
          onError: Colors.white,
          surface: tokens.bgSecondary,
          onSurface: tokens.textPrimary,
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: tokens.bgPrimary,
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          hintStyle: TextStyle(color: tokens.textMuted, fontSize: 13.5),
          labelStyle: TextStyle(color: tokens.textSecondary, fontSize: 13),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(6),
            borderSide: BorderSide(color: tokens.borderColor),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(6),
            borderSide: BorderSide(color: tokens.accentPrimary),
          ),
        ),
      ),
      home: DesktopMainScreen(
        tokens: tokens,
        onThemeChanged: (accent, bg) => setState(() {
          _accentColor = accent;
          _bgColor = bg;
        }),
      ),
    );
  }
}

class DesktopMainScreen extends StatefulWidget {
  final AiThemeTokens tokens;
  final void Function(Color accent, Color bg) onThemeChanged;

  const DesktopMainScreen({
    super.key,
    required this.tokens,
    required this.onThemeChanged,
  });

  @override
  State<DesktopMainScreen> createState() => _DesktopMainScreenState();
}

class _DesktopMainScreenState extends State<DesktopMainScreen> {
  final DesktopL10n _l10n = DesktopL10n();

  int _sidebarTab = 0; // 0 = Characters, 1 = Group Chats
  String _activePage = 'main'; // 'main' | 'settings' | 'donate'
  int _settingsTab = 0;

  String _searchQuery = '';
  final TextEditingController _searchCtrl = TextEditingController();
  final List<CharacterItem> _characters = [];
  final List<GroupItem> _groups = [];
  final List<PersonaItem> _personas = [
    PersonaItem(id: 'default_persona', name: 'User', gender: 'Male', age: '20'),
  ];
  PersonaItem? _selectedPersona;

  CharacterItem? _selectedChar;
  GroupItem? _selectedGroup;
  String? _activeGroupSpeakerId;
  final List<ChatSessionItem> _sessions = [];
  ChatSessionItem? _activeSession;

  final Map<String, MemoryData> _memories = {};
  final Map<String, String> _activePersonaPerTarget = {};

  final TextEditingController _inputCtrl = TextEditingController();
  final ScrollController _scrollCtrl = ScrollController();

  // Configuration (Kaggle-only + Tunnel)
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
  bool _recallEnabled = true;
  bool _isConnected = false;
  String _connectionTestMsg = '';
  Timer? _heartbeatTimer;

  // Network QR Sync Server
  HttpServer? _syncServer;
  String? _syncQrJson;
  String _syncStatusText = 'Belum aktif';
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
  Color _draftAccent = AiThemeTokens.darkDefaultAccent;
  Color _draftBg = AiThemeTokens.darkDefaultBg;
  String _personaExtraKey = 'Pekerjaan';
  final TextEditingController _personaExtraValCtrl = TextEditingController();
  bool _personaSavedIndicator = false;
  bool _themeSavedIndicator = false;
  String _uiLang = 'ID';
  bool _autoTranslateUi = false;
  String _imageProvider = 'pinterest';
  String _aipackScope = 'full';
  String _aipackPassword = '';
  bool _revealAipackPwd = false;
  bool _aipackSmartImport = true;
  String _aipackStatusMsg = '';
  final TextEditingController _aipackImportPathCtrl = TextEditingController();

  bool _isGenerating = false;

  @override
  void initState() {
    super.initState();
    _selectedPersona = _personas.first;
    _initPersistentState();
    _heartbeatTimer = Timer.periodic(const Duration(seconds: 60), (_) {
      if (_heartbeatEnabled && _baseUrl.isNotEmpty) {
        http.get(
          Uri.parse('$_baseUrl/__aichat_admin/heartbeat'),
          headers: {'Authorization': 'Bearer $_apiKey'},
        ).then((r) {
          if (mounted) setState(() => _isConnected = r.statusCode == 200);
        }).catchError((_) {});
      }
    });
  }

  @override
  void dispose() {
    _heartbeatTimer?.cancel();
    _syncServer?.close(force: true);
    _inputCtrl.dispose();
    _scrollCtrl.dispose();
    _searchCtrl.dispose();
    _personaExtraValCtrl.dispose();
    _aipackImportPathCtrl.dispose();
    super.dispose();
  }

  Future<void> _initPersistentState() async {
    final savedSettings = await DesktopDb.getAllSettings();
    if (savedSettings.isNotEmpty) {
      _baseUrl = savedSettings['baseUrl'] ?? _baseUrl;
      _apiKey = savedSettings['apiKey']?.isNotEmpty == true ? savedSettings['apiKey']! : _apiKey;
      _modelAlias = savedSettings['modelAlias']?.isNotEmpty == true ? savedSettings['modelAlias']! : _modelAlias;
      _kaggleUser = savedSettings['kaggleUser'] ?? _kaggleUser;
      _kaggleKey = savedSettings['kaggleKey'] ?? _kaggleKey;
      _kaggleKernelSlug = savedSettings['kaggleKernelSlug']?.isNotEmpty == true ? savedSettings['kaggleKernelSlug']! : _kaggleKernelSlug;
      _kaggleDatasetSlug = savedSettings['kaggleDatasetSlug']?.isNotEmpty == true ? savedSettings['kaggleDatasetSlug']! : _kaggleDatasetSlug;
      _uiLang = savedSettings['uiLang'] ?? _uiLang;
      _imageProvider = savedSettings['imageProvider'] ?? _imageProvider;
      _autoTranslateUi = savedSettings['autoTranslateUi'] == 'true';
      _themeMode = savedSettings['themeMode'] ?? _themeMode;
      _fontSizePreset = savedSettings['fontSizePreset'] ?? _fontSizePreset;
      final savedAcc = AiThemeTokens.tryParseHex(savedSettings['accentHex'] ?? '');
      final savedBg = AiThemeTokens.tryParseHex(savedSettings['bgHex'] ?? '');
      if (savedAcc != null && savedBg != null) {
        _draftAccent = savedAcc;
        _draftBg = savedBg;
        widget.onThemeChanged(savedAcc, savedBg);
      }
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

    final dbPersonas = await DesktopDb.getPersonas();
    if (dbPersonas.isNotEmpty) {
      _personas
        ..clear()
        ..addAll(dbPersonas.map((r) {
          Map<String, String> extras = {};
          try {
            final raw = (r['extraAttributesJson'] ?? '').toString();
            if (raw.isNotEmpty) {
              extras = Map<String, String>.from(jsonDecode(raw) as Map);
            }
          } catch (_) {}
          return PersonaItem(
            id: r['id'] as String,
            name: r['name'] as String,
            gender: (r['gender'] ?? 'Male') as String,
            age: (r['age'] ?? '') as String,
            height: (r['height'] ?? '') as String,
            weight: (r['weight'] ?? '') as String,
            extraAttributes: extras,
          );
        }));
      _selectedPersona = _personas.first;
    }

    final dbGroups = await DesktopDb.getGroups();
    final loadedGroups = dbGroups.map((r) {
      List<String> members = [];
      try {
        members = (jsonDecode((r['memberIdsJson'] ?? '[]') as String) as List)
            .map((e) => e.toString())
            .toList();
      } catch (_) {}
      return GroupItem(
        id: r['id'] as String,
        name: r['name'] as String,
        scenario: (r['scenario'] ?? '') as String,
        memberIds: members,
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
          createdAt: m['createdAt'] as int?,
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
        _groups
          ..clear()
          ..addAll(loadedGroups);
        _sessions
          ..clear()
          ..addAll(loadedSessions);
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
          createdAt: m.createdAt,
        );
      }
    } else {
      _activeSession = existing.first;
    }
    setState(() => _activePage = 'main');
  }

  void _openGroup(GroupItem group, {bool forceNewSession = false}) {
    _selectedGroup = group;
    _selectedChar = null;
    _activeGroupSpeakerId = group.memberIds.isNotEmpty ? group.memberIds.first : null;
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
    setState(() => _activePage = 'main');
  }

  Future<void> _sendMessage() async {
    final text = _inputCtrl.text.trim();
    final sess = _activeSession;
    if (text.isEmpty || sess == null || _isGenerating) return;
    _inputCtrl.clear();

    // Auto-rename session on first user message
    if (sess.messages.where((m) => m.isUser).isEmpty) {
      sess.title = text.length > 32 ? '${text.substring(0, 32)}…' : text;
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
      createdAt: userMsg.createdAt,
    );
    _scrollToBottom();

    await _generateReply(sess, text);
  }

  Future<void> _generateReply(
    ChatSessionItem sess,
    String lastUserText, {
    ChatMessageItem? regenerateMsg,
    CharacterItem? forcedSpeaker,
  }) async {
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

    CharacterItem? responder = forcedSpeaker ?? _selectedChar;
    if (responder == null && sess.isGroup && _selectedGroup != null) {
      final members = _characters.where((c) => _selectedGroup!.memberIds.contains(c.id)).toList();
      responder = members.where((c) => lastUserText.toLowerCase().contains('@${c.name.toLowerCase()}')).firstOrNull ??
          members.where((c) => c.id == _activeGroupSpeakerId).firstOrNull ??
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
          speakerId: responder.id,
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
              '${sess.isGroup && _selectedGroup != null ? '\n[Group Scenario]\n${_selectedGroup!.scenario}\nRespond ONLY as ${responder.name}.' : ''}'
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
        'messages': [
          {'role': 'system', 'content': sysPrompt},
          ...sess.messages.where((m) => m != aiMsg).map((m) {
            final txt = sess.isGroup
                ? '[${m.isUser ? userName : (m.speakerName ?? responder!.name)}]: ${m.activeText}'
                : m.activeText;
            return {'role': m.isUser ? 'user' : 'assistant', 'content': txt};
          }),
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
      setState(() {
        aiMsg.status = 'DONE';
        _isConnected = true;
      });
      DesktopDb.upsertMessage(
        id: aiMsg.id,
        sessionId: sess.id,
        isUser: false,
        alternates: aiMsg.alternates,
        activeIdx: aiMsg.activeIdx,
        status: aiMsg.status,
        requestId: aiMsg.requestId,
        speakerName: aiMsg.speakerName,
        createdAt: aiMsg.createdAt,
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
        createdAt: aiMsg.createdAt,
      );
    } finally {
      setState(() => _isGenerating = false);
    }
  }

  Future<void> _recallMessage(ChatSessionItem sess, ChatMessageItem msg) async {
    if (_baseUrl.isEmpty || msg.requestId == null) return;
    try {
      final r = await http.get(
        Uri.parse('$_baseUrl/__aichat_admin/generation/${msg.requestId}'),
        headers: {'Authorization': 'Bearer $_apiKey'},
      );
      if (r.statusCode == 200) {
        final data = jsonDecode(r.body);
        final content = (data['content'] ?? '').toString();
        if (content.isNotEmpty) {
          setState(() {
            msg.alternates[msg.activeIdx] = content;
            msg.status = data['done'] == true ? 'DONE' : 'INTERRUPTED';
          });
          DesktopDb.upsertMessage(
            id: msg.id,
            sessionId: sess.id,
            isUser: false,
            alternates: msg.alternates,
            activeIdx: msg.activeIdx,
            status: msg.status,
            requestId: msg.requestId,
            speakerName: msg.speakerName,
            createdAt: msg.createdAt,
          );
        }
      }
    } catch (_) {}
  }

  Future<void> _startLocalSyncServer() async {
    await _syncServer?.close(force: true);
    final server = await HttpServer.bind(InternetAddress.anyIPv4, 0);
    _syncServer = server;
    final token = 'ephem_${Random().nextInt(99999999)}_${DateTime.now().millisecondsSinceEpoch}';
    final expiresAt = DateTime.now().millisecondsSinceEpoch + 300000;
    String localIp = '127.0.0.1';
    try {
      for (final iface in await NetworkInterface.list()) {
        for (final addr in iface.addresses) {
          if (addr.type == InternetAddressType.IPv4 && !addr.isLoopback) {
            localIp = addr.address;
            break;
          }
        }
      }
    } catch (_) {}

    final payload = jsonEncode({
      'url': 'http://$localIp:${server.port}/sync',
      'token': token,
      'expiresAt': expiresAt,
      'deviceName': 'Windows-Desktop',
    });

    server.listen((req) async {
      final auth = req.headers.value('authorization') ?? '';
      if (DateTime.now().millisecondsSinceEpoch > expiresAt || auth != 'Bearer $token') {
        req.response.statusCode = 401;
        req.response.write('{"ok":false,"error":"Unauthorized"}');
        await req.response.close();
        return;
      }
      final body = await utf8.decoder.bind(req).join();
      if (req.uri.path.endsWith('/manifest')) {
        final incoming = jsonDecode(body) as List;
        final localIds = _characters.map((c) => c.id).toSet();
        final needed = incoming
            .where((e) => !localIds.contains(e['id']))
            .map((e) => e['id'])
            .toList();
        req.response.headers.contentType = ContentType.json;
        req.response.write(jsonEncode({'neededIds': needed}));
      } else if (req.uri.path.endsWith('/item')) {
        final o = jsonDecode(body) as Map<String, dynamic>;
        if (o['type'] == 'character') {
          final d = o['data'] as Map<String, dynamic>;
          await DesktopDb.upsertCharacter(
            id: d['id'].toString(),
            name: d['name'].toString(),
            personality: (d['personality'] ?? '').toString(),
            firstMessage: (d['firstMessage'] ?? '').toString(),
            systemPrompt: (d['systemPrompt'] ?? '').toString(),
          );
          await _initPersistentState();
        }
        req.response.headers.contentType = ContentType.json;
        req.response.write('{"ok":true}');
      }
      await req.response.close();
    });

    setState(() {
      _syncQrJson = payload;
      _syncStatusText = 'Aktif di http://$localIp:${server.port}/sync (5 menit)';
    });
  }

  Future<void> _exportDesktopAiPack() async {
    try {
      final docs = await getApplicationDocumentsDirectory();
      final outDir = Directory('${docs.path}${Platform.pathSeparator}AIChat-Backups');
      if (!await outDir.exists()) await outDir.create(recursive: true);
      final ts = DateTime.now().millisecondsSinceEpoch;
      final outPath = '${outDir.path}${Platform.pathSeparator}aichat_backup_$ts.aipack';

      final archive = Archive();
      void addJson(String name, Object payload) {
        final bytes = utf8.encode(const JsonEncoder.withIndent('  ').convert(payload));
        archive.addFile(ArchiveFile(name, bytes.length, bytes));
      }

      addJson('manifest.json', {
        'formatVersion': 1,
        'appVersion': '2.0.0',
        'scope': _aipackScope,
        'exportedAt': ts,
      });

      final chars = await DesktopDb.getCharacters();
      addJson('characters.json', chars);

      if (_aipackScope == 'full') {
        addJson('personas.json', await DesktopDb.getPersonas());
        addJson('groups.json', await DesktopDb.getGroups());
        final sessions = await DesktopDb.getSessions();
        addJson('sessions.json', sessions);
        final allMsgs = <Map<String, Object?>>[];
        for (final s in sessions) {
          allMsgs.addAll(await DesktopDb.getMessages(s['id'] as String));
        }
        addJson('messages.json', allMsgs);
        addJson('memories.json', await DesktopDb.getMemories());
      }

      final zipBytes = ZipEncoder().encode(archive);
      if (zipBytes == null) throw Exception('Gagal mengompres arsip');
      await File(outPath).writeAsBytes(zipBytes, flush: true);

      setState(() {
        _aipackImportPathCtrl.text = outPath;
        _aipackStatusMsg = 'Berhasil export .AIPack ke: $outPath';
      });
    } catch (e) {
      setState(() => _aipackStatusMsg = 'Export gagal: $e');
    }
  }

  Future<void> _importDesktopAiPack() async {
    final path = _aipackImportPathCtrl.text.trim();
    if (path.isEmpty) {
      setState(() => _aipackStatusMsg = 'Masukkan path file .aipack terlebih dahulu.');
      return;
    }
    try {
      final f = File(path);
      if (!await f.exists()) {
        setState(() => _aipackStatusMsg = 'File tidak ditemukan: $path');
        return;
      }
      final bytes = await f.readAsBytes();
      final archive = ZipDecoder().decodeBytes(bytes);
      int imported = 0;

      for (final entry in archive.files) {
        if (!entry.isFile) continue;
        final content = utf8.decode(entry.content as List<int>);
        if (entry.name == 'characters.json') {
          for (final item in (jsonDecode(content) as List)) {
            final m = item as Map<String, dynamic>;
            await DesktopDb.upsertCharacter(
              id: (m['id'] ?? '').toString(),
              name: (m['name'] ?? 'Character').toString(),
              gender: (m['gender'] ?? '').toString(),
              age: (m['age'] ?? '').toString(),
              personality: (m['personality'] ?? '').toString(),
              scenario: (m['scenario'] ?? '').toString(),
              firstMessage: (m['firstMessage'] ?? '').toString(),
              exampleDialogue: (m['exampleDialogue'] ?? '').toString(),
              systemPrompt: (m['systemPrompt'] ?? '').toString(),
              avatarBase64: (m['avatarBase64'] ?? '').toString(),
            );
            imported++;
          }
        } else if (entry.name == 'personas.json') {
          for (final item in (jsonDecode(content) as List)) {
            final m = item as Map<String, dynamic>;
            Map<String, String> extras = {};
            try {
              final raw = (m['extraAttributesJson'] ?? '').toString();
              if (raw.isNotEmpty) extras = Map<String, String>.from(jsonDecode(raw) as Map);
            } catch (_) {}
            await DesktopDb.upsertPersona(
              id: (m['id'] ?? '').toString(),
              name: (m['name'] ?? 'User').toString(),
              gender: (m['gender'] ?? 'Male').toString(),
              age: (m['age'] ?? '').toString(),
              height: (m['height'] ?? '').toString(),
              weight: (m['weight'] ?? '').toString(),
              extraAttributes: extras,
            );
          }
        } else if (entry.name == 'groups.json') {
          for (final item in (jsonDecode(content) as List)) {
            final m = item as Map<String, dynamic>;
            List<String> members = [];
            try {
              members = (jsonDecode((m['memberIdsJson'] ?? '[]').toString()) as List).map((e) => e.toString()).toList();
            } catch (_) {}
            await DesktopDb.upsertGroup(
              id: (m['id'] ?? '').toString(),
              name: (m['name'] ?? 'Group').toString(),
              scenario: (m['scenario'] ?? '').toString(),
              memberIds: members,
            );
          }
        } else if (entry.name == 'sessions.json') {
          for (final item in (jsonDecode(content) as List)) {
            final m = item as Map<String, dynamic>;
            await DesktopDb.upsertSession(
              id: (m['id'] ?? '').toString(),
              targetId: (m['targetId'] ?? '').toString(),
              isGroup: (m['isGroup'] == 1) || (m['type'] == 'group'),
              title: (m['title'] ?? 'Imported Chat').toString(),
            );
          }
        } else if (entry.name == 'messages.json') {
          for (final item in (jsonDecode(content) as List)) {
            final m = item as Map<String, dynamic>;
            List<String> alts = [''];
            try {
              alts = (jsonDecode((m['alternatesJson'] ?? '[]').toString()) as List).map((e) => e.toString()).toList();
            } catch (_) {}
            await DesktopDb.upsertMessage(
              id: (m['id'] ?? '').toString(),
              sessionId: (m['sessionId'] ?? '').toString(),
              isUser: (m['isUser'] == 1) || (m['role'] == 'user'),
              alternates: alts.isEmpty ? [''] : alts,
              activeIdx: (m['activeIdx'] ?? m['activeAlternateIdx'] ?? 0) as int,
              status: (m['status'] ?? 'DONE').toString(),
              requestId: (m['requestId'] ?? '').toString(),
              speakerName: (m['speakerName'] ?? '').toString(),
              createdAt: m['createdAt'] as int?,
            );
          }
        } else if (entry.name == 'memories.json') {
          for (final item in (jsonDecode(content) as List)) {
            final m = item as Map<String, dynamic>;
            List<String> facts = [];
            List<String> events = [];
            try {
              facts = (jsonDecode((m['factsJson'] ?? '[]').toString()) as List).map((e) => e.toString()).toList();
            } catch (_) {}
            try {
              events = (jsonDecode((m['eventsJson'] ?? '[]').toString()) as List).map((e) => e.toString()).toList();
            } catch (_) {}
            await DesktopDb.saveMemory(
              targetId: (m['targetId'] ?? '').toString(),
              facts: facts,
              events: events,
              summary: (m['summary'] ?? '').toString(),
              personaId: (m['activePersonaId'] ?? '').toString(),
            );
          }
        }
      }

      await _initPersistentState();
      setState(() => _aipackStatusMsg = 'Import berhasil! $imported karakter dipulihkan.');
    } catch (e) {
      setState(() => _aipackStatusMsg = 'Import gagal: $e');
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
    final t = widget.tokens;
    if (_activePage == 'settings') return _buildFullSettingsPage(t);
    if (_activePage == 'donate') {
      return DonateView(tokens: t, onBack: () => setState(() => _activePage = 'main'));
    }

    final activeTargetId = _selectedChar?.id ?? _selectedGroup?.id;
    final targetSessions = activeTargetId == null
        ? <ChatSessionItem>[]
        : _sessions.where((s) => s.targetId == activeTargetId).toList();

    return Scaffold(
      backgroundColor: t.bgPrimary,
      body: Row(
        children: [
          // ═══ SIDEBAR (284px, exact match to styles.css) ═══
          Container(
            width: 284,
            decoration: BoxDecoration(
              color: t.bgSecondary,
              border: Border(right: BorderSide(color: t.borderColor)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Sidebar Header (56px)
                Container(
                  height: 56,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  decoration: BoxDecoration(
                    border: Border(bottom: BorderSide(color: t.borderColor)),
                  ),
                  child: Row(
                    children: [
                      Text('✦', style: TextStyle(color: t.accentPrimary, fontSize: 20)),
                      const SizedBox(width: 10),
                      Text('AI Chat', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: t.textPrimary)),
                      const Spacer(),
                      _sidebarIconBtn(Icons.favorite_border, 'Support Project', () => setState(() => _activePage = 'donate'), t),
                      const SizedBox(width: 4),
                      _sidebarIconBtn(Icons.settings_outlined, 'Settings', () => setState(() => _activePage = 'settings'), t),
                    ],
                  ),
                ),

                // Sidebar Tabs (Characters | Group Chats)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    border: Border(bottom: BorderSide(color: t.borderSubtle)),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: _SidebarTabButton(
                          icon: Icons.person_outline,
                          label: _l10n.t('sidebar.tab_characters', 'Characters'),
                          active: _sidebarTab == 0,
                          tokens: t,
                          onTap: () => setState(() => _sidebarTab = 0),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: _SidebarTabButton(
                          icon: Icons.groups_outlined,
                          label: _l10n.t('sidebar.tab_groups', 'Group Chats'),
                          active: _sidebarTab == 1,
                          tokens: t,
                          onTap: () => setState(() => _sidebarTab = 1),
                        ),
                      ),
                    ],
                  ),
                ),

                // + New Character / + New Group button
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
                  child: InkWell(
                    onTap: () => _sidebarTab == 0 ? _showCharacterDialog() : _showGroupDialog(),
                    borderRadius: BorderRadius.circular(6),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: t.bgTertiary,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: t.borderColor),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.add, size: 16, color: t.accentPrimary),
                          const SizedBox(width: 8),
                          Text(
                            _sidebarTab == 0 ? 'New Character' : 'New Group',
                            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: t.textPrimary),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

                // Section Title
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
                  child: Text(
                    _sidebarTab == 0 ? 'Characters' : 'Group List',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: t.textMuted),
                  ),
                ),

                // Search input
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                  child: TextField(
                    controller: _searchCtrl,
                    onChanged: (v) => setState(() => _searchQuery = v),
                    style: TextStyle(fontSize: 13, color: t.textPrimary),
                    decoration: InputDecoration(
                      prefixIcon: Icon(Icons.search, size: 15, color: t.textMuted),
                      suffixIcon: _searchQuery.isNotEmpty
                          ? IconButton(
                              icon: Icon(Icons.close, size: 14, color: t.textMuted),
                              onPressed: () {
                                _searchCtrl.clear();
                                setState(() => _searchQuery = '');
                              },
                            )
                          : null,
                      hintText: _sidebarTab == 0 ? 'Search characters…' : 'Search groups…',
                    ),
                  ),
                ),

                // Character / Group List
                Expanded(
                  flex: 3,
                  child: _sidebarTab == 0
                      ? ListView(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          children: _characters
                              .where((c) => c.name.toLowerCase().contains(_searchQuery.toLowerCase()))
                              .map((c) => _buildSidebarCharacterItem(c, t))
                              .toList(),
                        )
                      : ListView(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          children: _groups
                              .where((g) => g.name.toLowerCase().contains(_searchQuery.toLowerCase()))
                              .map((g) => _buildSidebarGroupItem(g, t))
                              .toList(),
                        ),
                ),

                // Chat History section
                if (targetSessions.isNotEmpty) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
                    child: Text(
                      'Chat History',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: t.textMuted),
                    ),
                  ),
                  Expanded(
                    flex: 2,
                    child: ListView(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      children: targetSessions.map((s) {
                        final isCurrent = _activeSession?.id == s.id;
                        return InkWell(
                          onTap: () => setState(() => _activeSession = s),
                          borderRadius: BorderRadius.circular(6),
                          child: Container(
                            margin: const EdgeInsets.only(bottom: 2),
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: isCurrent ? t.bgTertiary : Colors.transparent,
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: isCurrent ? t.borderColor : Colors.transparent),
                            ),
                            child: Row(
                              children: [
                                Icon(Icons.chat_bubble_outline, size: 14, color: isCurrent ? t.accentPrimary : t.textMuted),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    s.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(fontSize: 13, color: isCurrent ? t.textPrimary : t.textSecondary),
                                  ),
                                ),
                                InkWell(
                                  onTap: () {
                                    DesktopDb.deleteSession(s.id);
                                    setState(() {
                                      _sessions.remove(s);
                                      if (_activeSession == s) _activeSession = null;
                                    });
                                  },
                                  child: Icon(Icons.delete_outline, size: 15, color: t.textMuted),
                                ),
                              ],
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ],

                // Sidebar Footer (Connection Status)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    border: Border(top: BorderSide(color: t.borderColor)),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: _isConnected ? t.success : t.textMuted,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        _isConnected ? 'Connected' : 'Disconnected',
                        style: TextStyle(fontSize: 12.5, color: t.textSecondary),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // ═══ MAIN AREA ═══
          Expanded(
            child: _activeSession == null ? _buildWelcomeScreen(t) : _buildChatView(t),
          ),
        ],
      ),
    );
  }

  Widget _buildSidebarCharacterItem(CharacterItem c, AiThemeTokens t) {
    final active = _selectedChar?.id == c.id;
    return InkWell(
      onTap: () => _openCharacter(c),
      borderRadius: BorderRadius.circular(8),
      child: Container(
        margin: const EdgeInsets.only(bottom: 2),
        decoration: BoxDecoration(
          color: active ? t.bgTertiary : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: active ? t.borderColor : Colors.transparent),
        ),
        child: Stack(
          children: [
            if (active)
              Positioned(
                left: 0,
                top: 8,
                bottom: 8,
                child: Container(
                  width: 2.5,
                  decoration: BoxDecoration(
                    color: t.accentPrimary,
                    borderRadius: const BorderRadius.horizontal(right: Radius.circular(2)),
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: Row(
                children: [
                  RoundedSquareAvatar(
                    bytes: c.avatarBytes,
                    fallbackLabel: c.name,
                    size: 34,
                    radius: 6,
                    tokens: t,
                    active: active,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          c.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                            color: t.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          c.personality,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 12, color: t.textMuted),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSidebarGroupItem(GroupItem g, AiThemeTokens t) {
    final active = _selectedGroup?.id == g.id;
    return InkWell(
      onTap: () => _openGroup(g),
      borderRadius: BorderRadius.circular(8),
      child: Container(
        margin: const EdgeInsets.only(bottom: 2),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: active ? t.bgTertiary : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: active ? t.borderColor : Colors.transparent),
        ),
        child: Row(
          children: [
            RoundedSquareAvatar(
              fallbackLabel: g.name,
              size: 34,
              radius: 6,
              tokens: t,
              active: active,
              icon: Icons.groups_outlined,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(g.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: t.textPrimary)),
                  Text('${g.memberIds.length} members', style: TextStyle(fontSize: 12, color: t.textMuted)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ═══ WELCOME SCREEN (Exact 3-step cards matching index.html) ═══
  Widget _buildWelcomeScreen(AiThemeTokens t) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('✦', style: TextStyle(fontSize: 42, color: t.accentPrimary)),
              const SizedBox(height: 10),
              Text('AI Character Chat', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: t.textPrimary)),
              const SizedBox(height: 6),
              Text(
                'Create custom AI characters and chat with them — powered by your own LLM',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14, color: t.textSecondary),
              ),
              const SizedBox(height: 24),
              _welcomeStep(t, '1', 'Start your LLM backend', 'Run your Kaggle notebook (or auto-start via Kaggle Token) and wait until llama-server is ready.'),
              const SizedBox(height: 10),
              _welcomeStep(t, '2', 'Connect your backend URL', 'Paste your Cloudflare tunnel URL and API key into Settings.'),
              const SizedBox(height: 10),
              _welcomeStep(t, '3', 'Create a character & start chatting', 'Define personality, scenario, and opening dialogue to begin.'),
              const SizedBox(height: 24),
              Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 42,
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: t.accentPrimary,
                          foregroundColor: t.textOnAccent,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                        onPressed: () => setState(() => _activePage = 'settings'),
                        icon: const Icon(Icons.settings_outlined, size: 16),
                        label: const Text('Open Settings', style: TextStyle(fontWeight: FontWeight.w600)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: SizedBox(
                      height: 42,
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          backgroundColor: t.bgSecondary,
                          foregroundColor: t.textSecondary,
                          side: BorderSide(color: t.borderColor),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                        onPressed: () => setState(() => _activePage = 'donate'),
                        icon: const Icon(Icons.favorite_border, size: 16),
                        label: const Text('Support Project', style: TextStyle(fontWeight: FontWeight.w600)),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _welcomeStep(AiThemeTokens t, String num, String title, String desc) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: t.bgSecondary,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: t.borderColor),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(shape: BoxShape.circle, color: t.accentPrimary),
            alignment: Alignment.center,
            child: Text(num, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: t.textOnAccent)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: t.textPrimary)),
                const SizedBox(height: 2),
                Text(desc, style: TextStyle(fontSize: 12.5, height: 1.45, color: t.textSecondary)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ═══ CHAT VIEW (Exact match to index.html + styles.css) ═══
  Widget _buildChatView(AiThemeTokens t) {
    final sess = _activeSession!;
    final title = _selectedChar?.name ?? _selectedGroup?.name ?? 'Chat';
    final userName = _activeUserName(sess.targetId);
    final groupMembers = sess.isGroup && _selectedGroup != null
        ? _characters.where((c) => _selectedGroup!.memberIds.contains(c.id)).toList()
        : <CharacterItem>[];

    return Column(
      children: [
        // Chat Header (56px, bgSecondary, exact top-right icon order: New Chat -> Edit -> Memory)
        Container(
          height: 56,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            color: t.bgSecondary,
            border: Border(bottom: BorderSide(color: t.borderColor)),
          ),
          child: Row(
            children: [
              RoundedSquareAvatar(
                bytes: _selectedChar?.avatarBytes,
                fallbackLabel: title,
                size: 34,
                radius: 6,
                tokens: t,
                active: true,
                icon: _selectedGroup != null ? Icons.groups_outlined : null,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: t.textPrimary)),
                    Text(
                      _isGenerating ? 'typing...' : (_isConnected ? 'Online' : 'Offline'),
                      style: TextStyle(fontSize: 11.5, color: t.textMuted),
                    ),
                  ],
                ),
              ),
              _sidebarIconBtn(
                Icons.add_comment_outlined,
                'New Chat',
                () {
                  if (_selectedChar != null) _openCharacter(_selectedChar!, forceNewSession: true);
                  if (_selectedGroup != null) _openGroup(_selectedGroup!, forceNewSession: true);
                },
                t,
              ),
              const SizedBox(width: 4),
              if (_selectedChar != null)
                _sidebarIconBtn(
                  Icons.edit_outlined,
                  'Edit Character',
                  () => _showCharacterDialog(existing: _selectedChar),
                  t,
                ),
              const SizedBox(width: 4),
              _sidebarIconBtn(
                Icons.schedule,
                'View Memory',
                () => _showMemoryModal(sess),
                t,
              ),
            ],
          ),
        ),

        // Messages Stream (max-width 780px centered)
        Expanded(
          child: ListView.builder(
            controller: _scrollCtrl,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
            itemCount: sess.messages.length,
            itemBuilder: (context, idx) {
              final msg = sess.messages[idx];
              final speakerChar = msg.speakerId != null
                  ? _characters.where((c) => c.id == msg.speakerId).firstOrNull
                  : _selectedChar;

              return EditorialMessageRow(
                text: msg.activeText,
                isUser: msg.isUser,
                alternateIndex: msg.activeIdx,
                alternateCount: msg.alternates.length,
                status: msg.status,
                speakerName: sess.isGroup && !msg.isUser ? msg.speakerName : null,
                avatarBytes: msg.isUser ? null : speakerChar?.avatarBytes,
                avatarFallback: msg.isUser ? userName : (msg.speakerName ?? title),
                timeLabel: msg.timeLabel,
                fontSize: _chatFontSize,
                tokens: t,
                onPrevAlt: msg.activeIdx > 0 ? () => setState(() => msg.activeIdx--) : null,
                onNextAlt: msg.activeIdx < msg.alternates.length - 1 ? () => setState(() => msg.activeIdx++) : null,
                onRegenerate: !msg.isUser && !_isGenerating
                    ? () => _generateReply(sess, '', regenerateMsg: msg)
                    : null,
                onRecall: msg.status == 'INTERRUPTED' ? () => _recallMessage(sess, msg) : null,
                onSaveEdit: (newText) {
                  setState(() => msg.alternates[msg.activeIdx] = newText);
                  DesktopDb.upsertMessage(
                    id: msg.id,
                    sessionId: sess.id,
                    isUser: msg.isUser,
                    alternates: msg.alternates,
                    activeIdx: msg.activeIdx,
                    status: msg.status,
                    requestId: msg.requestId,
                    speakerName: msg.speakerName,
                    createdAt: msg.createdAt,
                  );
                },
                onDelete: () {
                  DesktopDb.deleteMessage(msg.id);
                  setState(() => sess.messages.remove(msg));
                },
              );
            },
          ),
        ),

        // Composer container (max-width 820px centered, matches styles.css)
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 820),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (_isGenerating)
                    Padding(
                      padding: const EdgeInsets.only(left: 12, bottom: 6),
                      child: Text('● ● ●  typing...', style: TextStyle(fontSize: 12, color: t.textSecondary)),
                    ),
                  if (sess.isGroup && groupMembers.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Row(
                                children: groupMembers.map((m) {
                                  final sel = _activeGroupSpeakerId == m.id;
                                  return Padding(
                                    padding: const EdgeInsets.only(right: 6),
                                    child: ChoiceChip(
                                      label: Text('@${m.name}', style: const TextStyle(fontSize: 12)),
                                      selected: sel,
                                      onSelected: (_) => setState(() => _activeGroupSpeakerId = m.id),
                                    ),
                                  );
                                }).toList(),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          OutlinedButton.icon(
                            onPressed: _isGenerating
                                ? null
                                : () {
                                    final sp = groupMembers.where((c) => c.id == _activeGroupSpeakerId).firstOrNull ?? groupMembers.first;
                                    _generateReply(sess, '', forcedSpeaker: sp);
                                  },
                            icon: const Icon(Icons.play_arrow, size: 15),
                            label: const Text('Take Turn', style: TextStyle(fontSize: 12)),
                          ),
                        ],
                      ),
                    ),
                  Container(
                    padding: const EdgeInsets.fromLTRB(16, 8, 10, 8),
                    decoration: BoxDecoration(
                      color: t.bgSecondary,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: t.borderColor),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _inputCtrl,
                            minLines: 1,
                            maxLines: 6,
                            onSubmitted: (_) => _sendMessage(),
                            style: TextStyle(fontSize: 15, color: t.textPrimary, height: 1.5),
                            decoration: InputDecoration(
                              hintText: 'Type a message...',
                              filled: false,
                              border: InputBorder.none,
                              enabledBorder: InputBorder.none,
                              focusedBorder: InputBorder.none,
                              contentPadding: const EdgeInsets.symmetric(vertical: 6),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        InkWell(
                          onTap: _isGenerating ? null : _sendMessage,
                          borderRadius: BorderRadius.circular(6),
                          child: Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              color: _isGenerating
                                  ? t.accentPrimary.withValues(alpha: 0.35)
                                  : t.accentPrimary,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Icon(Icons.send, size: 16, color: t.textOnAccent),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  // ═══ DEDICATED SETTINGS PAGE (Exact match to settings.css + settings.html + docs/plan) ═══
  Widget _buildFullSettingsPage(AiThemeTokens t) {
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
      backgroundColor: t.bgPrimary,
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 60),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1040),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Topbar matching settings.css
                Row(
                  children: [
                    InkWell(
                      onTap: () => setState(() => _activePage = 'main'),
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: t.borderColor),
                        ),
                        child: Icon(Icons.arrow_back, size: 18, color: t.textSecondary),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Text('Settings', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700, color: t.textPrimary)),
                  ],
                ),
                const SizedBox(height: 22),

                // Two-column layout: 210px bordered menu card + panel card
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 210,
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: t.bgSecondary,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: t.borderColor),
                      ),
                      child: Column(
                        children: [
                          for (int i = 0; i < tabs.length; i++)
                            InkWell(
                              onTap: () => setState(() => _settingsTab = i),
                              borderRadius: BorderRadius.circular(6),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                margin: const EdgeInsets.only(bottom: 2),
                                decoration: BoxDecoration(
                                  color: _settingsTab == i ? t.accentGlow : Colors.transparent,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      tabs[i].$1,
                                      size: 16,
                                      color: _settingsTab == i ? t.accentPrimary : t.textSecondary,
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Text(
                                        tabs[i].$2,
                                        style: TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: _settingsTab == i ? FontWeight.w600 : FontWeight.w500,
                                          color: _settingsTab == i ? t.accentPrimary : t.textSecondary,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 22),
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.all(22),
                        decoration: BoxDecoration(
                          color: t.bgSecondary,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: t.borderColor),
                        ),
                        child: _buildSettingsTabContent(t),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSettingsTabContent(AiThemeTokens t) {
    switch (_settingsTab) {
      case 0: // Configuration (Kaggle-only + Direct Tunnel)
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _badge('1. DIRECT LLM CONNECTION', t),
            Text('Backend Connection', style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700, color: t.textPrimary)),
            const SizedBox(height: 4),
            Text('Point the app at your running Kaggle LLM server via Cloudflare Tunnel.', style: TextStyle(fontSize: 13.5, color: t.textSecondary)),
            const SizedBox(height: 16),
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
              onChanged: (v) {
                _modelAlias = v.trim();
                DesktopDb.setSetting('modelAlias', _modelAlias);
              },
              decoration: const InputDecoration(labelText: 'Model Alias'),
            ),
            const Divider(height: 32),
            _badge('2. KAGGLE REMOTE RUNNER (NO BROWSER)', t),
            Text('Kaggle Token & Auto-Tunnel', style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700, color: t.textPrimary)),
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
                    onChanged: (v) {
                      _kaggleKernelSlug = v.trim();
                      DesktopDb.setSetting('kaggleKernelSlug', _kaggleKernelSlug);
                    },
                    decoration: const InputDecoration(labelText: 'Kernel Slug'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    initialValue: _kaggleDatasetSlug,
                    onChanged: (v) {
                      _kaggleDatasetSlug = v.trim();
                      DesktopDb.setSetting('kaggleDatasetSlug', _kaggleDatasetSlug);
                    },
                    decoration: const InputDecoration(labelText: 'Tunnel Dataset Slug'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Heartbeat Otomatis (60 detik)', style: TextStyle(fontSize: 14)),
              subtitle: Text('Menjaga watchdog 30 menit Kaggle agar GPU tidak mati saat app aktif.', style: TextStyle(fontSize: 12, color: t.textSecondary)),
              value: _heartbeatEnabled,
              onChanged: (v) => setState(() => _heartbeatEnabled = v),
            ),
            const Divider(height: 28),
            _badge('3. STREAMING & RECALL', t),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('SSE Token Streaming', style: TextStyle(fontSize: 14)),
              value: _sseStreamingEnabled,
              onChanged: (v) => setState(() => _sseStreamingEnabled = v),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Recall Chat dari Kaggle Gateway (Unique Request ID)', style: TextStyle(fontSize: 14)),
              value: _recallEnabled,
              onChanged: (v) => setState(() => _recallEnabled = v),
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: t.accentPrimary, foregroundColor: t.textOnAccent),
                  onPressed: () async {
                    if (_kaggleUser.isEmpty || _kaggleKey.isEmpty) {
                      setState(() => _connectionTestMsg = 'Isi Kaggle Username & Key terlebih dahulu.');
                      return;
                    }
                    try {
                      final auth = 'Basic ${base64Encode(utf8.encode('$_kaggleUser:$_kaggleKey'))}';
                      final r = await http.get(
                        Uri.parse('https://www.kaggle.com/api/v1/datasets/download/$_kaggleUser/$_kaggleDatasetSlug/tunnel_state.json'),
                        headers: {'Authorization': auth},
                      );
                      if (r.statusCode == 200) {
                        final j = jsonDecode(r.body);
                        _baseUrl = (j['tunnel_url'] ?? '').toString().replaceAll(RegExp(r'/+$'), '');
                        _apiKey = (j['api_key'] ?? 'sk-kaggle-local').toString();
                        await DesktopDb.setSetting('baseUrl', _baseUrl);
                        await DesktopDb.setSetting('apiKey', _apiKey);
                        setState(() {
                          _isConnected = true;
                          _connectionTestMsg = 'Tunnel ditemukan: $_baseUrl';
                        });
                      } else {
                        setState(() => _connectionTestMsg = 'Kaggle HTTP ${r.statusCode}');
                      }
                    } catch (e) {
                      setState(() => _connectionTestMsg = 'Error: $e');
                    }
                  },
                  child: const Text('Fetch Tunnel dari Kaggle'),
                ),
                OutlinedButton(
                  onPressed: () async {
                    if (_baseUrl.isEmpty) {
                      setState(() => _connectionTestMsg = 'Isi Backend Base URL terlebih dahulu.');
                      return;
                    }
                    try {
                      final r = await http.get(Uri.parse('$_baseUrl/health'));
                      setState(() {
                        _isConnected = r.statusCode == 200;
                        _connectionTestMsg = _isConnected ? 'Connected (HTTP 200)' : 'HTTP ${r.statusCode}';
                      });
                    } catch (e) {
                      setState(() {
                        _isConnected = false;
                        _connectionTestMsg = 'Gagal: $e';
                      });
                    }
                  },
                  child: const Text('Test Connection'),
                ),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(foregroundColor: t.danger),
                  onPressed: _baseUrl.isEmpty
                      ? null
                      : () async {
                          try {
                            await http.post(
                              Uri.parse('$_baseUrl/__aichat_admin/shutdown'),
                              headers: {'Authorization': 'Bearer $_apiKey'},
                            );
                            setState(() {
                              _isConnected = false;
                              _connectionTestMsg = 'Shutdown dikirim ke Kaggle.';
                            });
                          } catch (e) {
                            setState(() => _connectionTestMsg = 'Shutdown gagal: $e');
                          }
                        },
                  child: const Text('Shutdown Kernel'),
                ),
              ],
            ),
            if (_connectionTestMsg.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(_connectionTestMsg, style: TextStyle(fontSize: 13, color: t.accentPrimary)),
            ],
          ],
        );

      case 1: // Sync (QR)
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _badge('LOCAL-FIRST NETWORK SYNC', t),
            Text('Sync PC ↔ Android (QR & Streaming)', style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700, color: t.textPrimary)),
            const SizedBox(height: 12),
            Row(
              children: [
                FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: t.accentPrimary, foregroundColor: t.textOnAccent),
                  onPressed: _startLocalSyncServer,
                  child: const Text('Buat QR Sync (Buka Penerima)'),
                ),
                const SizedBox(width: 10),
                if (_syncServer != null)
                  OutlinedButton(
                    onPressed: () async {
                      await _syncServer?.close(force: true);
                      setState(() {
                        _syncServer = null;
                        _syncQrJson = null;
                        _syncStatusText = 'Ditutup';
                      });
                    },
                    child: const Text('Tutup Sesi'),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Text('Status: $_syncStatusText', style: TextStyle(fontSize: 12.5, color: t.textSecondary)),
            if (_syncQrJson != null) ...[
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: t.bgPrimary,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: t.borderColor),
                ),
                child: Row(
                  children: [
                    Container(
                      color: Colors.white,
                      padding: const EdgeInsets.all(12),
                      child: QrImageView(data: _syncQrJson!, size: 240),
                    ),
                    const SizedBox(width: 20),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Scan QR dari Android', style: TextStyle(fontWeight: FontWeight.w600, color: t.textPrimary)),
                          const SizedBox(height: 6),
                          Text('Token Ephemeral kedaluwarsa otomatis dalam 5 menit.', style: TextStyle(fontSize: 12.5, color: t.textSecondary)),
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
            ],
            const Divider(height: 28),
            Text('Kategori Data Pengirim', style: TextStyle(fontWeight: FontWeight.w600, color: t.textPrimary)),
            ..._syncCategories.keys.map((k) => CheckboxListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(k, style: const TextStyle(fontSize: 13.5)),
                  value: _syncCategories[k],
                  onChanged: (v) => setState(() => _syncCategories[k] = v ?? true),
                )),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Cek Duplikat & Diff Otomatis (SHA-256)', style: TextStyle(fontSize: 13.5)),
              value: _syncCheckDiff,
              onChanged: (v) => setState(() => _syncCheckDiff = v),
            ),
          ],
        );

      case 2: // Persona (Exact match to settings.html + SQLite persistence)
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
                      Text('User Personas', style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700, color: t.textPrimary)),
                      const SizedBox(height: 4),
                      Text(
                        'Manage the identities you use when conversing with characters or groups.',
                        style: TextStyle(fontSize: 13.5, color: t.textSecondary),
                      ),
                    ],
                  ),
                ),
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
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    width: 170,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: isSel ? t.accentGlow : t.bgTertiary,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: isSel ? t.accentPrimary : t.borderColor),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5, color: t.textPrimary)),
                        Text('${p.gender}${p.age.isNotEmpty ? ' • ${p.age}' : ''}', style: TextStyle(fontSize: 12, color: t.textMuted)),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: t.bgPrimary,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: t.borderColor),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      _badge('Persona #$activeIdx', t),
                      const Spacer(),
                      if (_personas.length > 1)
                        OutlinedButton(
                          style: OutlinedButton.styleFrom(foregroundColor: t.danger),
                          onPressed: () {
                            DesktopDb.deletePersona(activeP.id);
                            setState(() {
                              _personas.remove(activeP);
                              _selectedPersona = _personas.first;
                            });
                          },
                          child: const Text('Delete Persona'),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      RoundedSquareAvatar(fallbackLabel: activeP.name, size: 64, radius: 8, tokens: t, active: true),
                      const SizedBox(width: 14),
                      Expanded(
                        child: TextFormField(
                          key: ValueKey('pname_${activeP.id}'),
                          initialValue: activeP.name,
                          onChanged: (v) => activeP.name = v,
                          decoration: const InputDecoration(
                            labelText: 'Name',
                            helperText: 'Used by characters to address you ({{user}})',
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
                  Text('Additional Attributes (Optional)', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: t.textPrimary)),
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
                          controller: _personaExtraValCtrl,
                          decoration: const InputDecoration(hintText: 'Attribute value...'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton(
                        onPressed: () {
                          final val = _personaExtraValCtrl.text.trim();
                          if (val.isEmpty) return;
                          setState(() {
                            activeP.extraAttributes[_personaExtraKey] = val;
                            _personaExtraValCtrl.clear();
                          });
                        },
                        child: const Text('+ Add'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      FilledButton(
                        style: FilledButton.styleFrom(backgroundColor: t.accentPrimary, foregroundColor: t.textOnAccent),
                        onPressed: () {
                          DesktopDb.upsertPersona(
                            id: activeP.id,
                            name: activeP.name,
                            gender: activeP.gender,
                            age: activeP.age,
                            height: activeP.height,
                            weight: activeP.weight,
                            extraAttributes: activeP.extraAttributes,
                          );
                          setState(() => _personaSavedIndicator = true);
                        },
                        child: const Text('Save Persona'),
                      ),
                      const SizedBox(width: 12),
                      if (_personaSavedIndicator) Text('● Saved', style: TextStyle(color: t.success, fontSize: 13)),
                    ],
                  ),
                ],
              ),
            ),
          ],
        );

      case 3: // Appearance (Exact match to settings.html + settings.css)
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Appearance & Theme', style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700, color: t.textPrimary)),
            const SizedBox(height: 4),
            Text(
              'Calm, low-glare surfaces designed for long reading sessions. System mode is the default; switch modes or customize the surface and accent colors below.',
              style: TextStyle(fontSize: 13.5, color: t.textSecondary),
            ),
            const SizedBox(height: 18),
            Text('Theme:', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: t.textSecondary)),
            const SizedBox(height: 6),
            _segmentedBar(
              t,
              options: [('system', 'System'), ('dark', 'Dark'), ('light', 'Light')],
              selected: _themeMode,
              onSelect: (m) {
                setState(() {
                  _themeMode = m;
                  _draftAccent = m == 'light' ? AiThemeTokens.lightDefaultAccent : AiThemeTokens.darkDefaultAccent;
                  _draftBg = m == 'light' ? AiThemeTokens.lightDefaultBg : AiThemeTokens.darkDefaultBg;
                  _themeSavedIndicator = false;
                });
                widget.onThemeChanged(_draftAccent, _draftBg);
              },
            ),
            const SizedBox(height: 16),
            Text('Font size:', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: t.textSecondary)),
            const SizedBox(height: 6),
            _segmentedBar(
              t,
              options: [('small', 'Small'), ('medium', 'Medium'), ('large', 'Large')],
              selected: _fontSizePreset,
              onSelect: (sz) => setState(() {
                _fontSizePreset = sz;
                _themeSavedIndicator = false;
              }),
            ),
            const SizedBox(height: 18),
            // Primary accent & Base surface color cards (with editable hex!)
            Row(
              children: [
                Expanded(
                  child: _colorPickerCard(
                    t,
                    label: 'Primary accent',
                    color: _draftAccent,
                    onHexChanged: (c) {
                      setState(() {
                        _draftAccent = c;
                        _themeSavedIndicator = false;
                      });
                      widget.onThemeChanged(_draftAccent, _draftBg);
                    },
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: _colorPickerCard(
                    t,
                    label: 'Base surface',
                    color: _draftBg,
                    onHexChanged: (c) {
                      setState(() {
                        _draftBg = c;
                        _themeSavedIndicator = false;
                      });
                      widget.onThemeChanged(_draftAccent, _draftBg);
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Text('Curated palettes:', style: TextStyle(fontSize: 13, color: t.textSecondary)),
                const SizedBox(width: 12),
                ...AiThemeTokens.curatedPalettes.map((p) {
                  return Padding(
                    padding: const EdgeInsets.only(right: 10),
                    child: Tooltip(
                      message: p.name,
                      child: InkWell(
                        onTap: () {
                          setState(() {
                            _themeMode = p.isLight ? 'light' : 'dark';
                            _draftAccent = p.accent;
                            _draftBg = p.bg;
                            _themeSavedIndicator = false;
                          });
                          widget.onThemeChanged(p.accent, p.bg);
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
                              colors: [p.accent, p.bg],
                              stops: const [0.5, 0.5],
                            ),
                            border: Border.all(color: t.borderColor, width: 1.5),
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
                  style: FilledButton.styleFrom(backgroundColor: t.accentPrimary, foregroundColor: t.textOnAccent),
                  onPressed: () {
                    DesktopDb.setSetting('themeMode', _themeMode);
                    DesktopDb.setSetting('fontSizePreset', _fontSizePreset);
                    DesktopDb.setSetting('accentHex', AiThemeTokens.toHex(_draftAccent));
                    DesktopDb.setSetting('bgHex', AiThemeTokens.toHex(_draftBg));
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
                      _draftAccent = AiThemeTokens.darkDefaultAccent;
                      _draftBg = AiThemeTokens.darkDefaultBg;
                      _themeSavedIndicator = false;
                    });
                    widget.onThemeChanged(_draftAccent, _draftBg);
                  },
                  child: const Text('Reset to Default'),
                ),
                const SizedBox(width: 12),
                if (_themeSavedIndicator) Text('● Saved', style: TextStyle(color: t.success, fontSize: 13)),
              ],
            ),
            const SizedBox(height: 22),
            Text('Live preview', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: t.textSecondary)),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: t.bgPrimary,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: t.borderColor),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  EditorialMessageRow(
                    text: '*The rain outside has settled into a quiet mist.* "Tell me what you would like to explore next."',
                    isUser: false,
                    alternateIndex: 0,
                    alternateCount: 1,
                    status: 'DONE',
                    avatarFallback: 'A',
                    timeLabel: '07:45',
                    fontSize: _chatFontSize,
                    tokens: t,
                    showActions: false,
                  ),
                  EditorialMessageRow(
                    text: 'Let\'s review the notes from our last chapter.',
                    isUser: true,
                    alternateIndex: 0,
                    alternateCount: 1,
                    status: 'DONE',
                    avatarFallback: 'U',
                    timeLabel: '07:45',
                    fontSize: _chatFontSize,
                    tokens: t,
                    showActions: false,
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      FilledButton(
                        style: FilledButton.styleFrom(backgroundColor: t.accentPrimary, foregroundColor: t.textOnAccent),
                        onPressed: () {},
                        child: const Text('Send'),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton(onPressed: () {}, child: const Text('Regenerate')),
                      const SizedBox(width: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: t.bgTertiary,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: t.borderColor),
                        ),
                        child: Text('● Connected', style: TextStyle(fontSize: 11.5, color: t.success)),
                      ),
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
            Text('Accessibility', style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700, color: t.textPrimary)),
            const SizedBox(height: 12),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Auto-Translate UI (Package)', style: TextStyle(fontSize: 14)),
              subtitle: Text('Menerjemahkan antarmuka UI otomatis dari package bahasa yang sudah ada.', style: TextStyle(fontSize: 12.5, color: t.textSecondary)),
              value: _autoTranslateUi,
              onChanged: (v) {
                DesktopDb.setSetting('autoTranslateUi', v.toString());
                setState(() => _autoTranslateUi = v);
              },
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _imageProvider,
              decoration: const InputDecoration(labelText: 'Image Search Provider (Default: Pinterest)'),
              items: const [
                DropdownMenuItem(value: 'pinterest', child: Text('Pinterest (Default)')),
                DropdownMenuItem(value: 'wikimedia', child: Text('Wikimedia Commons')),
              ],
              onChanged: (v) {
                final next = v ?? 'pinterest';
                DesktopDb.setSetting('imageProvider', next);
                setState(() => _imageProvider = next);
              },
            ),
          ],
        );

      case 5: // Notifications
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _badge('IN-APP RICH INBOX', t),
            Text('Notifications & Dev Messages', style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700, color: t.textPrimary)),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: t.bgPrimary,
                borderRadius: BorderRadius.circular(10),
                border: Border(
                  left: BorderSide(color: t.accentPrimary, width: 3),
                  top: BorderSide(color: t.borderColor),
                  right: BorderSide(color: t.borderColor),
                  bottom: BorderSide(color: t.borderColor),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _badge('CHANGELOG • v2.0.0', t),
                  Text('Full UI/UX Parity — Native Android & Windows Desktop', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: t.textPrimary)),
                  const SizedBox(height: 6),
                  Text(
                    'Desain, warna anti-glare, tipografi bubble editorial, modal karakter/memori, dan Settings kini 100% selaras dengan versi web asli.',
                    style: TextStyle(fontSize: 13.5, height: 1.5, color: t.textSecondary),
                  ),
                ],
              ),
            ),
          ],
        );

      default: // .AIPack Backup
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _badge('ARCHIVE BACKUP (.AIPACK)', t),
            Text('Export & Import .AIPack', style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700, color: t.textPrimary)),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _aipackScope,
              decoration: const InputDecoration(labelText: 'Cakupan Export'),
              items: const [
                DropdownMenuItem(value: 'full', child: Text('Full App Backup (Semua Karakter, Chat, Persona, Memori)')),
                DropdownMenuItem(value: 'characters', child: Text('Karakter Saja')),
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
              contentPadding: EdgeInsets.zero,
              title: const Text('Mode Import Cerdas', style: TextStyle(fontSize: 13.5)),
              subtitle: Text('Otomatis menggabungkan karakter, persona, sesi, dan memori.', style: TextStyle(fontSize: 12, color: t.textSecondary)),
              value: _aipackSmartImport,
              onChanged: (v) => setState(() => _aipackSmartImport = v),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _aipackImportPathCtrl,
              decoration: const InputDecoration(
                labelText: 'Path File .aipack untuk Import',
                hintText: 'Contoh: C:\\Users\\...\\Documents\\AIChat-Backups\\aichat_backup.aipack',
              ),
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: t.accentPrimary, foregroundColor: t.textOnAccent),
                  onPressed: _exportDesktopAiPack,
                  icon: const Icon(Icons.upload_file_outlined, size: 16),
                  label: const Text('Export .AIPack'),
                ),
                OutlinedButton.icon(
                  onPressed: _importDesktopAiPack,
                  icon: const Icon(Icons.download_outlined, size: 16),
                  label: const Text('Import .AIPack'),
                ),
              ],
            ),
            if (_aipackStatusMsg.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(_aipackStatusMsg, style: TextStyle(fontSize: 12.5, color: t.accentPrimary)),
            ],
          ],
        );
    }
  }

  Widget _segmentedBar(
    AiThemeTokens t, {
    required List<(String, String)> options,
    required String selected,
    required ValueChanged<String> onSelect,
  }) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: t.bgTertiary,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: t.borderColor),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: options.map((opt) {
          final active = selected == opt.$1;
          return InkWell(
            onTap: () => onSelect(opt.$1),
            borderRadius: BorderRadius.circular(6),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(
                color: active ? t.bgSecondary : Colors.transparent,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: active ? t.borderColor : Colors.transparent),
              ),
              child: Text(
                opt.$2,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                  color: active ? t.textPrimary : t.textSecondary,
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _colorPickerCard(
    AiThemeTokens t, {
    required String label,
    required Color color,
    required ValueChanged<Color> onHexChanged,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: t.bgPrimary,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: t.borderColor),
      ),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: t.borderColor),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: t.textPrimary)),
                const SizedBox(height: 2),
                SizedBox(
                  height: 26,
                  child: TextFormField(
                    key: ValueKey('${label}_${AiThemeTokens.toHex(color)}'),
                    initialValue: AiThemeTokens.toHex(color),
                    style: TextStyle(fontFamily: 'Consolas', fontSize: 12, color: t.textSecondary),
                    decoration: const InputDecoration(
                      isDense: true,
                      filled: false,
                      contentPadding: EdgeInsets.zero,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                    ),
                    onFieldSubmitted: (v) {
                      final parsed = AiThemeTokens.tryParseHex(v);
                      if (parsed != null) onHexChanged(parsed);
                    },
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _sidebarIconBtn(IconData icon, String tooltip, VoidCallback onTap, AiThemeTokens t) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: SizedBox(
          width: 34,
          height: 34,
          child: Icon(icon, size: 18, color: t.textSecondary),
        ),
      ),
    );
  }

  Widget _badge(String text, AiThemeTokens t) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: t.accentGlow,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(text, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: t.accentPrimary)),
    );
  }

  // ═══ MODALS (Matches public/index.html 1:1) ═══
  void _showCharacterDialog({CharacterItem? existing}) {
    final t = widget.tokens;
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    String gender = (existing?.gender ?? '').toLowerCase();
    if (!['', 'male', 'female', 'non-binary'].contains(gender)) gender = '';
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
          backgroundColor: t.bgSecondary,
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
                      Expanded(child: TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Character Name'))),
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
                      Expanded(child: TextField(controller: ageCtrl, decoration: const InputDecoration(labelText: 'Age'))),
                      const SizedBox(width: 12),
                      Column(
                        children: [
                          RoundedSquareAvatar(bytes: draftAvatarBytes, fallbackLabel: nameCtrl.text.isEmpty ? 'C' : nameCtrl.text, size: 58, radius: 8, tokens: t),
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
                        color: t.bgPrimary,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: t.borderColor),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Search Avatar (${_imageProvider.toUpperCase()})', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              Expanded(child: TextField(controller: searchCtrl, decoration: const InputDecoration(hintText: 'Search keyword...'))),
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
                  TextField(controller: persCtrl, maxLines: 4, decoration: const InputDecoration(labelText: 'Personality & Description')),
                  const SizedBox(height: 12),
                  TextField(controller: scenCtrl, maxLines: 3, decoration: const InputDecoration(labelText: 'Scenario / Setting')),
                  const SizedBox(height: 12),
                  TextField(controller: firstCtrl, maxLines: 3, decoration: const InputDecoration(labelText: 'First Message')),
                  const SizedBox(height: 12),
                  TextField(controller: exCtrl, maxLines: 3, decoration: const InputDecoration(labelText: 'Example Dialogue (optional)')),
                  const SizedBox(height: 12),
                  TextField(controller: sysCtrl, maxLines: 3, decoration: const InputDecoration(labelText: 'Additional System Prompt (optional)')),
                ],
              ),
            ),
          ),
          actions: [
            if (existing != null)
              TextButton(
                style: TextButton.styleFrom(foregroundColor: t.danger),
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
              style: FilledButton.styleFrom(backgroundColor: t.accentPrimary, foregroundColor: t.textOnAccent),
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
    final t = widget.tokens;
    final nameCtrl = TextEditingController();
    final scenCtrl = TextEditingController();
    String filterQuery = '';
    final selected = <String>{};

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          backgroundColor: t.bgSecondary,
          title: const Text('Create New Group'),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Group Name')),
                  const SizedBox(height: 10),
                  TextField(controller: scenCtrl, maxLines: 2, decoration: const InputDecoration(labelText: 'Room Scenario / Setting')),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Select Character Members', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                      Text('${selected.length} selected', style: TextStyle(fontSize: 12, color: t.accentPrimary)),
                    ],
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    onChanged: (v) => setLocal(() => filterQuery = v),
                    decoration: const InputDecoration(prefixIcon: Icon(Icons.search, size: 15), hintText: 'Filter characters to add…'),
                  ),
                  const SizedBox(height: 8),
                  ..._characters
                      .where((c) => c.name.toLowerCase().contains(filterQuery.toLowerCase()))
                      .take(12)
                      .map((c) => CheckboxListTile(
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
              style: FilledButton.styleFrom(backgroundColor: t.accentPrimary, foregroundColor: t.textOnAccent),
              onPressed: () {
                if (nameCtrl.text.trim().isEmpty || selected.isEmpty) return;
                final g = GroupItem(
                  id: 'grp_${DateTime.now().millisecondsSinceEpoch}',
                  name: nameCtrl.text.trim(),
                  scenario: scenCtrl.text,
                  memberIds: selected.toList(),
                );
                DesktopDb.upsertGroup(id: g.id, name: g.name, scenario: g.scenario, memberIds: g.memberIds);
                setState(() => _groups.insert(0, g));
                _openGroup(g);
                Navigator.pop(ctx);
              },
              child: const Text('Save Group'),
            ),
          ],
        ),
      ),
    );
  }

  void _showMemoryModal(ChatSessionItem sess) {
    final t = widget.tokens;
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
            backgroundColor: t.bgSecondary,
            title: Text('Memory — $targetName'),
            content: SizedBox(
              width: 620,
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('Remembered Facts', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 6),
                    if (draftFacts.isNotEmpty)
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: draftFacts
                            .map((f) => Chip(label: Text(f, style: const TextStyle(fontSize: 12)), onDeleted: () => setLocal(() => draftFacts.remove(f))))
                            .toList(),
                      ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(child: TextField(controller: factCtrl, decoration: const InputDecoration(hintText: 'Add new fact...'))),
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
                    Row(
                      children: [
                        const Text('User Persona', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                        const Spacer(),
                        TextButton(
                          onPressed: () {
                            Navigator.pop(ctx);
                            setState(() {
                              _activePage = 'settings';
                              _settingsTab = 2;
                            });
                          },
                          child: const Text('Manage in Settings', style: TextStyle(fontSize: 12)),
                        ),
                      ],
                    ),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: _personas.map((p) {
                        return ChoiceChip(
                          label: Text(p.name),
                          selected: p.id == draftPersonaId,
                          onSelected: (_) => setLocal(() => draftPersonaId = p.id),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: t.bgPrimary,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: t.borderColor),
                      ),
                      child: Text(
                        '${activeP.name} • ${activeP.gender}'
                        '${activeP.age.isNotEmpty ? ' • Age ${activeP.age}' : ''}'
                        '${activeP.height.isNotEmpty ? ' • ${activeP.height}cm' : ''}'
                        '${activeP.weight.isNotEmpty ? ' • ${activeP.weight}kg' : ''}',
                        style: TextStyle(fontSize: 12.5, color: t.textSecondary),
                      ),
                    ),
                    const Divider(height: 24),
                    const Text('Important Events', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 6),
                    if (draftEvents.isNotEmpty)
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: draftEvents
                            .map((ev) => Chip(label: Text(ev, style: const TextStyle(fontSize: 12)), onDeleted: () => setLocal(() => draftEvents.remove(ev))))
                            .toList(),
                      ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(child: TextField(controller: eventCtrl, decoration: const InputDecoration(hintText: 'Add event...'))),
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
                    const Text('Chat Summaries', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 6),
                    TextField(controller: summaryCtrl, maxLines: 3, decoration: const InputDecoration(hintText: 'Conversation summary...')),
                  ],
                ),
              ),
            ),
            actions: [
              OutlinedButton(
                onPressed: _baseUrl.isEmpty
                    ? null
                    : () async {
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
                style: FilledButton.styleFrom(backgroundColor: t.accentPrimary, foregroundColor: t.textOnAccent),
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
}

class _SidebarTabButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool active;
  final AiThemeTokens tokens;
  final VoidCallback onTap;

  const _SidebarTabButton({
    required this.icon,
    required this.label,
    required this.active,
    required this.tokens,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 8),
        decoration: BoxDecoration(
          color: active ? tokens.bgTertiary : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: active ? tokens.borderColor : Colors.transparent),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 14, color: active ? tokens.textPrimary : tokens.textSecondary),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                  color: active ? tokens.textPrimary : tokens.textSecondary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

extension on String {
  bool get isNotBlank => trim().isNotEmpty;
}
