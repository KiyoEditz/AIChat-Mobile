import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show AssetManifest, rootBundle;
import 'package:http/http.dart' as http;
import 'package:qr_flutter/qr_flutter.dart';

void main() {
  runApp(const AiChatDesktopApp());
}

class CharacterItem {
  final String id;
  final String name;
  final String personality;
  final String systemPrompt;
  final String firstMessage;
  final Uint8List? avatarBytes;

  CharacterItem({
    required this.id,
    required this.name,
    required this.personality,
    required this.systemPrompt,
    required this.firstMessage,
    this.avatarBytes,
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

  @override
  Widget build(BuildContext context) {
    final bg = _isDark ? const Color(0xFF0E1013) : const Color(0xFFF8F6F1);
    final surface = _isDark ? const Color(0xFF171A1F) : Colors.white;
    final textPrimary = _isDark ? const Color(0xFFECEAE4) : const Color(0xFF1D2024);

    return MaterialApp(
      title: 'AI Character Chat — Local',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: _isDark ? Brightness.dark : Brightness.light,
        useMaterial3: true,
        scaffoldBackgroundColor: bg,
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
      ),
      home: DesktopMainScreen(
        isDark: _isDark,
        accentColor: _accentColor,
        onThemeChanged: (dark, accent) => setState(() {
          _isDark = dark;
          _accentColor = accent;
        }),
      ),
    );
  }
}

class DesktopMainScreen extends StatefulWidget {
  final bool isDark;
  final Color accentColor;
  final void Function(bool dark, Color accent) onThemeChanged;

  const DesktopMainScreen({
    super.key,
    required this.isDark,
    required this.accentColor,
    required this.onThemeChanged,
  });

  @override
  State<DesktopMainScreen> createState() => _DesktopMainScreenState();
}

class _DesktopMainScreenState extends State<DesktopMainScreen> {
  int _sidebarTab = 0; // 0 = Characters, 1 = Group Chats
  bool _showSettings = false;
  int _settingsTab = 0;

  String _searchQuery = '';
  final List<CharacterItem> _characters = [];
  CharacterItem? _selectedChar;
  final Map<String, List<ChatMessageItem>> _chatHistories = {};
  final TextEditingController _inputCtrl = TextEditingController();
  final ScrollController _scrollCtrl = ScrollController();

  // Config & Kaggle
  String _baseUrl = '';
  String _apiKey = 'sk-kaggle-local';
  String _kaggleUser = '';
  String _kaggleKey = '';
  bool _isGenerating = false;

  // Accessibility & Appearance
  bool _autoTranslateUi = false;
  String _imageProvider = 'pinterest';
  String _uiLang = 'ID';
  String _aipackPassword = '';

  @override
  void initState() {
    super.initState();
    _loadDefaultCharacters();
  }

  Future<void> _loadDefaultCharacters() async {
    try {
      final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
      final charAssets = manifest
          .listAssets()
          .where((p) => p.startsWith('assets/default_characters/') && p.endsWith('.json'))
          .toList();

      final loaded = <CharacterItem>[];
      for (final assetPath in charAssets) {
        final raw = await rootBundle.loadString(assetPath);
        final map = jsonDecode(raw) as Map<String, dynamic>;
        Uint8List? avatarBytes;
        final avatarStr = (map['avatar'] ?? '').toString();
        if (avatarStr.contains('base64,')) {
          try {
            avatarBytes = base64Decode(avatarStr.split('base64,').last);
          } catch (_) {}
        }
        loaded.add(
          CharacterItem(
            id: (map['id'] ?? '').toString(),
            name: (map['name'] ?? 'Character').toString(),
            personality: (map['personality'] ?? '').toString(),
            systemPrompt: (map['systemPrompt'] ?? '').toString(),
            firstMessage: (map['firstMessage'] ?? '').toString(),
            avatarBytes: avatarBytes,
          ),
        );
      }

      if (mounted && loaded.isNotEmpty) {
        loaded.sort((a, b) => a.name.compareTo(b.name));
        setState(() {
          _characters.addAll(loaded);
          _selectCharacter(loaded.first);
        });
      }
    } catch (_) {}
  }

  void _selectCharacter(CharacterItem char) {
    _selectedChar = char;
    _chatHistories.putIfAbsent(char.id, () {
      if (char.firstMessage.isNotBlank) {
        return [
          ChatMessageItem(
            id: 'greeting_${char.id}',
            isUser: false,
            alternates: [char.firstMessage.replaceAll(RegExp(r'\{\{user\}\}', caseSensitive: false), 'User')],
          ),
        ];
      }
      return [];
    });
  }

