const {onDocumentCreated} = require('firebase-functions/v2/firestore');
const {initializeApp} = require('firebase-admin/app');
const {getFirestore} = require('firebase-admin/firestore');
const {getMessaging} = require('firebase-admin/messaging');
initializeApp();
async function notifyPeer(event, sender, kind, body) {
  const call = kind === 'call';
  const thread = getFirestore().collection('threads').doc(event.params.thread);
  const members = (await thread.get()).get('members');
  for (const peer of members.filter(id => id !== sender)) {
    const devices = await getFirestore().collection('users').doc(peer).collection('devices').get();
    for (let i = 0; i < devices.size; i += 500) {
      const batch = devices.docs.slice(i,i+500);
      const result = await getMessaging().sendEachForMulticast({
        tokens: batch.map(doc => doc.id),
        notification: {title: call ? 'Incoming video call' : 'ShelfCircle', body},
        data: {thread: thread.id, kind, eventId: event.params.id, recipient: peer},
        android: {
          priority: 'high',
          ttl: call ? 60000 : 86400000,
          notification: {
            channelId: call ? 'calls' : 'messages', sound: 'default',
            tag: kind + '-' + thread.id
          }
        }
      });
      await Promise.all(result.responses.map(async (response, index) => {
        if (response.success) return;
        const code = response.error?.code;
        if (code === 'messaging/registration-token-not-registered') {
          await batch[index].ref.delete();
        } else {
          console.warn('Notification delivery failed', {kind, code});
        }
      }));
    }
  }
}
exports.messageAlert = onDocumentCreated('threads/{thread}/messages/{id}', event =>
  notifyPeer(event, event.data.get('sender'), 'message', 'A reader sent you a message.'));
exports.callAlert = onDocumentCreated('threads/{thread}/calls/{id}', event =>
  notifyPeer(event, event.data.get('caller'), 'call', 'A reader invited you to a book inspection call.'));
