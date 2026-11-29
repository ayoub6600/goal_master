import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:goal_master/core/databases/api/api_consumer.dart';
import 'package:goal_master/features/assistant/data/assistant_avatar_cache.dart';
import 'package:goal_master/features/voice/friends/friends_groups_store.dart';
import 'package:goal_master/features/voice/voice_api.dart';
import 'package:goal_master/features/voice/voice_call_launcher.dart';
import 'package:goal_master/features/voice/voice_models.dart';

/// Records every request and answers from [routes] (`METHOD path` → JSON).
class FakeApi implements ApiConsumer {
  final Map<String, dynamic> routes = {};
  final List<(String, String, dynamic)> requests = [];

  dynamic _answer(String method, String path, dynamic data) {
    requests.add((method, path, data));
    final r = routes['$method $path'];
    if (r is Exception) throw r;
    return r ?? <String, dynamic>{'data': <String, dynamic>{}};
  }

  @override
  Future get(String path, {Object? data, Map<String, dynamic>? queryParameters}) async => _answer('GET', path, data);

  @override
  Future post(String path, {dynamic data, Map<String, dynamic>? queryParameters, bool isFormData = true}) async => _answer('POST', path, data);

  @override
  Future put(String path, {dynamic data, Map<String, dynamic>? queryParameters, bool isFormData = true}) async => _answer('PUT', path, data);

  @override
  Future patch(String path, {dynamic data, Map<String, dynamic>? queryParameters, bool isFormData = true}) async => _answer('PATCH', path, data);

  @override
  Future delete(String path, {Object? data, Map<String, dynamic>? queryParameters}) async => _answer('DELETE', path, data);
}

