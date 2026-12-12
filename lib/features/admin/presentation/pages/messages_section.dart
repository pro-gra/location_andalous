import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../../../app/theme/app_theme.dart';
import 'admin_error_box.dart';

/// Number of customer chats waiting for an answer (for the menu badge).
Stream<int> unreadChatCount() => FirebaseFirestore.instance
    .collection('chatThreads')
    .where('unreadAdmin', isEqualTo: true)
    .snapshots()
    .map((s) => s.docs.length);

/// Inbox for the website chat: read customer questions and answer them.
class MessagesSection extends StatefulWidget {
  const MessagesSection({super.key});

  @override
  State<MessagesSection> createState() => _MessagesSectionState();
}

class _MessagesSectionState extends State<MessagesSection> {
  final _reply = TextEditingController();
  final _scroll = ScrollController();
  String? _selected;
  bool _sending = false;

  @override
  void dispose() {
    _reply.dispose();
    _scroll.dispose();
    super.dispose();
  }

  CollectionReference<Map<String, dynamic>> get _threads => FirebaseFirestore.instance.collection('chatThreads');

  String _time(Object? ts) {
    if (ts is! Timestamp) return '';
    final d = ts.toDate();
    final now = DateTime.now();
    final hm = '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
    if (d.year == now.year && d.month == now.month && d.day == now.day) return hm;
    return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')} $hm';
  }

  Future<void> _open(String id) async {
    setState(() => _selected = id);
    try {
      await _threads.doc(id).update({'unreadAdmin': false});
    } catch (_) {}
  }

