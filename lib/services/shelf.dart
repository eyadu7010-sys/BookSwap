import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/book.dart';

final db = FirebaseFirestore.instance;
final listingsProvider = StreamProvider<List<Listing>>(
  (ref) => db
      .collection('listings')
      .snapshots()
      .map((s) => s.docs.map((d) => Listing.fromJson(d.id, d.data())).toList()),
);
String get uid => FirebaseAuth.instance.currentUser!.uid;
Future<void> publish(Book have, Book want, String condition, File? image) async {
  final doc = db.collection('listings').doc();
  final path = 'covers/$uid/${doc.id}.jpg';
  if (image != null)
    await FirebaseStorage.instance
        .ref(path)
        .putFile(image, SettableMetadata(contentType: 'image/jpeg'));
  await doc.set({
    'owner': uid,
    'name': FirebaseAuth.instance.currentUser!.displayName ?? 'Reader',
    'book': have.key,
    'title': have.title,
    'wants': want.key,
    'wantedTitle': want.title,
    'condition': condition,
    'photo': image == null ? '' : path,
    'status': 'open',
    'reservedBy': '',
  });
}

Future<void> reserve(Listing l, bool cancel) async {
  final doc = db.collection('listings').doc(l.id);
  await db.runTransaction((tx) async {
    final data = (await tx.get(doc)).data()!;
    if (cancel ? data['reservedBy'] != uid : data['status'] != 'open')
      throw StateError('This reservation has changed.');
    tx.update(doc, {'status': cancel ? 'open' : 'reserved', 'reservedBy': cancel ? '' : uid});
  });
}

Future<String> threadFor(String peer) async {
  final members = [uid, peer]..sort();
  final doc = db.collection('threads').doc(members.join('_'));
  await doc.set({'members': members}, SetOptions(merge: true));
  return doc.id;
}

DocumentReference<Map<String, dynamic>> device(String user, String token) =>
    db.collection('users').doc(user).collection('devices').doc(token);

Future<void> saveToken(String user, String token) => device(user, token).set({'token': token});

Future<void> signOut() async {
  const limit = Duration(seconds: 3);
  try {
    final token = await FirebaseMessaging.instance.getToken().timeout(limit);
    if (token != null) await device(uid, token).delete().timeout(limit);
  } finally {
    await FirebaseAuth.instance.signOut();
  }
}

Future<void> registerPush(String user) async {
  await FirebaseMessaging.instance.requestPermission();
  final token = await FirebaseMessaging.instance.getToken();
  if (token != null && FirebaseAuth.instance.currentUser?.uid == user)
    await saveToken(user, token);
}

Future<void> syncReaderName() async {
  final user = FirebaseAuth.instance.currentUser;
  final name = user?.displayName?.trim();
  if (user != null && name != null && name.isNotEmpty)
    await db.collection('profiles').doc(user.uid).set({'name': name});
}

Future<Map<String, String>> resolveNames(Map<String, dynamic> thread) async {
  final names = Map<String, String>.from(thread['names'] ?? {});
  await Future.wait(
    List<String>.from(thread['members']).map((member) async {
      try {
        final p = await db.collection('profiles').doc(member).get();
        if (p.exists) {
          names[member] = p['name'];
          return;
        }
      } catch (_) {}
      if (names.containsKey(member)) return;
      try {
        final l = await db
            .collection('listings')
            .where('owner', isEqualTo: member)
            .limit(1)
            .get();
        if (l.docs.isNotEmpty) names[member] = l.docs.first['name'];
      } catch (_) {}
    }),
  );
  return names;
}

Future<String> circleThread(List<Listing> cycle) async {
  final sorted = [...cycle]..sort((a, b) => a.id.compareTo(b.id));
  final id = 'circle_' + sorted.map((l) => l.id).join('_');
  final doc = db.collection('threads').doc(id);
  await doc.set({
    'members': [for (final l in sorted) l.owner],
    'copies': [for (final l in sorted) l.id],
    'names': {for (final l in sorted) l.owner: l.name},
  }, SetOptions(merge: true));
  return id;
}