void main() {
  late FakeApi api;
  late FriendsGroupsStore store;

  setUp(() {
    api = FakeApi();
    api.routes['GET user/voice/friends'] = {
      'data': [
        {'id': 1, 'name': 'علي', 'phone': '0912345678', 'friend_user_id': 5},
        {'id': 2, 'name': 'محمد', 'phone': '0921111111'},
      ]
    };
    api.routes['GET user/voice/groups'] = {
      'data': [
        {
          'id': 10,
          'name': 'شلة الخميس',
          'kind': 'with',
          'members': [
            {'friend_id': 1, 'name': 'علي'}
          ]
        }
      ]
    };
    store = FriendsGroupsStore(VoiceApi(api));
  });

  test('loads friends and groups', () async {
    await store.load();
    expect(store.friends.map((f) => f.name), ['علي', 'محمد']);
    expect(store.friends.first.onApp, isTrue);
    expect(store.groups.single.members.single.friendId, 1);
    expect(store.error, isNull);
  });

  test('a friend is validated on the phone before anything is sent', () async {
    await store.load();
    api.requests.clear();
    expect(await store.saveFriend(name: ' ', phone: '0912345678'), 'اكتب اسم صاحبك');
    expect(await store.saveFriend(name: 'سالم', phone: '12345'), contains('رقم ليبي'));
    expect(await store.saveFriend(name: 'سالم', phone: '+218912345678'), contains('موجود'));
    expect(api.requests, isEmpty);
  });

  test('a new friend is sent with the normalized phone, then the list reloads', () async {
    await store.load();
    api.routes['POST user/voice/friends'] = {
      'data': {'id': 3, 'name': 'سالم', 'phone': '0945555555'}
    };
    expect(await store.saveFriend(name: ' سالم ', phone: '+218 94 555 5555'), isNull);
    final post = api.requests.firstWhere((r) => r.$1 == 'POST');
    expect(post.$2, 'user/voice/friends');
    expect(post.$3, {'name': 'سالم', 'phone': '0945555555'});
    expect(api.requests.last.$2, 'user/voice/groups', reason: 'reloaded');
  });

  test('editing keeps its own number; deleting calls DELETE', () async {
    await store.load();
    expect(await store.saveFriend(id: 1, name: 'علي الطرابلسي', phone: '0912345678'), isNull);
    expect(api.requests.any((r) => r.$1 == 'PATCH' && r.$2 == 'user/voice/friends/1'), isTrue);
    expect(await store.deleteFriend(2), isNull);
    expect(api.requests.any((r) => r.$1 == 'DELETE' && r.$2 == 'user/voice/friends/2'), isTrue);
  });

  test('a mixed group is saved, then its member set, then its sides', () async {
    await store.load();
    api.routes['POST user/voice/groups'] = {
      'success': true,
      'data': {'id': 11, 'name': 'تقسيمة', 'kind': 'mixed'}
    };
    expect(await store.saveGroup(name: 'تقسيمة', kind: VoiceGroupKind.mixed, picked: {1: 'A', 2: 'B'}), isNull);
    final writes = api.requests.where((r) => r.$1 != 'GET').toList();
    expect(writes[0].$2, 'user/voice/groups');
    expect(writes[0].$3, {'name': 'تقسيمة', 'kind': 'mixed'});
    expect(writes[1].$1, 'PATCH');
    expect(writes[1].$2, 'user/voice/groups/11');
    expect(writes[1].$3, {
      'member_ids': [1, 2]
    });
    expect(writes[2].$2, 'user/voice/groups/11/members');
    expect(writes[2].$3, {
      'friend_ids': [1],
      'side': 'A'
    });
    expect(writes[3].$3, {
      'friend_ids': [2],
      'side': 'B'
    });
  });

  test('a mixed group needs both sides; a group needs a name', () async {
    await store.load();
    api.requests.clear();
    expect(await store.saveGroup(name: 'x', kind: VoiceGroupKind.mixed, picked: {1: 'A', 2: 'A'}), contains('أ و ب'));
    expect(await store.saveGroup(name: '', kind: VoiceGroupKind.withUs, picked: {1: null}), 'سمّي الفرقة');
    expect(api.requests, isEmpty);
  });

  test('editing a group: PATCH name/kind, then PATCH the member set (removing the others)', () async {
    await store.load();
    expect(await store.saveGroup(id: 10, name: 'شلة الجمعة', kind: VoiceGroupKind.against, picked: {2: null}), isNull);
    final patches = api.requests.where((r) => r.$1 == 'PATCH' && r.$2 == 'user/voice/groups/10').toList();
    expect(patches[0].$3, {'name': 'شلة الجمعة', 'kind': 'against'});
    expect(patches[1].$3, {
      'member_ids': [2]
    });
    expect(api.requests.where((r) => r.$2 == 'user/voice/groups/10/members'), isEmpty);
  });

  test('linking a booking to a group (or none)', () async {
    final voice = VoiceApi(api);
    expect((await voice.linkBookingGroup(77, 10)).ok, isTrue);
    expect((await voice.linkBookingGroup(77, null)).ok, isTrue);
    final links = api.requests.where((r) => r.$2 == 'user/voice/bookings/77/group').toList();
    expect(links.map((r) => r.$3), [
      {'group_id': 10},
      {'group_id': null}
    ]);
  });

  testWidgets('the 📞 hides when calls are off for this account (enabled: false)', (tester) async {
    VoiceCallButton.enabled.value = false;
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: VoiceCallButton())));
    expect(find.byIcon(Icons.call_rounded), findsNothing);
    VoiceCallButton.enabled.value = true;
    await tester.pump();
    expect(find.byIcon(Icons.call_rounded), findsOneWidget);
    VoiceCallButton.enabled.value = null;
  });

  group('the call sheet', () {
    setUp(() => AssistantAvatarCache.prefetchEnabled = false);

    Future<void> pump(WidgetTester tester, Map<String, dynamic> config) async {
      api.routes['GET user/voice/config'] = {'data': config};
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: VoiceCallSheet(api: VoiceApi(api)))));
      await tester.pump();
      await tester.pump();
    }

    testWidgets('shows the cost line and «اتصل الآن» when he can be called', (tester) async {
      await pump(tester, {
        'enabled': true,
        'can_call': true,
        'free_seconds': 60,
        'price_per_minute': 0.25,
        'balance': 10,
        'max_seconds_now': 300,
      });
      expect(find.text('باقي لك اليوم 60 ث مجانًا، بعدها الدقيقة بـ 0.25 د.ل'), findsOneWidget);
      expect(find.text('اتصل الآن'), findsOneWidget);
      expect(find.textContaining('رصيدك 10 د.ل'), findsOneWidget);
    });

    testWidgets('an empty wallet: the reason and «اشحن محفظتك»', (tester) async {
      await pump(tester, {
        'enabled': true,
        'can_call': false,
        'reason': 'رصيدك ما يكفيش، اشحن محفظتك',
        'free_seconds': 60,
        'price_per_minute': 0.25,
        'balance': 0,
      });
      expect(find.text('رصيدك ما يكفيش، اشحن محفظتك'), findsOneWidget);
      expect(find.text('اشحن محفظتك'), findsOneWidget);
      expect(find.text('اتصل الآن'), findsNothing);
    });

    testWidgets('not on the allowlist: the reason, no top-up', (tester) async {
      await pump(tester, {'enabled': false, 'can_call': false, 'reason': 'المكالمات مش متاحة لحسابك توا'});
      expect(find.text('المكالمات مش متاحة لحسابك توا'), findsOneWidget);
      expect(find.text('اشحن محفظتك'), findsNothing);
      expect(find.text('تمام'), findsOneWidget);
    });
  });
}
