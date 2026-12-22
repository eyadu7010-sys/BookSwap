const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');

function harness(deviceIds, responses = []) {
  const deliveries = [];
  const removed = [];
  const devices = deviceIds.map(id => ({id, ref: {delete: async () => removed.push(id)}}));
  const database = {collection(name) {
    if (name === 'threads') return {doc: id => ({id, get: async () => ({get: () => ['ana','bo']})})};
    assert.equal(name,'users');
    return {doc: peer => {
      assert.equal(peer,'bo');
      return {collection: key => {
        assert.equal(key,'devices');
        return {get: async () => ({size: devices.length,docs:devices})};
      }};
    }};
  }};
  const modules = {
    'firebase-functions/v2/firestore': {onDocumentCreated: (_, fn) => fn},
    'firebase-admin/app': {initializeApp() {}},
    'firebase-admin/firestore': {getFirestore: () => database},
    'firebase-admin/messaging': {getMessaging: () => ({sendEachForMulticast: async payload => {
      deliveries.push(payload);
      return {responses: payload.tokens.map(id => responses[id] || {success:true})};
    }})}
  };
  const context = {exports:{},require: name => modules[name]};
  vm.runInNewContext(fs.readFileSync(path.join(__dirname,'../index.js'),'utf8'),context);
  const event = {params:{thread:'ana_bo',id:'event1'},data:{get:()=>'ana'}};
  return {handlers:context.exports,event,deliveries,removed};
}
test('message notifies only peer devices without revealing message content',async()=>{
  const h=harness(['one']); await h.handlers.messageAlert(h.event);
  assert.equal(h.deliveries[0].tokens[0],'one');
  assert.equal(h.deliveries[0].data.thread,'ana_bo');
  assert.equal(h.deliveries[0].data.recipient,'bo');
  assert.equal(h.deliveries[0].data.eventId,'event1');
  assert.equal(h.deliveries[0].android.notification.channelId,'messages');
  assert.equal(h.deliveries[0].android.priority,'high');
  assert.equal(h.deliveries[0].notification.body,'A reader sent you a message.');
});
test('call notification identifies a video invitation',async()=>{
  const h=harness(['one']);await h.handlers.callAlert(h.event);
  assert.match(h.deliveries[0].notification.body,/call/);
  assert.equal(h.deliveries[0].data.kind,'call');
  assert.equal(h.deliveries[0].android.notification.channelId,'calls');
  assert.equal(h.deliveries[0].android.ttl,60000);
});
test('no devices produces no notification',async()=>{
  const h=harness([]);await h.handlers.callAlert(h.event);assert.equal(h.deliveries.length,0);
});
test('multicast batches and expired-token cleanup',async()=>{
  const h=harness(Array.from({length:501},(_,i)=>String(i)),{2:{error:{code:'messaging/registration-token-not-registered'}}});
  await h.handlers.messageAlert(h.event);
  assert.deepEqual(h.deliveries.map(p=>p.tokens.length),[500,1]);
  assert.deepEqual(h.removed,['2']);
});