  Future<void> _sendMessage() async {
    final text = _inputCtrl.text.trim();
    final char = _selectedChar;
    if (text.isEmpty || char == null || _isGenerating) return;
    _inputCtrl.clear();

    final msgs = _chatHistories[char.id]!;
    setState(() {
      msgs.add(ChatMessageItem(id: 'u_${DateTime.now().millisecondsSinceEpoch}', isUser: true, alternates: [text]));
      _isGenerating = true;
    });
    _scrollToBottom();

    if (_baseUrl.isEmpty) {
      setState(() {
        msgs.add(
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

    final reqId = 'req_${DateTime.now().millisecondsSinceEpoch}_${Random().nextInt(9999)}';
    final aiMsg = ChatMessageItem(
      id: 'a_${DateTime.now().millisecondsSinceEpoch}',
      isUser: false,
      alternates: [''],
      status: 'STREAMING',
      requestId: reqId,
    );
    setState(() => msgs.add(aiMsg));

    try {
      final client = http.Client();
      final req = http.Request('POST', Uri.parse('${_baseUrl.replaceAll(RegExp(r'/+$'), '')}/v1/chat/completions'));
      req.headers['Authorization'] = 'Bearer $_apiKey';
      req.headers['Content-Type'] = 'application/json';
      req.headers['x-request-id'] = reqId;
      req.body = jsonEncode({
        'model': 'character1',
        'stream': true,
        'messages': [
          {'role': 'system', 'content': '${char.systemPrompt}\n${char.personality}'},
          ...msgs.where((m) => m != aiMsg).map((m) => {'role': m.isUser ? 'user' : 'assistant', 'content': m.activeText}),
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
              setState(() => aiMsg.alternates[0] = buffer.toString());
              _scrollToBottom();
            }
          } catch (_) {}
        }
      }
      setState(() => aiMsg.status = 'DONE');
      client.close();
    } catch (_) {
      setState(() => aiMsg.status = 'INTERRUPTED');
    } finally {
      setState(() => _isGenerating = false);
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(
          _scrollCtrl.position.maxScrollExtent,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final sidebarBg = widget.isDark ? const Color(0xFF13161B) : const Color(0xFFF1EFEA);
    final borderCol = Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.08);

    return Scaffold(
      body: Row(
        children: [
          // ═══ SIDEBAR (Matches public/index.html) ═══
          Container(
            width: 280,
            decoration: BoxDecoration(
              color: sidebarBg,
              border: Border(right: BorderSide(color: borderCol)),
            ),
            child: Column(
              children: [
                // Sidebar Header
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
                        onPressed: () => setState(() => _showSettings = !_showSettings),
                      ),
                    ],
                  ),
                ),

                // Sidebar Tabs (Characters | Group Chats)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: _SidebarTabButton(
                          label: 'Characters',
                          active: _sidebarTab == 0,
                          accent: widget.accentColor,
                          onTap: () => setState(() => _sidebarTab = 0),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: _SidebarTabButton(
                          label: 'Group Chats',
                          active: _sidebarTab == 1,
                          accent: widget.accentColor,
                          onTap: () => setState(() => _sidebarTab = 1),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),

                // Search bar
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: TextField(
                    onChanged: (v) => setState(() => _searchQuery = v),
                    style: const TextStyle(fontSize: 13),
                    decoration: InputDecoration(
                      isDense: true,
                      prefixIcon: const Icon(Icons.search, size: 16),
                      hintText: _sidebarTab == 0 ? 'Search characters…' : 'Search groups…',
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                      contentPadding: const EdgeInsets.symmetric(vertical: 8),
                    ),
                  ),
                ),
                const SizedBox(height: 8),

                // Character List
                Expanded(
                  child: _sidebarTab == 0
                      ? ListView(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          children: _characters
                              .where((c) => c.name.toLowerCase().contains(_searchQuery.toLowerCase()))
                              .map((c) {
                            final selected = _selectedChar?.id == c.id && !_showSettings;
                            return ListTile(
                              dense: true,
                              selected: selected,
                              selectedTileColor: widget.accentColor.withValues(alpha: 0.14),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                              leading: CircleAvatar(
                                radius: 18,
                                backgroundImage: c.avatarBytes != null ? MemoryImage(c.avatarBytes!) : null,
                                child: c.avatarBytes == null ? Text(c.name.substring(0, 1).toUpperCase()) : null,
                              ),
                              title: Text(c.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5)),
                              subtitle: Text(c.personality, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5)),
                              onTap: () => setState(() {
                                _showSettings = false;
                                _selectCharacter(c);
                              }),
                            );
                          }).toList(),
                        )
                      : const Center(
                          child: Padding(
                            padding: EdgeInsets.all(16),
                            child: Text('Buat grup baru untuk obrolan multi-karakter.', textAlign: TextAlign.center, style: TextStyle(fontSize: 12.5)),
                          ),
                        ),
                ),
              ],
            ),
          ),

          // ═══ MAIN AREA (Chat or Settings) ═══
          Expanded(
            child: _showSettings ? _buildSettingsView() : _buildChatView(),
          ),
        ],
      ),
    );
  }

  Widget _buildChatView() {
    final char = _selectedChar;
    if (char == null) {
      return const Center(child: Text('Memuat karakter...'));
    }
    final msgs = _chatHistories[char.id] ?? [];

    return Column(
      children: [
        // Top Header
        Container(
          height: 56,
          padding: const EdgeInsets.symmetric(horizontal: 18),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.08))),
          ),
          child: Row(
            children: [
              CircleAvatar(
                radius: 16,
                backgroundImage: char.avatarBytes != null ? MemoryImage(char.avatarBytes!) : null,
                child: char.avatarBytes == null ? Text(char.name.substring(0, 1).toUpperCase()) : null,
              ),
              const SizedBox(width: 10),
              Text(char.name, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w600)),
              const Spacer(),
              if (_baseUrl.isEmpty)
                TextButton.icon(
                  onPressed: () => setState(() => _showSettings = true),
                  icon: const Icon(Icons.link_off, size: 16),
                  label: const Text('Hubungkan Kaggle', style: TextStyle(fontSize: 12.5)),
                )
              else
                Chip(
                  label: const Text('● Connected', style: TextStyle(fontSize: 11.5)),
                  backgroundColor: widget.accentColor.withValues(alpha: 0.16),
                ),
            ],
          ),
        ),

        // Messages List (Editorial Bubble Style 1:1)
        Expanded(
          child: ListView.builder(
            controller: _scrollCtrl,
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
            itemCount: msgs.length,
            itemBuilder: (context, idx) => _EditorialBubble(
              msg: msgs[idx],
              accent: widget.accentColor,
            ),
          ),
        ),

        // Input Bar
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _inputCtrl,
                  onSubmitted: (_) => _sendMessage(),
                  decoration: InputDecoration(
                    hintText: 'Tulis pesan untuk ${char.name}…',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              FilledButton.icon(
                onPressed: _isGenerating ? null : _sendMessage,
                icon: const Icon(Icons.send, size: 17),
                label: const Text('Send'),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSettingsView() {
    final tabs = ['Configuration', 'Sync (QR)', 'Appearance', 'Accessibility', '.AIPack', 'Notifications'];
    return Column(
      children: [
        Container(
          height: 56,
          padding: const EdgeInsets.symmetric(horizontal: 18),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.08))),
          ),
          child: Row(
            children: [
              IconButton(
                icon: const Icon(Icons.arrow_back),
                onPressed: () => setState(() => _showSettings = false),
              ),
              const SizedBox(width: 8),
              const Text('Settings', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
            ],
          ),
        ),
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 190,
                child: ListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: tabs.length,
                  itemBuilder: (context, i) => ListTile(
                    dense: true,
                    selected: _settingsTab == i,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    title: Text(tabs[i], style: const TextStyle(fontSize: 13.5)),
                    onTap: () => setState(() => _settingsTab = i),
                  ),
                ),
              ),
              const VerticalDivider(width: 1),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: _buildSettingsTabContent(),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSettingsTabContent() {
    switch (_settingsTab) {
      case 0:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Kaggle Remote & Tunnel', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
            const SizedBox(height: 12),
            TextFormField(
              initialValue: _baseUrl,
              onChanged: (v) => _baseUrl = v,
              decoration: const InputDecoration(labelText: 'Backend Base URL (trycloudflare.com)', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 12),
            TextFormField(
              initialValue: _apiKey,
              obscureText: true,
              onChanged: (v) => _apiKey = v,
              decoration: const InputDecoration(labelText: 'Gateway API Key', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 12),
            TextFormField(
              initialValue: _kaggleUser,
              onChanged: (v) => _kaggleUser = v,
              decoration: const InputDecoration(labelText: 'Kaggle Username', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 12),
            TextFormField(
              initialValue: _kaggleKey,
              obscureText: true,
              onChanged: (v) => _kaggleKey = v,
              decoration: const InputDecoration(labelText: 'Kaggle API Key', border: OutlineInputBorder()),
            ),
          ],
        );
      case 1:
        final qrData = jsonEncode({
          'url': 'http://192.168.1.15:48321/sync',
          'token': 'ephem_desktop_${DateTime.now().millisecondsSinceEpoch}',
          'deviceName': 'Windows-Desktop',
        });
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Sync via Network & QR', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            const Text('Scan QR Code ini dari aplikasi Android untuk sinkronisasi lokal.'),
            const SizedBox(height: 16),
            Container(
              color: Colors.white,
              padding: const EdgeInsets.all(16),
              child: QrImageView(data: qrData, size: 240),
            ),
          ],
        );
      case 2:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Appearance & 12 Languages', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: [
                ChoiceChip(
                  label: const Text('Obsidian Dark'),
                  selected: widget.isDark,
                  onSelected: (_) => widget.onThemeChanged(true, const Color(0xFF5E9E8B)),
                ),
                ChoiceChip(
                  label: const Text('Alabaster Light'),
                  selected: !widget.isDark,
                  onSelected: (_) => widget.onThemeChanged(false, const Color(0xFF2F6F5E)),
                ),
              ],
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              initialValue: _uiLang,
              decoration: const InputDecoration(labelText: 'UI Language (12 Languages)', border: OutlineInputBorder()),
              items: ['ID', 'EN', 'JP', 'KO', 'ZH', 'AR', 'DE', 'ES', 'FR', 'HI', 'PT', 'RU']
                  .map((l) => DropdownMenuItem(value: l, child: Text(l)))
                  .toList(),
              onChanged: (v) => setState(() => _uiLang = v ?? 'ID'),
            ),
          ],
        );
      case 3:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Accessibility', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
            const SizedBox(height: 12),
            SwitchListTile(
              title: const Text('Auto-Translate UI (Package)'),
              subtitle: const Text('Menerjemahkan UI otomatis dari package bahasa yang ada'),
              value: _autoTranslateUi,
              onChanged: (v) => setState(() => _autoTranslateUi = v),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _imageProvider,
              decoration: const InputDecoration(labelText: 'Avatar Image Provider (Default: Pinterest)', border: OutlineInputBorder()),
              items: const [
                DropdownMenuItem(value: 'pinterest', child: Text('Pinterest (Default)')),
                DropdownMenuItem(value: 'wikimedia', child: Text('Wikimedia Commons')),
              ],
              onChanged: (v) => setState(() => _imageProvider = v ?? 'pinterest'),
            ),
          ],
        );
      case 4:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Export / Import .AIPack', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
            const SizedBox(height: 12),
            TextFormField(
              initialValue: _aipackPassword,
              obscureText: true,
              onChanged: (v) => _aipackPassword = v,
              decoration: const InputDecoration(
                labelText: 'Sandi Enkripsi AES-256 (Opsional — Selalu Aktif)',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        );
      default:
        return const Card(
          child: Padding(
            padding: EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('CHANGELOG • v2.0.0', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                SizedBox(height: 4),
                Text('Desktop Flutter Standalone & Portable', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                SizedBox(height: 4),
                Text('Tampilan diselaraskan dengan versi web sebelumnya, dilengkapi karakter default dan editorial bubble typography.'),
              ],
            ),
          ),
        );
    }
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
  final Color accent;

  const _EditorialBubble({required this.msg, required this.accent});

  @override
  Widget build(BuildContext context) {
    final textPrimary = Theme.of(context).colorScheme.onSurface;
    final bg = msg.isUser ? accent.withValues(alpha: 0.16) : Theme.of(context).colorScheme.surface;
    final border = msg.isUser ? accent.withValues(alpha: 0.35) : textPrimary.withValues(alpha: 0.08);

    return Align(
      alignment: msg.isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 680),
        margin: const EdgeInsets.symmetric(vertical: 6),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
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
        child: RichText(
          text: _parseEditorialText(msg.activeText, textPrimary, msg.isUser),
        ),
      ),
    );
  }

  TextSpan _parseEditorialText(String input, Color textPrimary, bool isUser) {
    final baseStyle = TextStyle(
      fontFamily: isUser ? null : 'Georgia',
      fontSize: 16,
      height: isUser ? 1.58 : 1.62,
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
          style: TextStyle(fontStyle: FontStyle.italic, color: textPrimary.withValues(alpha: 0.58)),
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
