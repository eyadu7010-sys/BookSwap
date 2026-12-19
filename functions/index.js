const {onDocumentCreated} = require('firebase-functions/v2/firestore');
const {initializeApp} = require('firebase-admin/app');
const {getFirestore} = require('firebase-admin/firestore');
const {getMessaging} = require('firebase-admin/messaging');
initializeApp();
async function notifyPeer(event, sender, title, body) {
  const thread = getFirestore().collection('threads').doc(event.params.thread);
  const members = (await thread.get()).get('members');
  for (const peer of members.filter(id => id !== sender)) {
  const devices = await getFirestore().collection('users').doc(peer).collection('devices').get();
  for (let i = 0; i < devices.size; i += 500) {
    const batch = devices.docs.slice(i,i+500);
    const result = await getMessaging().sendEachForMulticast({
      tokens: batch.map(doc => doc.id), notification: {title,body},
      data: {thread: thread.id}
    });
    await Promise.all(result.responses.map((r,j) =>
      r.error?.code === 'messaging/registration-token-not-registered' ? batch[j].ref.delete() : null));
  }
  }
}
exports.messageAlert = onDocumentCreated('threads/{thread}/messages/{id}', event =>
  notifyPeer(event, event.data.get('sender'), 'ShelfCircle', 'A reader sent you a message.'));
exports.callAlert = onDocumentCreated('threads/{thread}/calls/{id}', event =>
  notifyPeer(event, event.data.get('caller'), 'ShelfCircle', 'A reader invited you to a book inspection call.'));
