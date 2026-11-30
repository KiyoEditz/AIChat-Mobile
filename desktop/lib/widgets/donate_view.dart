import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../theme_tokens.dart';

/// Exact port of AI Chat/public/donate.html (Support & Donations page).
class DonateView extends StatelessWidget {
  final AiThemeTokens tokens;
  final VoidCallback onBack;

  const DonateView({super.key, required this.tokens, required this.onBack});

  @override
  Widget build(BuildContext context) {
    final t = tokens;
    return Scaffold(
      backgroundColor: t.bgPrimary,
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 960),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Topbar
                Row(
                  children: [
                    InkWell(
                      onTap: onBack,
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
                    Text(
                      'Support & Donations',
                      style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700, color: t.textPrimary),
                    ),
                  ],
                ),
                const SizedBox(height: 28),

                // Hero
                Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: t.bgSecondary,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: t.borderColor),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                        decoration: BoxDecoration(
                          color: t.accentGlow,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          'SUPPORT THE CREATOR',
                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: t.accentPrimary),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'Dukung Pengembangan AI Chat',
                        style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: t.textPrimary),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Aplikasi ini dibuat dan dikembangkan secara independen serta dapat digunakan secara gratis. Dukunganmu sangat berarti untuk membantu riset notebook Kaggle serta pengembangan fitur-fitur baru selanjutnya.',
                        style: TextStyle(fontSize: 14, height: 1.55, color: t.textSecondary),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),

                // Cards Grid
                Wrap(
                  spacing: 16,
                  runSpacing: 16,
                  children: [
                    _donateCard(
                      context,
                      t,
                      badge: 'Indonesia',
                      title: 'Saweria',
                      handle: '@KiyoEditz',
                      desc: 'Dukungan pembayaran lokal Indonesia via QRIS, GoPay, OVO, Dana, LinkAja, ShopeePay, dan transfer bank.',
                      url: 'https://saweria.co/KiyoEditz',
                    ),
                    _donateCard(
                      context,
                      t,
                      badge: 'Global',
                      title: 'Ko-fi',
                      handle: '@kiyoeditz',
                      desc: 'Support the project globally via PayPal, Credit Card, or Debit Card. Buy a coffee or tip any custom amount.',
                      url: 'https://ko-fi.com/kiyoeditz',
                    ),
                    _donateCard(
                      context,
                      t,
                      badge: 'Under Review',
                      title: 'GitHub Sponsors',
                      handle: 'KiyoEditz',
                      desc: 'Program sponsor resmi dari GitHub. Saat ini akun sponsor masih dalam tahap peninjauan (review).',
                      url: null,
                    ),
                  ],
                ),
                const SizedBox(height: 20),

                // FAQ
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: t.bgSecondary,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: t.borderColor),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Informasi & FAQ', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: t.textPrimary)),
                      const SizedBox(height: 10),
                      _faqBullet(t, 'Apakah donasi wajib?', 'Tidak. Aplikasi AI Character Chat 100% gratis dan open-source (CC BY-NC 4.0).'),
                      _faqBullet(t, 'Untuk apa donasi digunakan?', 'Mendukung riset notebook LLM, pengujian GPU, pemeliharaan repository, dan fitur baru.'),
                      _faqBullet(t, 'Ada kendala atau masukan?', 'Silakan buat issue di repository GitHub proyek ini.'),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                Align(
                  alignment: Alignment.centerLeft,
                  child: FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: t.accentPrimary, foregroundColor: t.textOnAccent),
                    onPressed: onBack,
                    child: const Text('← Kembali ke Aplikasi Chat'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _donateCard(
    BuildContext context,
    AiThemeTokens t, {
    required String badge,
    required String title,
    required String handle,
    required String desc,
    required String? url,
  }) {
    return Container(
      width: 300,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: t.bgSecondary,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: t.borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(color: t.bgTertiary, borderRadius: BorderRadius.circular(6)),
            child: Text(badge, style: TextStyle(fontSize: 11, color: t.textSecondary)),
          ),
          const SizedBox(height: 10),
          Text(title, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: t.textPrimary)),
          Text(handle, style: TextStyle(fontSize: 12.5, color: t.accentPrimary)),
          const SizedBox(height: 8),
          Text(desc, style: TextStyle(fontSize: 13, height: 1.45, color: t.textSecondary)),
          const SizedBox(height: 14),
          if (url != null)
            OutlinedButton.icon(
              onPressed: () {
                Clipboard.setData(ClipboardData(text: url));
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Link disalin: $url')),
                );
              },
              icon: const Icon(Icons.copy, size: 14),
              label: const Text('Salin Link'),
            )
          else
            OutlinedButton(onPressed: null, child: const Text('Segera Hadir')),
        ],
      ),
    );
  }

  Widget _faqBullet(AiThemeTokens t, String q, String a) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: RichText(
        text: TextSpan(
          style: TextStyle(fontSize: 13, height: 1.5, color: t.textSecondary),
          children: [
            TextSpan(text: '• $q ', style: TextStyle(fontWeight: FontWeight.w600, color: t.textPrimary)),
            TextSpan(text: a),
          ],
        ),
      ),
    );
  }
}
