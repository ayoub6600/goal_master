import 'package:goal_master/features/voice/voice_session_models.dart';

/// `GET api/user/voice/config` (SPEC §2): whether this player can call Captain Ayoub now, and what it costs.
class VoiceConfig {
  final bool enabled;
  final bool canCall;
  final String? reason;

  /// The server's machine reason when it sends one (`balance`, `daily_limit`, `not_allowed`, `disabled`).
  final String? reasonCode;
  final String voiceName;
  final String? avatarUrl;
  final int freeSeconds;
  final double pricePerMinute;
  final double balance;
  final int maxSecondsNow;
  final int callMaxSeconds;

  const VoiceConfig({
    this.enabled = false,
    this.canCall = false,
    this.reason,
    this.reasonCode,
    this.voiceName = 'كابتن أيوب',
    this.avatarUrl,
    this.freeSeconds = 60,
    this.pricePerMinute = 0,
    this.balance = 0,
    this.maxSecondsNow = 0,
    this.callMaxSeconds = 300,
  });

  /// The server sends `reason` as a machine code (`low_balance`, `not_allowed`…) and the Arabic sentence in `message`.
  factory VoiceConfig.fromJson(Object? json) {
    final j = voiceData(json);
    final rawReason = voiceStr(j['reason']), message = voiceStr(j['message']);
    return VoiceConfig(
      enabled: voiceBool(j['enabled']),
      canCall: voiceBool(j['can_call']),
      reason: _arabic(message) ? message : (_arabic(rawReason) ? rawReason : null),
      reasonCode: voiceStr(j['reason_code'] ?? j['code']) ?? (_arabic(rawReason) ? null : rawReason),
      voiceName: voiceStr(j['voice_name']) ?? 'كابتن أيوب',
      avatarUrl: voiceStr(j['avatar_url']),
      // Round 2: the free time is once a day, so the config says what is LEFT today (older servers: free_seconds).
      freeSeconds: voiceInt(j['free_seconds_left_today'] ?? j['free_seconds'], 60),
      pricePerMinute: voiceDouble(j['price_per_minute']),
      balance: voiceDouble(j['balance']),
      maxSecondsNow: voiceInt(j['max_seconds_now']),
      callMaxSeconds: voiceInt(j['call_max_seconds'], 300),
    );
  }

  /// «الدقيقة الأولى مجانًا، بعدها 0.25 د.ل/دقيقة».
  String get costLine => voiceCostLine(freeSeconds, pricePerMinute);

  /// The refusal is an empty wallet: the sheet offers «اشحن محفظتك».
  bool get needsTopUp {
    if (canCall) return false;
    const codes = {'balance', 'low_balance', 'insufficient_balance', 'wallet'};
    const others = {'off', 'not_allowed', 'user_daily_limit', 'global_daily_limit', 'daily_limit', 'disabled'};
    if (reasonCode != null && others.contains(reasonCode)) return false;
    if (reasonCode != null && codes.contains(reasonCode)) return true;
    final r = reason ?? '';
    if (r.contains('اشحن') || r.contains('رصيد') || r.contains('محفظ')) return true;
    return enabled && pricePerMinute > 0 && balance < pricePerMinute;
  }

  /// What the sheet says when [canCall] is false.
  String get refusal {
    if (reason != null) return reason!;
    if (!enabled) return 'مكالمات كابتن أيوب مش متاحة لحسابك توا.';
    if (needsTopUp) return 'رصيدك ما يكفيش للمكالمة، اشحن محفظتك وكلّم كابتن أيوب 📞';
    return 'ما تقدرش تكلّم كابتن أيوب توا، جرّب بعد شوية.';
  }

  /// «لحد 5 دقايق» for the call that can be made now.
  String? get lengthHint {
    final s = maxSecondsNow > 0 ? maxSecondsNow : 0;
    if (s <= 0) return null;
    final m = s ~/ 60;
    return m >= 1 ? 'المكالمة لحد $m ${m == 1 ? 'دقيقة' : m == 2 ? 'دقيقتين' : m <= 10 ? 'دقايق' : 'دقيقة'}' : 'المكالمة لحد $s ثانية';
  }
}

bool _arabic(String? t) => t != null && RegExp(r'[\u0600-\u06FF]').hasMatch(t);

/// «0.25» / «1» / «1.5» — LYD without trailing zeros.
String voiceMoney(double v) {
  final s = v.toStringAsFixed(3);
  return s.contains('.') ? s.replaceFirst(RegExp(r'\.?0+$'), '') : s;
}

/// «الدقيقة بـ 0.25 د.ل».
String voicePriceLine(double pricePerMinute) => 'الدقيقة بـ ${voiceMoney(pricePerMinute)} د.ل';

/// The cost line before and during a call. The free time is once per DAY (API.md «Round 2»), so [freeSecondsLeft] is
/// what is left of today's: «باقي لك اليوم 45 ث مجانًا، بعدها الدقيقة بـ 0.25 د.ل», or the price alone once it is used.
String voiceCostLine(int freeSecondsLeft, double pricePerMinute) {
  if (pricePerMinute <= 0) return freeSecondsLeft > 0 ? 'المكالمة مجانية' : '';
  final price = voicePriceLine(pricePerMinute);
  if (freeSecondsLeft <= 0) return price;
  return 'باقي لك اليوم $freeSecondsLeft ث مجانًا، بعدها $price';
}

// ---------------- «أصحابي وفرقي» ----------------

