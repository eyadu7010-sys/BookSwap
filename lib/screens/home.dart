import 'settings.dart';
import '../widgets/update_button.dart';
import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/book.dart';
import '../services/shelf.dart';
import '../widgets/actions.dart';
import 'catalog.dart';
import 'chat.dart';
import 'compose.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});
  @override
  ConsumerState<HomeScreen> createState() => _HomeState();
}

class _HomeState extends ConsumerState<HomeScreen> {
  int tab = 0;
  String availability = 'All';
  StreamSubscription<String>? tokens;
  @override
  void initState() {
    super.initState();
    if (const String.fromEnvironment('FIREBASE_EMULATOR_HOST').isNotEmpty) {
      return;
    }
    final user = uid;
    syncReaderName().catchError((Object _) {});
    registerPush(user).catchError((Object e) {
      if (mounted) notice(context, 'Push notifications unavailable.');
    });
    tokens = FirebaseMessaging.instance.onTokenRefresh.listen((t) {
      if (FirebaseAuth.instance.currentUser?.uid == user)
        saveToken(user, t).catchError((Object _) {});
    });
  }

  @override
  void dispose() {
    tokens?.cancel();
    super.dispose();
  }

  Future<void> contact(String peer, String name) async {
    final id = await threadFor(peer);
    if (mounted) await openPage(context, ChatScreen(id: id, title: name));
  }

