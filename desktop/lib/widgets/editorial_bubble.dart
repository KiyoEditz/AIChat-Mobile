import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../theme_tokens.dart';

class RoundedSquareAvatar extends StatelessWidget {
  final Uint8List? bytes;
  final String fallbackLabel;
  final double size;
  final double radius;
  final AiThemeTokens tokens;
  final bool active;
  final IconData? icon;

  const RoundedSquareAvatar({
    super.key,
    this.bytes,
    required this.fallbackLabel,
    required this.size,
    this.radius = 6,
    required this.tokens,
    this.active = false,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: tokens.bgElevated,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: active ? tokens.borderAccent : tokens.borderColor,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      alignment: Alignment.center,
      child: bytes != null
          ? Image.memory(bytes!, width: size, height: size, fit: BoxFit.cover)
          : icon != null
              ? Icon(icon, size: size * 0.52, color: active ? tokens.accentPrimary : tokens.textSecondary)
              : Text(
                  fallbackLabel.isNotEmpty ? fallbackLabel.substring(0, 1).toUpperCase() : '?',
                  style: TextStyle(
                    fontSize: size * 0.42,
                    fontWeight: FontWeight.w600,
                    color: active ? tokens.accentPrimary : tokens.textSecondary,
                  ),
                ),
    );
  }
}

/// Exact port of .message, .message-bubble, .alternate-nav, .message-meta & inline edit from styles.css.
class EditorialMessageRow extends StatefulWidget {
  final String text;
  final bool isUser;
  final int alternateIndex;
  final int alternateCount;
  final String status; // DONE | STREAMING | INTERRUPTED
  final String? speakerName;
  final Uint8List? avatarBytes;
  final String avatarFallback;
  final String timeLabel;
  final double fontSize;
  final AiThemeTokens tokens;
  final bool showActions;
  final VoidCallback? onPrevAlt;
  final VoidCallback? onNextAlt;
  final VoidCallback? onRegenerate;
  final VoidCallback? onRecall;
  final ValueChanged<String>? onSaveEdit;
  final VoidCallback? onDelete;

  const EditorialMessageRow({
    super.key,
    required this.text,
    required this.isUser,
    required this.alternateIndex,
    required this.alternateCount,
    required this.status,
    this.speakerName,
    this.avatarBytes,
    required this.avatarFallback,
    required this.timeLabel,
    required this.fontSize,
    required this.tokens,
    this.showActions = true,
    this.onPrevAlt,
    this.onNextAlt,
    this.onRegenerate,
    this.onRecall,
    this.onSaveEdit,
    this.onDelete,
  });

  @override
  State<EditorialMessageRow> createState() => _EditorialMessageRowState();
}

class _EditorialMessageRowState extends State<EditorialMessageRow> {
  bool _isEditing = false;
  late TextEditingController _editCtrl;

  @override
  void initState() {
    super.initState();
    _editCtrl = TextEditingController(text: widget.text);
  }

