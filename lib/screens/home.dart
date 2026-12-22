import 'package:flutter/foundation.dart' show kIsWeb;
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
import '../services/inbox.dart';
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
  late final InboxFeed inbox;
  final subscriptions = <StreamSubscription>[];
  @override
  void initState() {
    super.initState();
    inbox = InboxFeed(db, uid, showAlert);
    if (const String.fromEnvironment('FIREBASE_EMULATOR_HOST').isNotEmpty) return;
    syncReaderName().catchError((Object _) {});
    if (kIsWeb) return;

    final messaging = FirebaseMessaging.instance;
    updateToken();
    subscriptions.addAll([
      messaging.onTokenRefresh.listen(updateToken),
      FirebaseMessaging.onMessage.listen(onPush),
      FirebaseMessaging.onMessageOpenedApp.listen(openNotification),
    ]);
    messaging.getInitialMessage().then(openNotification).catchError((Object e) {
      debugPrint('Could not read the launch notification: $e');
    });
  }

  bool get active => mounted && FirebaseAuth.instance.currentUser?.uid == inbox.user;

  Future<void> updateToken([String? token]) async {
    try {
      await registerPush(inbox.user, token);
    } catch (e) {
      if (!active) return;
      if (token != null) return notice(context, 'Could not register this device for alerts.');
      const unavailable =
          'Push notifications unavailable. Check Google Play services and your connection.';
      notice(context, e is StateError ? e.message : unavailable);
    }
  }

  void onPush(RemoteMessage message) {
    final data = message.data;
    final id = data['thread'], event = data['eventId'];
    if (id is! String || event is! String || data['recipient'] != inbox.user) return;
    final call = data['kind'] == 'call';
    final at = Timestamp.fromDate(message.sentTime ?? DateTime.now());
    if (inbox.activity.shouldAlert(id, call, event, at)) showAlert(id, call);
  }

  void openNotification(RemoteMessage? message) {
    final id = message?.data['thread'];
    final recipient = message?.data['recipient'];
    if (id is String && (recipient == null || recipient == inbox.user)) openThread(id);
  }

  void showAlert(String id, bool call) {
    if (!active || WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.removeCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(call ? 'Incoming video call' : 'New message'),
        duration: Duration(seconds: call ? 20 : 5),
        action: SnackBarAction(label: 'Open chat', onPressed: () => openThread(id)),
      ),
    );
  }

  Future<void> openThread(String id) async {
    if (!active || id.isEmpty || id.contains('/')) return;
    await attempt(context, () async {
      final data = (await db.collection('threads').doc(id).get()).data();
      if (!active || data == null || !(data['members'] as List).contains(inbox.user)) return;
      final names = await resolveNames(data);
      if (active) await openPage(context, chatFor(id, data['members'], names));
    });
  }

  @override
  void dispose() {
    inbox.dispose();
    for (final subscription in subscriptions) {
      subscription.cancel();
    }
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
              subtitle: Text('Wants ${l.wantedTitle}\n${l.name} · ${l.condition} · ${l.status}'),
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
          ? Inbox(feed: inbox)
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

class Inbox extends StatelessWidget {
  final InboxFeed feed;
  const Inbox({super.key, required this.feed});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: feed,
    builder: (c, _) {
      if (feed.error != null) return Center(child: Text(feed.error.toString()));
      final threads = feed.threads;
      if (threads == null) return const Center(child: CircularProgressIndicator());
      return ListView(
        children: [
          const PageHeading('Inbox', 'Arrange handoffs and inspect copies by video.'),
          if (threads.isEmpty)
            const ListTile(
              title: Text('No conversations yet'),
              subtitle: Text('Open a listing and message its owner.'),
            ),
          for (final d in threads) ConversationTile(key: ValueKey(d.id), thread: d),
        ],
      );
    },
  );
}

ChatScreen chatFor(String id, List members, Map<String, String> names) {
  if (members.length == 3) return ChatScreen(id: id, title: 'Swap circle', names: names);
  final peer = members.firstWhere((m) => m != uid);
  return ChatScreen(id: id, title: names[peer] ?? 'Reader');
}

class ConversationTile extends StatefulWidget {
  final ThreadDoc thread;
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
      final chat = chatFor(widget.thread.id, members, s.data ?? {});
      final group = chat.names != null;
      final peers = members.where((m) => m != uid).map((m) => s.data?[m] ?? 'Reader').join(' & ');
      return ListTile(
        leading: Icon(group ? Icons.groups : Icons.chat_bubble_outline),
        title: Text(chat.title),
        subtitle: group ? Text(peers) : null,
        onTap: () => openPage(c, chat),
      );
    },
  );
}
