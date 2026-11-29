import 'package:flutter/material.dart';

void main() {
  runApp(const AiChatDesktopApp());
}

class AiChatDesktopApp extends StatelessWidget {
  const AiChatDesktopApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'AI Character Chat',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark(useMaterial3: true).copyWith(
        scaffoldBackgroundColor: const Color(0xFF0E1013),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFF5E9E8B),
          surface: Color(0xFF171A1F),
        ),
      ),
      home: const DesktopShell(),
    );
  }
}

class DesktopShell extends StatefulWidget {
  const DesktopShell({super.key});

  @override
  State<DesktopShell> createState() => _DesktopShellState();
}

class _DesktopShellState extends State<DesktopShell> {
  int _selectedIndex = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Row(
        children: [
          NavigationRail(
            selectedIndex: _selectedIndex,
            onDestinationSelected: (idx) => setState(() => _selectedIndex = idx),
            labelType: NavigationRailLabelType.all,
            destinations: const [
              NavigationRailDestination(icon: Icon(Icons.chat_bubble_outline), label: Text('Chat')),
              NavigationRailDestination(icon: Icon(Icons.people_outline), label: Text('Karakter')),
              NavigationRailDestination(icon: Icon(Icons.qr_code_2), label: Text('Sync QR')),
              NavigationRailDestination(icon: Icon(Icons.settings_outlined), label: Text('Settings')),
            ],
          ),
          const VerticalDivider(width: 1),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'AI Character Chat — Windows Native (Flutter)',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Siap terhubung ke Kaggle Gateway (REST API + Recall), Network QR Sync, dan arsip .AIPack.',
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
