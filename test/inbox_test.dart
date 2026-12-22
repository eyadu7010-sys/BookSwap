import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shelfcircle/services/inbox.dart';

void main() {
  Timestamp at(int seconds) => Timestamp(seconds, 0);
  late InboxActivity activity;
  setUp(() => activity = InboxActivity(at(10)));

  test('newest message moves a conversation first, empty chats stay last', () {
    final ids = ['a', 'b', 'c', 'circle'];
    activity.recordMessage('b', at(7));
    activity.recordMessage('circle', at(9));
    activity.recordMessage('c', at(8));
    expect(ids..sort(activity.compare), ['circle', 'c', 'b', 'a']);
    activity.recordMessage('b', at(11));
    expect(ids..sort(activity.compare), ['b', 'circle', 'c', 'a']);
    activity.recordMessage('c', at(12));
    expect(ids..sort(activity.compare), ['c', 'b', 'circle', 'a']);
  });

  test('a local send moves immediately then uses its server timestamp', () {
    final ids = ['a', 'b'];
    activity.recordMessage('a', at(15));
    activity.recordMessage('b', null, pending: true);
    expect(ids..sort(activity.compare), ['b', 'a']);
    activity.recordMessage('b', at(14));
    expect(ids..sort(activity.compare), ['a', 'b']);
    activity.recordMessage('b', at(15));
    expect(ids..sort(activity.compare), ['a', 'b']);
  });

  test('no historical or duplicate alerts, even if notifications arrive late', () {
    expect(activity.shouldAlert('a', false, 'old', at(1)), isFalse);
    expect(activity.shouldAlert('a', true, 'old', at(9)), isFalse);
    expect(activity.shouldAlert('a', false, 'one', at(11)), isTrue);
    expect(activity.shouldAlert('a', false, 'two', at(12)), isTrue);
    expect(activity.shouldAlert('a', false, 'one', at(13)), isFalse);
    expect(activity.shouldAlert('a', true, 'one', at(14)), isTrue);
    expect(activity.shouldAlert('a', true, 'one', at(15)), isFalse);
    expect(activity.shouldAlert('b', false, 'one', at(16)), isTrue);
  });
}
