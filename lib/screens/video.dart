import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import '../services/shelf.dart';

class VideoScreen extends StatefulWidget {
  final DocumentReference<Map<String, dynamic>> doc;
  final bool outgoing;
  const VideoScreen({super.key, required this.doc, required this.outgoing});
  @override
  State<VideoScreen> createState() => _VideoState();
}

class _VideoState extends State<VideoScreen> {
  final local = RTCVideoRenderer(), remote = RTCVideoRenderer();
  RTCPeerConnection? pc;
  MediaStream? media;
  final subs = <StreamSubscription>[], pending = <RTCIceCandidate>[];
  bool ready = false, closed = false, remoteSet = false, muted = false, joined = false;
  String status = 'Opening camera…';
  @override
  void initState() {
    super.initState();
    start();
  }

  void label(String value) {
    if (mounted && !closed) setState(() => status = value);
  }

  Future<void> description(Map data) async {
    await pc!.setRemoteDescription(RTCSessionDescription(data['sdp'], data['type']));
    remoteSet = true;
    for (final c in pending) {
      await pc!.addCandidate(c);
    }
    pending.clear();
  }

  Future<void> start() async {
    try {
      await local.initialize();
      await remote.initialize();
      if (closed) {
        await local.dispose();
        await remote.dispose();
        return;
      }
      setState(() => ready = true);
      final stream = await navigator.mediaDevices.getUserMedia({
        'audio': true,
        'video': {'facingMode': 'user'},
      });
      if (closed) {
        for (final t in stream.getTracks()) {
          await t.stop();
        }
        await stream.dispose();
        return;
      }
      media = stream;
      local.srcObject = stream;
      final turn = const String.fromEnvironment('TURN_URL');
      final peer = await createPeerConnection({
        'iceServers': [
          {'urls': 'stun:stun.l.google.com:19302'},
          if (turn.isNotEmpty)
            {
              'urls': turn,
              'username': const String.fromEnvironment('TURN_USERNAME'),
              'credential': const String.fromEnvironment('TURN_PASSWORD'),
            },
        ],
      });
      if (closed) {
        await peer.close();
        return;
      }
      pc = peer;
      for (final t in stream.getTracks()) {
        await peer.addTrack(t, stream);
      }
      peer.onTrack = (event) {
        if (!closed && event.streams.isNotEmpty) {
          remote.srcObject = event.streams.first;
          label('Connected');
        }
      };
      peer.onIceCandidate = (c) async {
        if (c.candidate == null || closed) return;
        try {
          await widget.doc.collection('ice').add({...c.toMap(), 'sender': uid});
        } catch (e) {
          label('Connection error: $e');
        }
      };
      final doc = widget.doc;
      if (widget.outgoing) {
        final offer = await peer.createOffer();
        await peer.setLocalDescription(offer);
        await doc.set({
          'caller': uid,
          'offer': offer.toMap(),
          'state': 'ringing',
          'at': FieldValue.serverTimestamp(),
        });
        joined = true;
        label('Waiting for the other reader…');
      } else {
        final data = (await doc.get()).data()!;
        if (data['state'] != 'ringing') throw StateError('Call already ended.');
        await description(data['offer']);
        final answer = await peer.createAnswer();
        await peer.setLocalDescription(answer);
        await doc.update({'answer': answer.toMap(), 'state': 'active'});
        joined = true;
        label('Connecting…');
      }
      if (closed) {
        await doc.update({'state': 'ended'});
        return;
      }
      subs.add(
        doc.snapshots().listen((snapshot) async {
          try {
            final d = snapshot.data();
            if (d == null || closed) return;
            if (d['state'] == 'ended') {
              if (mounted) Navigator.pop(context);
              return;
            }
            if (widget.outgoing && !remoteSet && d['answer'] != null)
              await description(d['answer']);
          } catch (e) {
            label('Call error: $e');
          }
        }, onError: (Object e) => label('Call error: $e')),
      );
      subs.add(
        doc.collection('ice').snapshots().listen((snapshot) async {
          try {
            for (final change in snapshot.docChanges) {
              if (closed || change.type != DocumentChangeType.added) continue;
              final d = change.doc.data()!;
              if (d['sender'] == uid) continue;
              final ice = RTCIceCandidate(d['candidate'], d['sdpMid'], d['sdpMLineIndex']);
              if (remoteSet) {
                await peer.addCandidate(ice);
              } else {
                pending.add(ice);
              }
            }
          } catch (e) {
            label('Connection error: $e');
          }
        }, onError: (Object e) => label('Connection error: $e')),
      );
    } catch (e) {
      label(
        'Could not start the call. Check camera, microphone, and network permissions.\n$e',
      );
    }
  }

  @override
  void dispose() {
    closed = true;
    for (final s in subs) {
      s.cancel();
    }
    if (joined) widget.doc.update({'state': 'ended'}).catchError((Object _) {});
    for (final track in media?.getTracks() ?? <MediaStreamTrack>[]) {
      track.stop();
    }
    media?.dispose();
    pc?.close();
    if (ready) {
      local.dispose();
      remote.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Book inspection')),
    body: SafeArea(
      child: Column(
        children: [
          Expanded(
            child: ready
                ? Stack(
                    children: [
                      Positioned.fill(child: RTCVideoView(remote)),
                      Positioned(
                        right: 12,
                        top: 12,
                        width: 100,
                        height: 140,
                        child: RTCVideoView(local, mirror: true),
                      ),
                    ],
                  )
                : const Center(child: CircularProgressIndicator()),
          ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Text(status, textAlign: TextAlign.center),
          ),
          Wrap(
            spacing: 12,
            children: [
              IconButton(
                tooltip: 'Toggle microphone',
                onPressed: media == null
                    ? null
                    : () {
                        setState(() => muted = !muted);
                        for (final t in media!.getAudioTracks()) {
                          t.enabled = !muted;
                        }
                      },
                icon: Icon(muted ? Icons.mic_off : Icons.mic),
              ),
              FilledButton.icon(
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.call_end),
                label: const Text('Leave call'),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}