  Future<void> _send() async {
    final id = _selected;
    final text = _reply.text.trim();
    if (id == null || text.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      await _threads.doc(id).collection('messages').add({'from': 'team', 'text': text, 'createdAt': FieldValue.serverTimestamp()});
      await _threads.doc(id).update({'lastMessageAt': FieldValue.serverTimestamp(), 'lastFrom': 'team', 'lastText': text, 'unreadAdmin': false});
      _reply.clear();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Envoi impossible : $e')));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _toggleStatus(String id, bool closed) =>
      _threads.doc(id).update({'status': closed ? 'open' : 'closed'});

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('Messages', style: TextStyle(color: AppColors.ink, fontSize: 25, fontWeight: FontWeight.w900, letterSpacing: -.6)),
      const SizedBox(height: 6),
      const Text('Les questions envoyées depuis le chat du site. Votre réponse apparaît en direct chez le client ; vous pouvez aussi l’appeler au numéro indiqué.',
          style: TextStyle(color: AppColors.muted, fontSize: 12, height: 1.5)),
      const SizedBox(height: 16),
      StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: _threads.orderBy('lastMessageAt', descending: true).limit(100).snapshots(),
        builder: (context, snap) {
          if (snap.hasError) return AdminErrorBox(error: snap.error, onRetry: () => setState(() {}), title: 'Messages indisponibles');
          if (!snap.hasData) return const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()));
          final docs = snap.data!.docs;
          if (docs.isEmpty) {
            return Container(
              width: double.infinity,
              padding: const EdgeInsets.all(30),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: AppColors.border)),
              child: const Text('Aucun message pour le moment. Quand un client écrit à l’équipe depuis le site, sa conversation apparaît ici.', style: TextStyle(color: AppColors.muted)),
            );
          }
          return LayoutBuilder(builder: (context, c) {
            final wide = c.maxWidth > 820;
            final list = _list(docs);
            final conv = _selected == null ? _placeholder() : _conversation(_selected!, docs);
            if (wide) {
              return SizedBox(
                height: 560,
                child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  SizedBox(width: 330, child: list),
                  const SizedBox(width: 14),
                  Expanded(child: conv),
                ]),
              );
            }
            return SizedBox(height: 560, child: _selected == null ? list : conv);
          });
        },
      ),
    ]);
  }

  Widget _placeholder() => Container(
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: AppColors.border)),
        child: const Center(child: Text('Choisissez une conversation', style: TextStyle(color: AppColors.muted))),
      );

  Widget _list(List<QueryDocumentSnapshot<Map<String, dynamic>>> docs) => Container(
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: AppColors.border)),
        child: ListView.separated(
          itemCount: docs.length,
          separatorBuilder: (_, __) => const Divider(height: 1),
          itemBuilder: (context, i) {
            final d = docs[i].data();
            final unread = d['unreadAdmin'] == true;
            final closed = d['status'] == 'closed';
            return ListTile(
              selected: docs[i].id == _selected,
              selectedTileColor: AppColors.paleGreen,
              onTap: () => _open(docs[i].id),
              leading: CircleAvatar(
                backgroundColor: unread ? AppColors.gold : AppColors.paleGreen,
                child: Icon(Icons.person_outline, color: unread ? Colors.white : AppColors.green),
              ),
              title: Text('${d['customerName']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: unread ? FontWeight.w900 : FontWeight.w600, fontSize: 13)),
              subtitle: Text('${d['lastFrom'] == 'team' ? 'Vous : ' : ''}${d['lastText']}', maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5)),
              trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text(_time(d['lastMessageAt']), style: const TextStyle(fontSize: 10, color: AppColors.muted)),
                if (unread) const Padding(padding: EdgeInsets.only(top: 4), child: Icon(Icons.circle, size: 10, color: AppColors.gold)),
                if (closed) const Padding(padding: EdgeInsets.only(top: 4), child: Text('Clos', style: TextStyle(fontSize: 10, color: AppColors.muted))),
              ]),
            );
          },
        ),
      );

  Widget _conversation(String id, List<QueryDocumentSnapshot<Map<String, dynamic>>> docs) {
    final thread = docs.where((d) => d.id == id).firstOrNull;
    if (thread == null) return _placeholder();
    final t = thread.data();
    final closed = t['status'] == 'closed';
    return Container(
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: AppColors.border)),
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
          child: Row(children: [
            if (MediaQuery.sizeOf(context).width <= 1100)
              IconButton(onPressed: () => setState(() => _selected = null), icon: const Icon(Icons.arrow_back_rounded)),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${t['customerName']}', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14)),
                SelectableText('Tél. ${t['phone']}', style: const TextStyle(color: AppColors.muted, fontSize: 12)),
              ]),
            ),
            TextButton(onPressed: () => _toggleStatus(id, closed), child: Text(closed ? 'Rouvrir' : 'Marquer comme traité')),
          ]),
        ),
        const Divider(height: 1),
        Expanded(
          child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: _threads.doc(id).collection('messages').orderBy('createdAt').snapshots(),
            builder: (context, snap) {
              final msgs = snap.data?.docs ?? const [];
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
              });
              return ListView(
                controller: _scroll,
                padding: const EdgeInsets.all(16),
                children: [
                  for (final m in msgs)
                    Align(
                      alignment: m.data()['from'] == 'team' ? Alignment.centerRight : Alignment.centerLeft,
                      child: Container(
                        margin: const EdgeInsets.symmetric(vertical: 4),
                        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
                        constraints: const BoxConstraints(maxWidth: 420),
                        decoration: BoxDecoration(
                          color: m.data()['from'] == 'team' ? AppColors.forest : AppColors.canvas,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          SelectableText('${m.data()['text']}', style: TextStyle(color: m.data()['from'] == 'team' ? Colors.white : AppColors.ink, fontSize: 13, height: 1.4)),
                          const SizedBox(height: 3),
                          Text(_time(m.data()['createdAt']), style: TextStyle(fontSize: 9.5, color: m.data()['from'] == 'team' ? Colors.white60 : AppColors.muted)),
                        ]),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
        const Divider(height: 1),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 6, 6, 8),
          child: Row(children: [
            Expanded(
              child: TextField(
                controller: _reply,
                onSubmitted: (_) => _send(),
                minLines: 1,
                maxLines: 3,
                decoration: const InputDecoration(hintText: 'Votre réponse…', border: InputBorder.none),
              ),
            ),
            IconButton(
              onPressed: _sending ? null : _send,
              icon: _sending ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.send_rounded, color: AppColors.forest),
            ),
          ]),
        ),
      ]),
    );
  }
}
