import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import '../services/shelf.dart';
import '../widgets/actions.dart';
import 'video.dart';

class ChatScreen extends StatefulWidget {
  final String id, title;
  final Map<String, String>? names;
  const ChatScreen({super.key, required this.id, required this.title, this.names});
  @override
  State<ChatScreen> createState() => _ChatState();
}

class _ChatState extends State<ChatScreen> {
  final input = TextEditingController();
  late final thread = db.collection('threads').doc(widget.id);
  late final messages = thread
      .collection('messages')
      .orderBy('at', descending: true)
      .limit(150)
      .snapshots();
  late final invites = thread
      .collection('calls')
      .orderBy('at', descending: true)
      .limit(1)
      .snapshots();
  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  void call(DocumentReference<Map<String, dynamic>> doc, bool outgoing) {
    openPage(context, VideoScreen(doc: doc, outgoing: outgoing));
  }

  Future<void> send() async {
    final message = input.text.trim();
    if (message.isEmpty) return;
    input.clear();
    try {
      await thread.collection('messages').add({
        'sender': uid,
        'body': message,
        'at': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      if (mounted) {
        if (input.text.isEmpty) input.text = message;
        notice(context, e);
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.title),
      actions: [
        if (widget.names == null)
          IconButton(
            tooltip: 'Start video call',
            onPressed: () => call(thread.collection('calls').doc(), true),
            icon: const Icon(Icons.videocam_outlined),
          ),
      ],
    ),
    body: SafeArea(
      child: Column(
        children: [
          if (widget.names == null)
            StreamBuilder(
              stream: invites,
              builder: (c, s) {
                final docs = s.data?.docs;
                if (docs == null || docs.isEmpty) return const SizedBox.shrink();
                final d = docs.first;
                if (d['caller'] == uid || d['state'] != 'ringing')
                  return const SizedBox.shrink();
                return ListTile(
                  title: const Text('Incoming video call'),
                  trailing: FilledButton(
                    onPressed: () => call(d.reference, false),
                    child: const Text('Join'),
                  ),
                );
              },
            ),
          Expanded(
            child: StreamBuilder(
              stream: messages,
              builder: (c, s) {
                if (s.hasError) return Center(child: Text(s.error.toString()));
                if (!s.hasData) return const Center(child: CircularProgressIndicator());
                if (s.data!.docs.isEmpty)
                  return const Center(child: Text('Ask about the book or arrange a handoff.'));
                return ListView.builder(
                  reverse: true,
                  itemCount: s.data!.docs.length,
                  itemBuilder: (c, i) {
                    final d = s.data!.docs[i];
                    final mine = d['sender'] == uid;
                    return Align(
                      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
                      child: Card(
                        color: mine ? Theme.of(c).colorScheme.primaryContainer : null,
                        margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Text(
                            widget.names != null && !mine
                                ? "${widget.names?[d['sender']] ?? 'Reader'}\n${d['body']}"
                                : d['body'],
                          ),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: input,
                    maxLength: 2000,
                    onSubmitted: (_) => send(),
                    decoration: const InputDecoration(labelText: 'Message', counterText: ''),
                  ),
                ),
                IconButton(
                  onPressed: send,
                  tooltip: 'Send message',
                  icon: const Icon(Icons.send),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
