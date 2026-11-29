import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:goal_master/core/databases/api/api_consumer.dart';
import 'package:goal_master/core/databases/api/dio_consumer.dart';
import 'package:goal_master/core/services/service_locator.dart';
import 'package:goal_master/features/voice/live_protocol.dart';
import 'package:goal_master/features/voice/voice_backend.dart';
import 'package:goal_master/features/voice/voice_models.dart';
import 'package:goal_master/features/voice/voice_session_models.dart';

/// The paths of «كابتن أيوب على الخط» (SPEC §2), relative to the API base (`…/api/`).
class VoicePaths {
  static const prefix = 'user/voice';
  static const config = '$prefix/config';
  static const sessions = '$prefix/sessions';
  static String started(String id) => '$sessions/$id/started';
  static String tool(String id) => '$sessions/$id/tool';
  static String reconnect(String id) => '$sessions/$id/reconnect';
  static String end(String id) => '$sessions/$id/end';
  static const incoming = '$prefix/calls/incoming';
  static String answer(String id) => '$prefix/calls/$id/answer';
  static String decline(String id) => '$prefix/calls/$id/decline';
  static const friends = '$prefix/friends';
  static String friend(int id) => '$friends/$id';
  static const groups = '$prefix/groups';
  static String group(int id) => '$groups/$id';
  static String groupMembers(int id) => '$groups/$id/members';
  static String bookingGroup(int bookingId) => '$prefix/bookings/$bookingId/group';
}

/// Our server's side of the calls + the friends and groups. Every answer is read defensively (voiceData).
class VoiceApi implements VoiceCallBackend {
  VoiceApi([ApiConsumer? api]) : _api = api ?? getIt<DioConsumer>();

  final ApiConsumer _api;

  /// The Arabic message (and machine reason) of a refused request.
  static VoiceFailure failureOf(Object e) {
    if (e is DioException) {
      final data = e.response?.data;
      final status = e.response?.statusCode;
      if (data is Map) {
        bool arabic(String? t) => t != null && RegExp(r'[\u0600-\u06FF]').hasMatch(t);
        String? errors;
        if (data['errors'] is Map) {
          errors = (data['errors'] as Map).values.expand((v) => v is List ? v : [v]).map((v) => '$v').join('\n');
        }
        final rawReason = voiceStr(data['reason']);
        // `reason` is the Arabic sentence in config-style refusals, or a machine code.
        final text = [errors, voiceStr(data['message']), rawReason].firstWhere(arabic, orElse: () => null);
        final code = voiceStr(data['reason_code'] ?? data['code']) ?? (arabic(rawReason) ? null : rawReason);
        return VoiceFailure(text ?? _byStatus(status), reason: code, status: status);
      }
      if (e.type == DioExceptionType.connectionError || e.type == DioExceptionType.connectionTimeout) {
        return const VoiceFailure('ما فيش اتصال بالإنترنت، تأكد من الشبكة وجرّب مرة ثانية.', reason: 'network');
      }
      return VoiceFailure(_byStatus(status), status: status);
    }
    return const VoiceFailure('صار خطأ، جرّب مرة ثانية.');
  }

  static String _byStatus(int? status) {
    switch (status) {
      case 402:
        return 'رصيدك ما يكفيش للمكالمة، اشحن محفظتك 💳';
      case 403:
        return 'مكالمات كابتن أيوب مش متاحة لحسابك توا.';
      case 404:
        return 'الخدمة مش متاحة توا.';
      case 429:
        return 'وصلت لحد المكالمات اليوم، كلّم كابتن أيوب بكرة 😄';
      default:
        return 'ما قدرناش نوصلوا لكابتن أيوب توا، جرّب بعد شوية.';
    }
  }

  Future<VoiceResult<T>> _run<T>(Future<dynamic> Function() request, T? Function(dynamic) parse) async {
    try {
      final res = await request();
      final value = parse(res);
      if (value == null) return const VoiceResult.fail(VoiceFailure('صار خطأ، جرّب مرة ثانية.'));
      return VoiceResult.ok(value);
    } catch (e) {
      if (kDebugMode) debugPrint(redactSecrets('[voice] api: $e'));
      return VoiceResult.fail(failureOf(e));
    }
  }

  Future<VoiceResult<VoiceConfig>> config() => _run(() => _api.get(VoicePaths.config), VoiceConfig.fromJson);

  // ---------------- the call ----------------

  @override
  Future<VoiceResult<VoiceCallStart>> start(VoiceCallRequest request) => _run(
        () => _api.post(VoicePaths.sessions, isFormData: false, data: {
          'purpose': request.purpose,
          if (request.bookingId != null) 'booking_id': request.bookingId,
          if (request.branchId != null) 'branch_id': request.branchId,
          'platform': defaultTargetPlatform.name,
        }),
        VoiceCallStart.fromJson,
      );

  @override
  Future<VoiceResult<VoiceCallStart>> answer(String callId) =>
      _run(() => _api.post(VoicePaths.answer(callId), isFormData: false, data: <String, dynamic>{}), VoiceCallStart.fromJson);

  @override
  Future<VoiceResult<VoiceCallStart>> reconnect(String sessionId, {String? handle}) => _run(
        () => _api.post(VoicePaths.reconnect(sessionId), isFormData: false, data: {if (handle != null) 'handle': handle}),
        VoiceCallStart.fromJson,
      );

