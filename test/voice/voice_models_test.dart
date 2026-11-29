import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:goal_master/features/booking/data/model/booking_history_response.dart';
import 'package:goal_master/features/voice/friends/booking_group_picker.dart';
import 'package:goal_master/features/voice/voice_api.dart';
import 'package:goal_master/features/voice/voice_models.dart';
import 'package:goal_master/features/voice/voice_session_models.dart';

Map<String, dynamic> startJson({String id = '9a3c7b0e-1f2d-4c5b-8a9e-0123456789ab', String ws = 'wss://g/ws'}) => {
      'session_id': id,
      'call': {
        'token': 'auth_tokens/abc',
        'ws_url': ws,
        'setup': {'model': 'gemini-3.8-live', 'tools': []},
        'max_seconds': 240,
      },
      'greeting': '(معلومة من النظام: سلّم على أيوب)',
      'free_seconds': 60,
      'price_per_minute': 0.25,
    };

Booking booking({int status = 2, String date = '2026-11-29', Object? group}) => Booking.fromJson({
      'id': 77,
      'date': date,
      'status': status,
      if (group != null) ...(group is Map ? {'group': group} : {'group_id': group}),
    });

void main() {
  group('VoiceCallStart', () {
    test('reads the session, wrapped in data or not', () {
      for (final j in [startJson(), {'data': startJson()}]) {
        final s = VoiceCallStart.fromJson(j)!;
        expect(s.sessionId, '9a3c7b0e-1f2d-4c5b-8a9e-0123456789ab');
        expect(s.maxSeconds, 240);
        expect(s.freeSeconds, 60);
        expect(s.pricePerMinute, 0.25);
        expect(s.greeting, contains('سلّم'));
        expect(s.secure, isTrue);
        expect(s.socketUri.queryParameters['access_token'], 'auth_tokens/abc');
        expect(s.setup['model'], 'gemini-3.8-live');
      }
    });

    test('socket_url (API.md) is used as sent: ws_url + urlencoded token', () {
      final j = startJson();
      (j['call'] as Map)['token'] = 'auth_tokens/a b';
      (j['call'] as Map)['socket_url'] = 'wss://g/ws?access_token=auth_tokens%2Fa%20b';
      final s = VoiceCallStart.fromJson(j)!;
      expect(s.socketUri.toString(), 'wss://g/ws?access_token=auth_tokens%2Fa%20b');
      expect(s.socketUri.queryParameters['access_token'], 'auth_tokens/a b');
      // a socket_url that is not wss (or has no token) is ignored for ws_url + token
      (j['call'] as Map)['socket_url'] = 'ws://evil/ws?access_token=x';
      expect(VoiceCallStart.fromJson(j)!.socketUri.host, 'g');
    });

    test('refuses an answer it cannot call with', () {
      expect(VoiceCallStart.fromJson({'session_id': 'x'}), isNull);
      expect(VoiceCallStart.fromJson(startJson(id: '../../x')), isNull);
      expect(VoiceCallStart.fromJson(startJson(ws: 'ws://plain/ws'))!.secure, isFalse);
      expect(VoiceCallStart.fromJson(null), isNull);
    });

    test('end result', () {
      final r = VoiceEndResult.fromJson({
        'data': {'seconds': 95, 'charged': '0.25', 'balance': 9.75}
      });
      expect(r.seconds, 95);
      expect(r.charged, 0.25);
      expect(r.balance, 9.75);
      expect(VoiceEndResult.fromJson({'seconds': 30, 'charged': 0}).balance, isNull);
    });
  });

  group('IncomingVoiceCall', () {
    test('from a push (string values) and only for voice_call', () {
      final c = IncomingVoiceCall.fromPush({
        'type': 'voice_call',
        'call_id': '12',
        'purpose': 'match_call',
        'title': 'كابتن أيوب',
        'body': 'مباراتك بعد نص ساعة ⚽',
        'expires_at': '2026-11-28T20:00:45Z',
      })!;
      expect(c.callId, '12');
      expect(c.subtitle, 'مباراتك بعد نص ساعة ⚽');
      expect(c.expiredAt(DateTime.utc(2026, 11, 28, 20, 0, 30)), isFalse);
      expect(c.expiredAt(DateTime.utc(2026, 11, 28, 20, 1)), isTrue);
      expect(IncomingVoiceCall.fromPush({'type': 'support_chat', 'call_id': '12'}), isNull);
      expect(IncomingVoiceCall.fromPush({'type': 'voice_call', 'call_id': 'a/b'}), isNull);
    });

    test('incoming list in any wrapping; default subtitles by purpose', () {
      final list = IncomingVoiceCall.listFromJson({
        'data': [
          {'id': 5, 'purpose': 'venue_approval'},
          {'call_id': 'bad id'},
        ]
      });
      expect(list.single.callId, '5');
      expect(list.single.subtitle, contains('الدفع عند الوصول'));
      expect(IncomingVoiceCall.listFromJson({'data': {'calls': [{'call_id': '7'}]}}).single.callId, '7');
      expect(IncomingVoiceCall.listFromJson([]), isEmpty);
    });
  });

  group('VoiceConfig', () {
    test('cost line and the call length', () {
      final c = VoiceConfig.fromJson({
        'data': {
          'success': true,
          'reason': null,
          'enabled': true,
          'can_call': true,
          'voice_name': 'كابتن أيوب',
          'free_seconds': 60,
          'price_per_minute': 0.25,
          'balance': '12.5',
          'max_seconds_now': 300,
        }
      });
      expect(c.costLine, 'باقي لك اليوم 60 ث مجانًا، بعدها الدقيقة بـ 0.25 د.ل');
      expect(c.lengthHint, 'المكالمة لحد 5 دقايق');
      expect(c.needsTopUp, isFalse);
    });

    test('the server shape: reason is a code, message the Arabic sentence', () {
      final c = VoiceConfig.fromJson({
        'success': true,
        'enabled': true,
        'reason': 'low_balance',
        'message': 'رصيد محفظتك ما يكفيش للمكالمة. اشحن من «شحن الرصيد» وكلّمني.',
        'can_call': false,
        'price_per_minute': 0.25,
        'balance': 0.1,
      });
      expect(c.reasonCode, 'low_balance');
      expect(c.refusal, startsWith('رصيد محفظتك'));
      expect(c.needsTopUp, isTrue);
      final na = VoiceConfig.fromJson({'enabled': false, 'reason': 'not_allowed', 'message': 'مكالمات كابتن أيوب في مرحلة تجربة', 'can_call': false});
      expect(na.needsTopUp, isFalse);
      expect(na.refusal, 'مكالمات كابتن أيوب في مرحلة تجربة');
      final limit = VoiceConfig.fromJson({'enabled': true, 'reason': 'user_daily_limit', 'message': 'كمّلت مكالمات اليوم', 'can_call': false, 'balance': 0, 'price_per_minute': 0.25});
      expect(limit.needsTopUp, isFalse);
    });

    test('an empty wallet offers the top-up; other refusals do not', () {
      final broke = VoiceConfig.fromJson({'enabled': true, 'can_call': false, 'reason': 'رصيدك ما يكفيش، اشحن محفظتك', 'price_per_minute': 0.25});
      expect(broke.needsTopUp, isTrue);
      expect(broke.refusal, 'رصيدك ما يكفيش، اشحن محفظتك');
      final byCode = VoiceConfig.fromJson({'enabled': true, 'can_call': false, 'reason_code': 'balance', 'reason': 'x'});
      expect(byCode.needsTopUp, isTrue);
      final limit = VoiceConfig.fromJson({'enabled': true, 'can_call': false, 'reason_code': 'daily_limit', 'reason': 'وصلت للحد اليومي', 'balance': 0, 'price_per_minute': 0.25});
      expect(limit.needsTopUp, isFalse);
      final off = VoiceConfig.fromJson({'enabled': false, 'can_call': false});
      expect(off.needsTopUp, isFalse);
      expect(off.refusal, contains('مش متاحة'));
      final lowNoReason = VoiceConfig.fromJson({'enabled': true, 'can_call': false, 'balance': 0.1, 'price_per_minute': 0.25});
      expect(lowNoReason.needsTopUp, isTrue);
    });

    test('money and cost lines', () {
      expect(voiceMoney(0.25), '0.25');
      expect(voiceMoney(1), '1');
      expect(voiceMoney(1.5), '1.5');
      expect(voiceMoney(10.125), '10.125');
      expect(voiceCostLine(60, 0.5), 'باقي لك اليوم 60 ث مجانًا، بعدها الدقيقة بـ 0.5 د.ل');
      expect(voiceCostLine(45, 1), 'باقي لك اليوم 45 ث مجانًا، بعدها الدقيقة بـ 1 د.ل');
      expect(voiceCostLine(0, 0.25), 'الدقيقة بـ 0.25 د.ل');
      expect(voiceCostLine(60, 0), 'المكالمة مجانية');
    });

    test('Round 2: the free time left TODAY wins over the per-call free_seconds', () {
      final c = VoiceConfig.fromJson({'enabled': true, 'can_call': true, 'free_seconds': 60, 'free_seconds_left_today': 15, 'price_per_minute': 0.25});
      expect(c.freeSeconds, 15);
      expect(c.costLine, 'باقي لك اليوم 15 ث مجانًا، بعدها الدقيقة بـ 0.25 د.ل');
      final used = VoiceConfig.fromJson({'enabled': true, 'can_call': true, 'free_seconds': 60, 'free_seconds_left_today': 0, 'price_per_minute': 0.25});
      expect(used.costLine, 'الدقيقة بـ 0.25 د.ل');
    });
  });

  group('friends and groups mapping', () {
    test('Libyan phones normalize to 09xxxxxxxx', () {
      expect(normalizeLibyanPhone('0912345678'), '0912345678');
      expect(normalizeLibyanPhone('+218 91 234 5678'), '0912345678');
      expect(normalizeLibyanPhone('00218-92-1234567'), '0921234567');
      expect(normalizeLibyanPhone('218944444444'), '0944444444');
      expect(normalizeLibyanPhone('2189444444445'), isNull);
      expect(normalizeLibyanPhone('945555555'), '0945555555');
      expect(normalizeLibyanPhone('٠٩١٢٣٤٥٦٧٨'), '0912345678');
      expect(normalizeLibyanPhone('0812345678'), isNull);
      expect(normalizeLibyanPhone('091234'), isNull);
      expect(normalizeLibyanPhone(''), isNull);
    });

    test('friend', () {
      final f = VoiceFriend.fromJson({'id': 3, 'name': 'علي', 'phone': '0912345678', 'friend_user_id': 99});
      expect(f.onApp, isTrue);
      expect(f.toJson(), {'name': 'علي', 'phone': '0912345678'});
      expect(VoiceFriend.fromJson({'id': '4', 'name': 'محمد', 'phone': '0920000000', 'friend_user_id': null}).onApp, isFalse);
    });

    test('group members: flat, nested friend, or pivot side', () {
      final g = VoiceGroup.fromJson({
        'id': 8,
        'name': 'شلة الخميس',
        'kind': 'mixed',
        'members': [
          {'friend_id': 3, 'name': 'علي', 'side': 'A'},
          {
            'friend': {'id': 4, 'name': 'محمد', 'phone': '0920000000'},
            'side': 'b'
          },
          {
            'id': 5,
            'name': 'سالم',
            'pivot': {'friend_id': 5, 'side': 'B'}
          },
          {'name': 'بدون رقم'},
        ]
      });
      expect(g.kind, VoiceGroupKind.mixed);
      expect(g.members.map((m) => m.friendId), [3, 4, 5]);
      expect(g.side('A').map((m) => m.name), ['علي']);
      expect(g.side('B').map((m) => m.name), ['محمد', 'سالم']);
      expect(g.membersLine, 'علي، محمد، سالم');
      expect(VoiceGroup.fromJson({'id': 1, 'name': 'x', 'kind': 'nonsense'}).kind, VoiceGroupKind.withUs);
      expect(VoiceGroup.fromJson({'id': 1, 'name': 'x'}).membersLine, 'ما فيهاش حد لسه');
    });

    test('kinds carry the Arabic labels and API codes', () {
      expect(VoiceGroupKind.values.map((k) => k.code), ['with', 'against', 'mixed']);
      expect(VoiceGroupKind.values.map((k) => k.label), ['نلعب معاهم', 'نلعب ضدهم', 'نتقسم بيناتنا']);
      expect(VoiceGroupKind.fromCode('against'), VoiceGroupKind.against);
    });

    test('member plan: the whole set, then one call per non-empty side of a mixed group', () {
      final plain = groupMembersPlan(VoiceGroupKind.withUs, {3: null, 4: 'A'});
      expect(plain.memberIds, [3, 4]);
      expect(plain.sides, isEmpty);
      final mixed = groupMembersPlan(VoiceGroupKind.mixed, {3: 'A', 4: 'B', 5: null});
      expect(mixed.memberIds, [3, 4, 5]);
      expect(mixed.sides, [
        {
          'friend_ids': [3, 5],
          'side': 'A'
        },
        {
          'friend_ids': [4],
          'side': 'B'
        },
      ]);
      expect(groupMembersPlan(VoiceGroupKind.mixed, {3: 'A'}).sides.length, 1);
    });

    test('lists in any wrapping', () {
      expect(voiceList({'data': [{'id': 1}]}, VoiceFriend.fromJson).single.id, 1);
      expect(voiceList({'data': {'data': [{'id': 2}]}}, VoiceFriend.fromJson).single.id, 2);
      expect(voiceList([{'id': 3}], VoiceFriend.fromJson).single.id, 3);
      expect(voiceList(null, VoiceFriend.fromJson), isEmpty);
    });
  });

  group('booking «المجموعة»', () {
    test('the booking carries its linked group in either shape', () {
      expect(booking().groupId, isNull);
      expect(booking(group: 8).groupId, 8);
      expect(booking(group: {'id': 9, 'name': 'x'}).groupId, 9);
    });

    test('only for a match still to come that is not cancelled', () {
      final now = DateTime(2026, 11, 28, 22);
      expect(BookingGroupPicker.appliesTo(booking(date: '2026-11-28'), now: now), isTrue);
      expect(BookingGroupPicker.appliesTo(booking(date: '2026-11-27'), now: now), isFalse);
      expect(BookingGroupPicker.appliesTo(booking(status: 3), now: now), isFalse);
      expect(BookingGroupPicker.appliesTo(booking(date: ''), now: now), isFalse);
    });
  });

  group('VoiceApi parsing', () {
    test('tool results always go back to Gemini as an object', () {
      expect(VoiceApi.toolResponseOf({'ok': true, 'slots': []}), {'ok': true, 'slots': []});
      expect(VoiceApi.toolResponseOf({'ok': true, 'status': 'approved', 'data': {'id': 4}}), {'ok': true, 'status': 'approved', 'data': {'id': 4}},
          reason: 'forwarded unchanged');
      expect(VoiceApi.toolResponseOf([]), {'ok': true}, reason: 'PHP turns {} into []');
      expect(VoiceApi.toolResponseOf('done'), {'result': 'done'});
    });

    DioException refused(int status, Object? data) => DioException(
          requestOptions: RequestOptions(path: '/x'),
          response: Response(requestOptions: RequestOptions(path: '/x'), statusCode: status, data: data),
          type: DioExceptionType.badResponse,
        );

    test('refusals keep the server\'s Arabic message and its reason code', () {
      final f = VoiceApi.failureOf(refused(402, {'message': 'رصيدك ما يكفيش', 'reason': 'balance'}));
      expect(f.message, 'رصيدك ما يكفيش');
      expect(f.reason, 'balance');
      expect(f.status, 402);
      final g = VoiceApi.failureOf(refused(422, {'message': 'The given data was invalid.', 'errors': {'phone': ['الرقم غلط']}}));
      expect(g.message, 'الرقم غلط');
      final h = VoiceApi.failureOf(refused(500, {'message': 'Server Error'}));
      expect(h.message, contains('كابتن أيوب'));
      final i = VoiceApi.failureOf(refused(429, 'Too Many Attempts.'));
      expect(i.message, contains('بكرة'));
      final n = VoiceApi.failureOf(DioException(requestOptions: RequestOptions(path: '/x'), type: DioExceptionType.connectionError));
      expect(n.reason, 'network');
    });
  });
}