/// Libyan mobile numbers as the server stores them: 09xxxxxxxx (from +218 9…, 00218 9…, 218 9…, 9…).
String? normalizeLibyanPhone(String input) {
  // Arabic-Indic digits typed on an Arabic keyboard count as digits.
  const arabic = '٠١٢٣٤٥٦٧٨٩', persian = '۰۱۲۳۴۵۶۷۸۹';
  final mapped = input.split('').map((c) {
    final a = arabic.indexOf(c), p = persian.indexOf(c);
    return a >= 0 ? '$a' : (p >= 0 ? '$p' : c);
  }).join();
  var d = mapped.replaceAll(RegExp(r'[^0-9+]'), '');
  if (d.startsWith('+')) d = d.substring(1);
  if (d.startsWith('00')) d = d.substring(2);
  if (d.startsWith('218')) d = d.substring(3);
  if (d.startsWith('9') && d.length == 9) d = '0$d';
  return RegExp(r'^09[1-9]\d{7}$').hasMatch(d) ? d : null;
}

class VoiceFriend {
  final int id;
  final String name;
  final String phone;

  /// The friend uses the app (gets the match reminders as pushes).
  final bool onApp;

  const VoiceFriend({required this.id, required this.name, required this.phone, this.onApp = false});

  factory VoiceFriend.fromJson(Object? json) {
    final j = voiceMap(json);
    return VoiceFriend(
      id: voiceInt(j['id']),
      name: voiceStr(j['name']) ?? '',
      phone: voiceStr(j['phone']) ?? '',
      onApp: j['friend_user_id'] != null || voiceBool(j['on_app'] ?? j['is_app_user']),
    );
  }

  Map<String, dynamic> toJson() => {'name': name, 'phone': phone};
}

enum VoiceGroupKind {
  withUs('with', 'نلعب معاهم', 'أصحابك في نفس الفريق'),
  against('against', 'نلعب ضدهم', 'الفريق اللي تلعب ضده'),
  mixed('mixed', 'نتقسم بيناتنا', 'تتقسموا فريقين: أ و ب');

  const VoiceGroupKind(this.code, this.label, this.hint);

  final String code;
  final String label;
  final String hint;

  static VoiceGroupKind fromCode(Object? code) =>
      VoiceGroupKind.values.firstWhere((k) => k.code == '$code', orElse: () => VoiceGroupKind.withUs);
}

class VoiceGroupMember {
  final int friendId;
  final String name;
  final String phone;

  /// 'A' | 'B' in a mixed group, null otherwise.
  final String? side;

  const VoiceGroupMember({required this.friendId, this.name = '', this.phone = '', this.side});

  factory VoiceGroupMember.fromJson(Object? json) {
    final j = voiceMap(json);
    final friend = voiceMap(j['friend']);
    final side = voiceStr(j['side'] ?? voiceMap(j['pivot'])['side'])?.toUpperCase();
    return VoiceGroupMember(
      friendId: voiceInt(j['friend_id'] ?? friend['id'] ?? voiceMap(j['pivot'])['friend_id'] ?? j['id']),
      name: voiceStr(j['name'] ?? friend['name']) ?? '',
      phone: voiceStr(j['phone'] ?? friend['phone']) ?? '',
      side: side == 'A' || side == 'B' ? side : null,
    );
  }
}

class VoiceGroup {
  final int id;
  final String name;
  final VoiceGroupKind kind;
  final List<VoiceGroupMember> members;

  const VoiceGroup({required this.id, required this.name, required this.kind, this.members = const []});

  factory VoiceGroup.fromJson(Object? json) {
    final j = voiceMap(json);
    final raw = j['members'] ?? j['friends'];
    return VoiceGroup(
      id: voiceInt(j['id']),
      name: voiceStr(j['name']) ?? '',
      kind: VoiceGroupKind.fromCode(j['kind']),
      members: raw is List ? raw.map(VoiceGroupMember.fromJson).where((m) => m.friendId > 0).toList() : const [],
    );
  }

  List<VoiceGroupMember> side(String s) => members.where((m) => m.side == s).toList();

  /// «علي، محمد +2».
  String get membersLine {
    if (members.isEmpty) return 'ما فيهاش حد لسه';
    final names = members.map((m) => m.name).where((n) => n.isNotEmpty).toList();
    if (names.length <= 3) return names.join('، ');
    return '${names.take(3).join('، ')} +${names.length - 3}';
  }
}

/// The member set of a group as the server takes it: `PATCH groups/{id} {member_ids}` replaces the members (and
/// clears the sides of a non-mixed group), then for a mixed group one `POST groups/{id}/members {friend_ids, side}` per
/// non-empty side.
({List<int> memberIds, List<Map<String, dynamic>> sides}) groupMembersPlan(VoiceGroupKind kind, Map<int, String?> picked) {
  final ids = picked.keys.toList();
  if (kind != VoiceGroupKind.mixed) return (memberIds: ids, sides: const []);
  final a = [for (final e in picked.entries) if (e.value != 'B') e.key];
  final b = [for (final e in picked.entries) if (e.value == 'B') e.key];
  return (
    memberIds: ids,
    sides: [
      if (a.isNotEmpty) {'friend_ids': a, 'side': 'A'},
      if (b.isNotEmpty) {'friend_ids': b, 'side': 'B'},
    ],
  );
}

List<T> voiceList<T>(Object? json, T Function(Object?) parse, {String key = 'data'}) {
  Object? raw = json;
  if (raw is Map) raw = raw[key] ?? raw['items'];
  if (raw is Map) raw = raw['data'] ?? raw['items'];
  return raw is List ? raw.map(parse).toList() : <T>[];
}