  Future<void> detail(Listing l) async {
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (c) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(l.title, style: Theme.of(c).textTheme.headlineSmall),
              Text('${l.condition} · ${l.name}'),
              const SizedBox(height: 8),
              Text('Wanted in return: ${l.wantedTitle}'),
              if (l.photo.isNotEmpty)
                FutureBuilder(
                  future: FirebaseStorage.instance.ref(l.photo).getData(6 * 1024 * 1024),
                  builder: (c, s) => s.hasData
                      ? Image.memory(s.data!, height: 160)
                      : Text(s.hasError ? 'Photo unavailable.' : 'Loading photo…'),
                ),
              const SizedBox(height: 16),
              if (l.owner != uid) ...[
                if (l.status == 'open' || l.reservedBy == uid)
                  FilledButton(
                    onPressed: () => attempt(c, () async {
                      await reserve(l, l.status == 'reserved');
                      if (c.mounted) Navigator.pop(c);
                    }),
                    child: Text(l.status == 'open' ? 'Reserve copy' : 'Cancel my reservation'),
                  ),
                OutlinedButton(
                  onPressed: () {
                    Navigator.pop(c);
                    attempt(context, () => contact(l.owner, l.name));
                  },
                  child: const Text('Message owner'),
                ),
              ] else if (l.status == 'open')
                OutlinedButton(
                  onPressed: () => attempt(c, () async {
                    await db.collection('listings').doc(l.id).delete();
                    if (c.mounted) Navigator.pop(c);
                  }),
                  child: const Text('Remove listing'),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget circles(List<Listing> items) {
    final matches = cyclesFor(uid, items);
    return ListView(
      children: [
        const PageHeading('Swap circles', 'Three readers. Each receives a book they want.'),
        if (matches.isEmpty)
          const ListTile(
            title: Text('No circle yet'),
            subtitle: Text('List a copy and a wanted title to find matches.'),
          ),
        for (final cycle in matches)
          Card(
            margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Column(
              children: [
                for (final (i, l) in cycle.indexed)
                  ListTile(
                    title: Text(l.title),
                    subtitle: Text('${l.name} gives to ${cycle[(i + 2) % 3].name}'),
                  ),
                TextButton(
                  onPressed: () => attempt(context, () async {
                    final id = await circleThread(cycle);
                    if (mounted)
                      await openPage(
                        context,
                        ChatScreen(
                          id: id,
                          title: 'Swap circle',
                          names: {for (final l in cycle) l.owner: l.name},
                        ),
                      );
                  }),
                  child: const Text('Discuss exchange'),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget campusShelf(List<Listing> items) {
    final filter = availability.toLowerCase();
    final visible = filter == 'all' ? items : items.where((l) => l.status == filter);
    return ListView(
      padding: const EdgeInsets.only(bottom: 88),
      children: [
        const PageHeading('Campus shelf', 'Find your next read. Offer a book in return.'),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          children: [
            for (final f in ['All', 'Open', 'Reserved'])
              ChoiceChip(
                label: Text(f),
                selected: availability == f,
                onSelected: (_) => setState(() => availability = f),
              ),
          ],
        ),
        if (items.isEmpty)
          const ListTile(
            title: Text('The shelf is empty'),
            subtitle: Text('List the first campus copy.'),
          )
        else if (visible.isEmpty)
          ListTile(title: Text('No $filter copies')),
        for (final l in visible)
          Card(
            margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: ListTile(
              contentPadding: const EdgeInsets.all(12),
              leading: const Icon(Icons.auto_stories_outlined),
              title: Text(l.title),
              subtitle: Text(
                'Wants ${l.wantedTitle}\n${l.name} · ${l.condition} · ${l.status}',
              ),
              onTap: () => detail(l),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final shelf = ref.watch(listingsProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'ShelfCircle',
          style: TextStyle(fontFamily: 'serif', fontWeight: FontWeight.bold),
        ),
        actions: [
          const UpdateButton(compact: true),
          IconButton(
            tooltip: 'Settings',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => openPage(context, const SettingsScreen()),
          ),
          IconButton(
            tooltip: 'Book catalog',
            onPressed: () => openPage(context, const CatalogScreen()),
            icon: const Icon(Icons.search),
          ),
          IconButton(
            tooltip: 'Sign out',
            onPressed: () => attempt(context, signOut),
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: tab == 2
          ? const Inbox()
          : shelf.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(
                child: TextButton(
                  onPressed: () => ref.invalidate(listingsProvider),
                  child: Text('Shelf unavailable. Retry\n$e'),
                ),
              ),
              data: (items) => tab == 1 ? circles(items) : campusShelf(items),
            ),
      floatingActionButton: tab == 0
          ? FloatingActionButton.extended(
              onPressed: () => openPage(context, const ComposeScreen()),
              icon: const Icon(Icons.add),
              label: const Text('List a copy'),
            )
          : null,
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (i) => setState(() => tab = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.library_books_outlined), label: 'Shelf'),
          NavigationDestination(icon: Icon(Icons.cyclone), label: 'Circles'),
          NavigationDestination(icon: Icon(Icons.forum_outlined), label: 'Inbox'),
        ],
      ),
    );
  }
}

class Inbox extends StatefulWidget {
  const Inbox({super.key});
  @override
  State<Inbox> createState() => _InboxState();
}

class _InboxState extends State<Inbox> {
  late final threads = db
      .collection('threads')
      .where('members', arrayContains: uid)
      .snapshots();
  @override
  Widget build(BuildContext context) => StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
    stream: threads,
    builder: (c, s) {
      if (s.hasError) return Center(child: Text(s.error.toString()));
      if (!s.hasData) return const Center(child: CircularProgressIndicator());
      return ListView(
        children: [
          const PageHeading('Inbox', 'Arrange handoffs and inspect copies by video.'),
          if (s.data!.docs.isEmpty)
            const ListTile(
              title: Text('No conversations yet'),
              subtitle: Text('Open a listing and message its owner.'),
            ),
          for (final d in s.data!.docs) ConversationTile(key: ValueKey(d.id), thread: d),
        ],
      );
    },
  );
}

class ConversationTile extends StatefulWidget {
  final QueryDocumentSnapshot<Map<String, dynamic>> thread;
  const ConversationTile({super.key, required this.thread});
  @override
  State<ConversationTile> createState() => _ConversationTileState();
}

class _ConversationTileState extends State<ConversationTile> {
  late final names = resolveNames(widget.thread.data());
  @override
  Widget build(BuildContext context) => FutureBuilder<Map<String, String>>(
    future: names,
    builder: (c, s) {
      final members = List<String>.from(widget.thread['members']);
      final group = members.length == 3;
      final peers = members
          .where((m) => m != uid)
          .map((m) => s.data?[m] ?? 'Reader')
          .join(' & ');
      final title = group ? 'Swap circle' : peers;
      return ListTile(
        leading: Icon(group ? Icons.groups : Icons.chat_bubble_outline),
        title: Text(title),
        subtitle: group ? Text(peers) : null,
        onTap: () => openPage(
          c,
          ChatScreen(id: widget.thread.id, title: title, names: group ? s.data ?? {} : null),
        ),
      );
    },
  );
}
