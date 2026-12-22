import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

typedef ThreadDoc = QueryDocumentSnapshot<Map<String, dynamic>>;

class InboxActivity {
  final _times = <String, Timestamp>{};
  final _seen = <String>{};
  final Timestamp started;
  InboxActivity(this.started);

  int compare(String a, String b) {
    final first = _times[a], second = _times[b];
    if (first == null && second != null) return 1;
    if (second == null && first != null) return -1;
    final order = first == null ? 0 : second!.compareTo(first);
    return order != 0 ? order : a.compareTo(b);
  }

  void recordMessage(String thread, Timestamp? at, {bool pending = false}) {
    if (pending) at ??= Timestamp.now();
    if (at == null) {
      _times.remove(thread);
    } else {
      _times[thread] = at;
    }
  }

  // The same event can arrive through Firestore and FCM in either order.
  bool shouldAlert(String thread, bool call, String id, Timestamp? at) {
    if (at == null || at.compareTo(started) < 0) return false;
    if (!_seen.add('$thread/$call/$id')) return false;
    if (_seen.length > 256) _seen.remove(_seen.first);
    return true;
  }
}

class InboxFeed extends ChangeNotifier {
  final String user;
  final void Function(String thread, bool call) alert;
  final activity = InboxActivity(Timestamp.now());
  final _subscriptions = <String, List<StreamSubscription>>{};
  late final StreamSubscription _threads;
  List<ThreadDoc>? threads;
  Object? error;

  InboxFeed(FirebaseFirestore db, this.user, this.alert) {
    final query = db.collection('threads').where('members', arrayContains: user);
    _threads = query.snapshots().listen((snapshot) {
      error = null;
      threads = snapshot.docs.toList();
      for (final change in snapshot.docChanges) {
        final doc = change.doc;
        if (change.type == DocumentChangeType.removed) {
          _cancel(doc.id);
        } else if (change.type == DocumentChangeType.added) {
          _subscriptions[doc.id] = [
            _watch(doc, false),
            if (doc['members'].length == 2) _watch(doc, true),
          ];
        }
      }
      _sort();
    }, onError: _onError);
  }

  void _onError(Object e) {
    error = e;
    notifyListeners();
  }

  StreamSubscription _watch(DocumentSnapshot<Map<String, dynamic>> thread, bool call) {
    final id = thread.id;
    final events = thread.reference.collection(call ? 'calls' : 'messages');
    final latest = events.orderBy('at', descending: true).limit(1);
    return latest.snapshots().listen((snapshot) {
      final doc = snapshot.docs.firstOrNull;
      final at = doc?['at'] as Timestamp?;
      if (!call) {
        activity.recordMessage(id, at, pending: doc?.metadata.hasPendingWrites ?? false);
        _sort();
      }
      if (doc == null || doc[call ? 'caller' : 'sender'] == user) return;
      if (call && doc['state'] != 'ringing') return;
      if (activity.shouldAlert(id, call, doc.id, at)) alert(id, call);
    }, onError: (Object e) => debugPrint('Unable to read recent conversation activity: $e'));
  }

  void _sort() {
    threads!.sort((a, b) => activity.compare(a.id, b.id));
    notifyListeners();
  }

  void _cancel(String id) {
    activity.recordMessage(id, null);
    for (final sub in _subscriptions.remove(id) ?? const []) {
      sub.cancel();
    }
  }

  @override
  void dispose() {
    _threads.cancel();
    for (final id in _subscriptions.keys.toList()) {
      _cancel(id);
    }
    super.dispose();
  }
}