  @override
  void didUpdateWidget(covariant EditorialMessageRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_isEditing && oldWidget.text != widget.text) {
      _editCtrl.text = widget.text;
    }
  }

  @override
  void dispose() {
    _editCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.tokens;
    final avatar = Padding(
      padding: const EdgeInsets.only(top: 2),
      child: RoundedSquareAvatar(
        bytes: widget.avatarBytes,
        fallbackLabel: widget.avatarFallback,
        size: 30,
        radius: 6,
        tokens: t,
        active: !widget.isUser,
      ),
    );

    final contentColumn = Flexible(
      child: Column(
        crossAxisAlignment:
            widget.isUser ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          if (!widget.isUser &&
              widget.speakerName != null &&
              widget.speakerName!.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 4, left: 2),
              child: Text(
                widget.speakerName!,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: t.accentPrimary,
                ),
              ),
            ),
          if (_isEditing)
            _buildInlineEditor(t)
          else
            ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: widget.isUser ? 560 : 660,
              ),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  color: widget.isUser ? t.bubbleUser : t.bubbleAssistant,
                  borderRadius: widget.isUser
                      ? const BorderRadius.only(
                          topLeft: Radius.circular(8),
                          topRight: Radius.circular(8),
                          bottomLeft: Radius.circular(8),
                          bottomRight: Radius.circular(4),
                        )
                      : const BorderRadius.only(
                          topLeft: Radius.circular(3),
                          topRight: Radius.circular(8),
                          bottomLeft: Radius.circular(3),
                          bottomRight: Radius.circular(8),
                        ),
                  border: widget.isUser
                      ? Border.all(color: t.bubbleUserBorder)
                      : Border(
                          left: BorderSide(color: t.accentPrimary, width: 2),
                          top: BorderSide(color: t.borderSubtle),
                          right: BorderSide(color: t.borderSubtle),
                          bottom: BorderSide(color: t.borderSubtle),
                        ),
                ),
                child: _buildFormattedContent(widget.text, t),
              ),
            ),

          if (widget.status == 'INTERRUPTED')
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Koneksi terputus • ',
                    style: TextStyle(fontSize: 11.5, color: t.warning),
                  ),
                  if (widget.onRecall != null)
                    InkWell(
                      onTap: widget.onRecall,
                      child: Text(
                        'Recall dari Kaggle',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: t.accentPrimary,
                        ),
                      ),
                    ),
                ],
              ),
            ),

          if (widget.showActions && !_isEditing) ...[
            if (!widget.isUser && widget.alternateCount > 1)
              Container(
                margin: const EdgeInsets.only(top: 6),
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: t.bgSecondary,
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: t.borderColor),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _miniBtn('‹', widget.onPrevAlt, t),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: Text(
                        '${widget.alternateIndex + 1} / ${widget.alternateCount}',
                        style: TextStyle(
                          fontFamily: 'Consolas',
                          fontSize: 11.5,
                          color: t.textSecondary,
                        ),
                      ),
                    ),
                    _miniBtn('›', widget.onNextAlt, t),
                  ],
                ),
              ),
            Padding(
              padding: const EdgeInsets.only(top: 5),
              child: Wrap(
                spacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                alignment: widget.isUser ? WrapAlignment.end : WrapAlignment.start,
                children: [
                  Text(
                    widget.timeLabel,
                    style: TextStyle(
                      fontFamily: 'Consolas',
                      fontSize: 11,
                      color: t.textMuted,
                    ),
                  ),
                  if (!widget.isUser && widget.onRegenerate != null)
                    _actionChip(Icons.refresh, 'Regenerate', widget.onRegenerate!, t),
                  if (widget.onSaveEdit != null)
                    _actionChip(Icons.edit_outlined, 'Edit', () {
                      setState(() {
                        _editCtrl.text = widget.text;
                        _isEditing = true;
                      });
                    }, t),
                  if (widget.onDelete != null)
                    _actionChip(Icons.delete_outline, 'Delete', widget.onDelete!, t, isDanger: true),
                ],
              ),
            ),
          ],
        ],
      ),
    );

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 780),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment:
                widget.isUser ? MainAxisAlignment.end : MainAxisAlignment.start,
            children: widget.isUser
                ? [contentColumn, const SizedBox(width: 12), avatar]
                : [avatar, const SizedBox(width: 12), contentColumn],
          ),
        ),
      ),
    );
  }

  Widget _buildInlineEditor(AiThemeTokens t) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          TextField(
            controller: _editCtrl,
            minLines: 4,
            maxLines: 12,
            style: TextStyle(fontSize: 14.5, color: t.textPrimary, height: 1.55),
            decoration: InputDecoration(
              filled: true,
              fillColor: t.bgSecondary,
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: BorderSide(color: t.accentPrimary),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: BorderSide(color: t.accentPrimary, width: 1.5),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              OutlinedButton(
                onPressed: () => setState(() => _isEditing = false),
                child: const Text('Cancel'),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: () {
                  widget.onSaveEdit?.call(_editCtrl.text);
                  setState(() => _isEditing = false);
                },
                child: const Text('Save'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildFormattedContent(String raw, AiThemeTokens t) {
    final codeBlockRegex = RegExp(r'```(\w*)\n([\s\S]*?)```');
    final widgets = <Widget>[];
    int last = 0;

    for (final m in codeBlockRegex.allMatches(raw)) {
      if (m.start > last) {
        final chunk = raw.substring(last, m.start).trim();
        if (chunk.isNotEmpty) {
          widgets.add(_buildParagraphs(chunk, t));
        }
      }
      final lang = (m.group(1) ?? '').isEmpty ? 'code' : m.group(1)!;
      final code = (m.group(2) ?? '').trimRight();
      widgets.add(_buildCodeBlock(lang, code, t));
      last = m.end;
    }

    if (last < raw.length) {
      final tail = raw.substring(last).trim();
      if (tail.isNotEmpty) {
        widgets.add(_buildParagraphs(tail, t));
      }
    }

    if (widgets.isEmpty) {
      return _buildParagraphs(raw, t);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: widgets,
    );
  }

  Widget _buildCodeBlock(String lang, String code, AiThemeTokens t) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        color: t.bgPrimary,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: t.borderColor),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            decoration: BoxDecoration(
              color: t.bgSecondary,
              border: Border(bottom: BorderSide(color: t.borderColor)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  lang,
                  style: TextStyle(fontFamily: 'Consolas', fontSize: 11.5, color: t.textMuted),
                ),
                InkWell(
                  onTap: () => Clipboard.setData(ClipboardData(text: code)),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: t.borderColor),
                    ),
                    child: Text('Copy', style: TextStyle(fontSize: 11, color: t.textSecondary)),
                  ),
                ),
              ],
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.all(12),
            child: SelectableText(
              code,
              style: TextStyle(
                fontFamily: 'Consolas',
                fontSize: 13.5,
                height: 1.5,
                color: t.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildParagraphs(String text, AiThemeTokens t) {
    final paras = text.split(RegExp(r'\n{2,}'));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (int i = 0; i < paras.length; i++)
          Padding(
            padding: EdgeInsets.only(top: i == 0 ? 0 : widget.fontSize * 0.6),
            child: SelectableText.rich(_parseInline(paras[i], t)),
          ),
      ],
    );
  }

  TextSpan _parseInline(String input, AiThemeTokens t) {
    final baseStyle = TextStyle(
      fontFamily: widget.isUser ? 'Segoe UI' : 'Georgia',
      fontSize: widget.fontSize,
      height: widget.isUser ? 1.58 : 1.62,
      letterSpacing: widget.isUser ? 0 : 0.05,
      color: t.textPrimary,
    );
    final actionColor = widget.isUser ? t.actionUser : t.actionAssistant;
    final spans = <InlineSpan>[];
    final regex = RegExp(r'(`[^`]+`|\*\*[^*]+\*\*|\*[^*]+\*)');
    int last = 0;
    for (final m in regex.allMatches(input)) {
      if (m.start > last) spans.add(TextSpan(text: input.substring(last, m.start)));
      final tok = m.group(0)!;
      if (tok.startsWith('`')) {
        spans.add(TextSpan(
          text: tok.substring(1, tok.length - 1),
          style: TextStyle(
            fontFamily: 'Consolas',
            fontSize: widget.fontSize * 0.85,
            backgroundColor: t.bgTertiary,
          ),
        ));
      } else if (tok.startsWith('**')) {
        spans.add(TextSpan(
          text: tok.substring(2, tok.length - 2),
          style: TextStyle(fontWeight: FontWeight.w600, color: t.textPrimary),
        ));
      } else if (tok.startsWith('*')) {
        spans.add(TextSpan(
          text: tok.substring(1, tok.length - 1),
          style: TextStyle(fontStyle: FontStyle.italic, color: actionColor),
        ));
      }
      last = m.end;
    }
    if (last < input.length) spans.add(TextSpan(text: input.substring(last)));
    return TextSpan(style: baseStyle, children: spans);
  }

  Widget _miniBtn(String label, VoidCallback? onTap, AiThemeTokens t) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(3),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            color: onTap != null ? t.textSecondary : t.textMuted.withValues(alpha: 0.4),
          ),
        ),
      ),
    );
  }

  Widget _actionChip(
    IconData icon,
    String label,
    VoidCallback onTap,
    AiThemeTokens t, {
    bool isDanger = false,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(4),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 12.5, color: isDanger ? t.danger : t.textMuted),
            const SizedBox(width: 3),
            Text(
              label,
              style: TextStyle(fontSize: 11.5, color: isDanger ? t.danger : t.textMuted),
            ),
          ],
        ),
      ),
    );
  }
}