  @override
  Future<void> started(String sessionId) async {
    try {
      await _api.post(VoicePaths.started(sessionId), isFormData: false, data: <String, dynamic>{});
    } catch (_) {}
  }

  @override
  Future<Map<String, dynamic>> tool(String sessionId, String name, Map<String, dynamic> args) async {
    try {
      final res = await _api.post(VoicePaths.tool(sessionId), isFormData: false, data: {'name': name, 'args': args});
      return toolResponseOf(res);
    } catch (e) {
      final f = failureOf(e);
      return {'ok': false, 'error': 'The lookup failed (${f.status ?? 'network'}). Say you will check and try again.'};
    }
  }

  /// What goes back to Gemini as functionResponse.response. The server's body IS that object, forwarded unchanged;
  /// only a non-object (PHP may send `[]` for `{}`, HOWTO pitfall 1) is turned into one.
  static Map<String, dynamic> toolResponseOf(Object? res) {
    if (res is Map) return Map<String, dynamic>.from(res);
    if (res is List && res.isEmpty) return <String, dynamic>{'ok': true};
    return <String, dynamic>{'result': res};
  }

  @override
  Future<VoiceEndResult?> end(String sessionId,
      {required int clientSeconds, List<Map<String, dynamic>> usage = const [], List<Map<String, dynamic>> transcript = const []}) async {
    for (var attempt = 0; attempt < 3; attempt++) {
      try {
        final res = await _api.post(VoicePaths.end(sessionId),
            isFormData: false, data: {'client_seconds': clientSeconds, 'usage': usage, 'transcript': transcript});
        return VoiceEndResult.fromJson(res);
      } on DioException catch (e) {
        // 4xx: the server already settled it (or refuses); only a network problem is worth retrying.
        if (e.response != null) return null;
        await Future.delayed(Duration(seconds: 2 * (attempt + 1)));
      } catch (_) {
        return null;
      }
    }
    return null;
  }

  @override
  Future<void> decline(String callId, {bool timeout = false}) async {
    try {
      await _api.post(VoicePaths.decline(callId), isFormData: false, data: {'timeout': timeout});
    } catch (_) {}
  }

  @override
  Future<List<IncomingVoiceCall>> incoming() async {
    try {
      return IncomingVoiceCall.listFromJson(await _api.get(VoicePaths.incoming));
    } catch (_) {
      return const [];
    }
  }

  // ---------------- friends & groups ----------------

  Future<VoiceResult<List<VoiceFriend>>> friends() =>
      _run(() => _api.get(VoicePaths.friends), (r) => voiceList(r, VoiceFriend.fromJson).where((f) => f.id > 0).toList());

  Future<VoiceResult<VoiceFriend>> addFriend(String name, String phone) => _run(
      () => _api.post(VoicePaths.friends, isFormData: false, data: {'name': name, 'phone': phone}), (r) => VoiceFriend.fromJson(voiceData(r)));

  Future<VoiceResult<VoiceFriend>> updateFriend(int id, String name, String phone) => _run(
      () => _api.patch(VoicePaths.friend(id), isFormData: false, data: {'name': name, 'phone': phone}),
      (r) => VoiceFriend.fromJson(voiceData(r)));

  Future<VoiceResult<bool>> deleteFriend(int id) => _run(() => _api.delete(VoicePaths.friend(id)), (_) => true);

  Future<VoiceResult<List<VoiceGroup>>> groups() =>
      _run(() => _api.get(VoicePaths.groups), (r) => voiceList(r, VoiceGroup.fromJson).where((g) => g.id > 0).toList());

  Future<VoiceResult<VoiceGroup>> saveGroup({int? id, required String name, required VoiceGroupKind kind}) => _run(
        () => id == null
            ? _api.post(VoicePaths.groups, isFormData: false, data: {'name': name, 'kind': kind.code})
            : _api.patch(VoicePaths.group(id), isFormData: false, data: {'name': name, 'kind': kind.code}),
        (r) => VoiceGroup.fromJson(voiceData(r)),
      );

  /// [picked]: friend id → side ('A'/'B' for a mixed group, null otherwise).
  Future<VoiceResult<bool>> setMembers(int groupId, VoiceGroupKind kind, Map<int, String?> picked) => _run(() async {
        final plan = groupMembersPlan(kind, picked);
        await _api.patch(VoicePaths.group(groupId), isFormData: false, data: {'member_ids': plan.memberIds});
        for (final side in plan.sides) {
          await _api.post(VoicePaths.groupMembers(groupId), isFormData: false, data: side);
        }
        return true;
      }, (_) => true);

  Future<VoiceResult<bool>> deleteGroup(int id) => _run(() => _api.delete(VoicePaths.group(id)), (_) => true);

  /// `GET bookings/{id}/group` → `{group: {id, name, kind, remind_at} | null}`: the group id, or 0 when none.
  Future<VoiceResult<int>> bookingGroup(int bookingId) =>
      _run(() => _api.get(VoicePaths.bookingGroup(bookingId)), (r) => voiceInt(voiceMap(voiceMap(r)['group'] ?? voiceData(r)['group'])['id']));

  /// The group that plays this booking (null = none). Owner's own booking only (the server checks).
  Future<VoiceResult<bool>> linkBookingGroup(int bookingId, int? groupId) =>
      _run(() => _api.post(VoicePaths.bookingGroup(bookingId), isFormData: false, data: {'group_id': groupId}), (_) => true);
}
