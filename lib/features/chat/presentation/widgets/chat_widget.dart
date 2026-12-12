import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../app/theme/app_theme.dart';
import '../../data/chat_bot.dart';

const _whatsappNumber = '8615736503627';

class _BotLine {
  _BotLine(this.text, {this.fromUser = false, this.escalate = false});
  final String text;
  final bool fromUser;
  final bool escalate;
}

/// Floating assistant: answers common questions instantly and lets the
/// customer write to the agency team, whose replies appear live.
class ChatWidget extends StatefulWidget {
  const ChatWidget({super.key, this.english = false});

  final bool english;

  @override
  State<ChatWidget> createState() => _ChatWidgetState();
}

enum _Mode { bot, form, team }

class _ChatWidgetState extends State<ChatWidget> with SingleTickerProviderStateMixin {
  final _input = TextEditingController();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _scroll = ScrollController();
  late final AnimationController _pulse =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 2200))..repeat();

  bool _open = false;
  _Mode _mode = _Mode.bot;
  String? _threadId;
  String _pendingQuestion = '';
  bool _sending = false;
  late final List<_BotLine> _lines = [
    _BotLine(_t('Bonjour ! Je suis l’assistant d’Auto Location Andalouss. Posez-moi une question ou choisissez un sujet.', 'Hello! I am the Auto Location Andalouss assistant. Ask me a question or pick a topic.')),
  ];

  String _t(String fr, String en) => widget.english ? en : fr;

  List<(String, String)> get _topics => [
        (_t('Prix', 'Prices'), _t('Quels sont les prix ?', 'What are the prices?')),
        (_t('Documents', 'Documents'), _t('Quels documents faut-il ?', 'Which documents do I need?')),
        (_t('Horaires', 'Hours'), _t('Quels sont les horaires et le retour ?', 'What are the hours and return time?')),
        (_t('Réserver', 'Book'), _t('Comment réserver ?', 'How do I book?')),
        (_t('Adresse', 'Address'), _t('Où est l’agence ?', 'Where is the agency?')),
      ];

  @override
  void dispose() {
    _pulse.dispose();
    _input.dispose();
    _name.dispose();
    _phone.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _scrollDown() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(_scroll.position.maxScrollExtent + 80, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
      }
    });
  }

  void _ask(String text) {
    final q = text.trim();
    if (q.isEmpty) return;
    final reply = answerQuestion(q, english: widget.english);
    setState(() {
      _lines.add(_BotLine(q, fromUser: true));
      _lines.add(_BotLine(reply.text, escalate: reply.escalate));
      _pendingQuestion = reply.escalate ? q : _pendingQuestion;
    });
    _input.clear();
    _scrollDown();
  }

  Future<void> _sendToTeam(String text) async {
    final message = text.trim();
    if (message.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      final db = FirebaseFirestore.instance;
      var id = _threadId;
      if (id == null) {
        final ref = await db.collection('chatThreads').add({
          'customerName': _name.text.trim(),
          'phone': _phone.text.trim(),
          'createdAt': FieldValue.serverTimestamp(),
          'lastMessageAt': FieldValue.serverTimestamp(),
          'lastFrom': 'customer',
          'lastText': message.length > 300 ? message.substring(0, 300) : message,
          'unreadAdmin': true,
          'status': 'open',
        });
        id = ref.id;
        _threadId = id;
      } else {
        await db.collection('chatThreads').doc(id).update({
          'lastMessageAt': FieldValue.serverTimestamp(),
          'lastFrom': 'customer',
          'lastText': message.length > 300 ? message.substring(0, 300) : message,
          'unreadAdmin': true,
          'status': 'open',
        });
      }
      await db.collection('chatThreads').doc(id).collection('messages').add({
        'from': 'customer',
        'text': message.length > 500 ? message.substring(0, 500) : message,
        'createdAt': FieldValue.serverTimestamp(),
      });
      _input.clear();
      if (mounted) setState(() => _mode = _Mode.team);
      _scrollDown();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(_t('Message non envoyé. Vérifiez votre connexion ou appelez-nous au 07 03 188 777.', 'Message not sent. Check your connection or call us on 07 03 188 777.')),
        ));
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _whatsapp() => launchUrl(Uri.parse('https://wa.me/$_whatsappNumber'), mode: LaunchMode.externalApplication);

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final panelWidth = size.width < 420 ? size.width - 24 : 380.0;
    final panelHeight = (size.height - 120).clamp(320.0, 560.0);
    return Positioned(
      right: 12,
      bottom: 12,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 260),
            switchInCurve: Curves.easeOutBack,
            transitionBuilder: (child, anim) => FadeTransition(
              opacity: anim,
              child: ScaleTransition(scale: Tween(begin: .88, end: 1.0).animate(anim), alignment: Alignment.bottomRight, child: child),
            ),
            child: _open
                ? Material(
                    key: const ValueKey('panel'),
                    elevation: 14,
                    borderRadius: BorderRadius.circular(22),
                    clipBehavior: Clip.antiAlias,
                    color: Colors.white,
                    child: SizedBox(width: panelWidth, height: panelHeight, child: _panel()),
                  )
                : const SizedBox.shrink(key: ValueKey('closed')),
          ),
          const SizedBox(height: 12),
          Row(mainAxisSize: MainAxisSize.min, children: [
            Tooltip(
              message: 'WhatsApp',
              child: Material(
                color: const Color(0xFF25D366),
                shape: const CircleBorder(),
                elevation: 6,
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: _whatsapp,
                  child: const Padding(padding: EdgeInsets.all(14), child: Icon(Icons.call_rounded, color: Colors.white, size: 24)),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Stack(alignment: Alignment.center, children: [
              if (!_open)
                AnimatedBuilder(
                  animation: _pulse,
                  builder: (_, __) => Container(
                    width: 56 + 26 * _pulse.value,
                    height: 56 + 26 * _pulse.value,
                    decoration: BoxDecoration(shape: BoxShape.circle, color: AppColors.forest.withValues(alpha: .28 * (1 - _pulse.value))),
                  ),
                ),
              Material(
                color: AppColors.forest,
                shape: const CircleBorder(),
                elevation: 8,
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: () => setState(() => _open = !_open),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 200),
                      child: Icon(_open ? Icons.close_rounded : Icons.chat_bubble_rounded, key: ValueKey(_open), color: Colors.white, size: 24),
                    ),
                  ),
                ),
              ),
            ]),
          ]),
        ],
      ),
    );
  }

  Widget _header() => Container(
        color: AppColors.forest,
        padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
        child: Row(children: [
          const CircleAvatar(radius: 18, backgroundColor: Color(0x33FFFFFF), child: Icon(Icons.support_agent_rounded, color: Colors.white)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(_mode == _Mode.team ? _t('Équipe Andalouss', 'Andalouss team') : _t('Assistant Andalouss', 'Andalouss assistant'),
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 14)),
              Text(_mode == _Mode.team ? _t('Nous vous répondons ici', 'We reply here') : _t('Réponses instantanées', 'Instant answers'),
                  style: const TextStyle(color: Colors.white70, fontSize: 11)),
            ]),
          ),
          IconButton(onPressed: () => setState(() => _open = false), icon: const Icon(Icons.keyboard_arrow_down_rounded, color: Colors.white)),
        ]),
      );

  Widget _panel() => Column(children: [
        _header(),
        Expanded(child: switch (_mode) { _Mode.bot => _botView(), _Mode.form => _formView(), _Mode.team => _teamView() }),
      ]);

  Widget _bubble(String text, {required bool mine, Widget? action}) => Align(
        alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 4),
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
          constraints: const BoxConstraints(maxWidth: 290),
          decoration: BoxDecoration(
            color: mine ? AppColors.forest : AppColors.canvas,
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(16),
              topRight: const Radius.circular(16),
              bottomLeft: Radius.circular(mine ? 16 : 4),
              bottomRight: Radius.circular(mine ? 4 : 16),
            ),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(text, style: TextStyle(color: mine ? Colors.white : AppColors.ink, fontSize: 13, height: 1.45)),
            if (action != null) ...[const SizedBox(height: 8), action],
          ]),
        ),
      );

  Widget _inputBar({required VoidCallback onSend, required String hint}) => Container(
        padding: const EdgeInsets.fromLTRB(12, 8, 8, 10),
        decoration: const BoxDecoration(border: Border(top: BorderSide(color: AppColors.border))),
        child: Row(children: [
          Expanded(
            child: TextField(
              controller: _input,
              onSubmitted: (_) => onSend(),
              textInputAction: TextInputAction.send,
              decoration: InputDecoration(hintText: hint, border: InputBorder.none, isDense: true),
            ),
          ),
          IconButton(
            onPressed: _sending ? null : onSend,
            icon: _sending
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.send_rounded, color: AppColors.forest),
          ),
        ]),
      );

  Widget _botView() => Column(children: [
        Expanded(
          child: ListView(
            controller: _scroll,
            padding: const EdgeInsets.all(14),
            children: [
              for (final line in _lines)
                _bubble(
                  line.text,
                  mine: line.fromUser,
                  action: line.escalate
                      ? FilledButton.tonalIcon(
                          onPressed: () => setState(() => _mode = _Mode.form),
                          icon: const Icon(Icons.forum_outlined, size: 16),
                          label: Text(_t('Écrire à l’équipe', 'Write to the team')),
                        )
                      : null,
                ),
              const SizedBox(height: 6),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final topic in _topics)
                  ActionChip(label: Text(topic.$1, style: const TextStyle(fontSize: 12)), onPressed: () => _ask(topic.$2)),
              ]),
            ],
          ),
        ),
        _inputBar(onSend: () => _ask(_input.text), hint: _t('Votre question…', 'Your question…')),
      ]);

  Widget _formView() => ListView(padding: const EdgeInsets.all(18), children: [
        Text(
          _t('Laissez-nous vos coordonnées : un membre de l’équipe vous répond ici, et peut aussi vous appeler.', 'Leave your details: a team member replies here and can also call you.'),
          style: const TextStyle(color: AppColors.muted, fontSize: 12.5, height: 1.5),
        ),
        const SizedBox(height: 14),
        TextField(controller: _name, decoration: InputDecoration(labelText: _t('Votre nom', 'Your name'), prefixIcon: const Icon(Icons.person_outline))),
        const SizedBox(height: 10),
        TextField(controller: _phone, keyboardType: TextInputType.phone, decoration: InputDecoration(labelText: _t('Téléphone / WhatsApp', 'Phone / WhatsApp'), prefixIcon: const Icon(Icons.phone_outlined))),
        const SizedBox(height: 10),
        TextField(
          controller: _input..text = _input.text.isEmpty ? _pendingQuestion : _input.text,
          maxLines: 3,
          decoration: InputDecoration(labelText: _t('Votre message', 'Your message')),
        ),
        const SizedBox(height: 14),
        FilledButton(
          onPressed: _sending
              ? null
              : () {
                  if (_name.text.trim().isEmpty || _phone.text.trim().length < 6 || _input.text.trim().isEmpty) {
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_t('Renseignez votre nom, téléphone et message.', 'Please fill in your name, phone and message.'))));
                    return;
                  }
                  _sendToTeam(_input.text);
                },
          child: Text(_sending ? _t('Envoi…', 'Sending…') : _t('Envoyer à l’équipe', 'Send to the team')),
        ),
        TextButton(onPressed: () => setState(() => _mode = _Mode.bot), child: Text(_t('Retour', 'Back'))),
      ]);

  Widget _teamView() {
    final id = _threadId;
    if (id == null) return const SizedBox.shrink();
    return Column(children: [
      Expanded(
        child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: FirebaseFirestore.instance.collection('chatThreads').doc(id).collection('messages').orderBy('createdAt').snapshots(),
          builder: (context, snap) {
            final docs = snap.data?.docs ?? const [];
            _scrollDown();
            return ListView(
              controller: _scroll,
              padding: const EdgeInsets.all(14),
              children: [
                _bubble(_t('Merci ! Votre message est transmis à l’équipe. Nous répondons ici dès que possible.', 'Thank you! Your message has reached the team. We will reply here as soon as possible.'), mine: false),
                for (final d in docs) _bubble('${d.data()['text']}', mine: d.data()['from'] == 'customer'),
              ],
            );
          },
        ),
      ),
      _inputBar(onSend: () => _sendToTeam(_input.text), hint: _t('Votre message…', 'Your message…')),
    ]);
  }
}
