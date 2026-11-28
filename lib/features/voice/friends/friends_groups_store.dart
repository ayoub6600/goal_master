import 'package:flutter/foundation.dart';
import 'package:goal_master/features/voice/voice_api.dart';
import 'package:goal_master/features/voice/voice_backend.dart';
import 'package:goal_master/features/voice/voice_models.dart';

/// The player's friends (name + phone) and groups (with / against / mixed), as the «أصحابي وفرقي» screen shows them.
/// Captain Ayoub reads the same lists on a call (list_friends, make_group, link_group).
class FriendsGroupsStore extends ChangeNotifier {
  FriendsGroupsStore([VoiceApi? api]) : _api = api ?? VoiceApi();

  final VoiceApi _api;

  List<VoiceFriend> friends = const [];
  List<VoiceGroup> groups = const [];
  bool loading = false;
  String? error;

  VoiceFriend? friendById(int id) {
    for (final f in friends) {
      if (f.id == id) return f;
    }
    return null;
  }

  Future<void> load() async {
    loading = true;
    error = null;
    notifyListeners();
    final results = await Future.wait([_api.friends(), _api.groups()]);
    final f = results[0] as VoiceResult<List<VoiceFriend>>, g = results[1] as VoiceResult<List<VoiceGroup>>;
    if (f.ok) friends = f.data!;
    if (g.ok) groups = g.data!;
    error = f.failure?.message ?? g.failure?.message;
    loading = false;
    notifyListeners();
  }

  /// Null = saved; else the Arabic reason (validation or the server's).
  Future<String?> saveFriend({int? id, required String name, required String phone}) async {
    final n = name.trim();
    if (n.isEmpty) return 'اكتب اسم صاحبك';
    if (n.length > 40) return 'الاسم طويل، خليه أقل من 40 حرف';
    final p = normalizeLibyanPhone(phone);
    if (p == null) return 'الرقم لازم يكون رقم ليبي صحيح، مثلاً 0912345678';
    if (friends.any((f) => f.phone == p && f.id != id)) return 'الرقم هذا موجود عندك في أصحابك';
    final res = id == null ? await _api.addFriend(n, p) : await _api.updateFriend(id, n, p);
    if (!res.ok) return res.failure!.message;
    await load();
    return null;
  }

  Future<String?> deleteFriend(int id) async {
    final res = await _api.deleteFriend(id);
    if (!res.ok) return res.failure!.message;
    friends = friends.where((f) => f.id != id).toList();
    notifyListeners();
    await load();
    return null;
  }

  /// [picked]: friend id → side ('A'/'B' in a mixed group). Null = saved.
  Future<String?> saveGroup({int? id, required String name, required VoiceGroupKind kind, required Map<int, String?> picked}) async {
    final n = name.trim();
    if (n.isEmpty) return 'سمّي الفرقة';
    if (n.length > 40) return 'الاسم طويل، خليه أقل من 40 حرف';
    if (kind == VoiceGroupKind.mixed && picked.isNotEmpty && picked.values.every((s) => s == picked.values.first)) {
      return 'وزّع الأصحاب على الفريقين أ و ب';
    }
    final saved = await _api.saveGroup(id: id, name: n, kind: kind);
    if (!saved.ok) return saved.failure!.message;
    final groupId = id ?? saved.data!.id;
    if (groupId <= 0) return 'صار خطأ، جرّب مرة ثانية.';
    final members = await _api.setMembers(groupId, kind, picked);
    if (!members.ok) return members.failure!.message;
    await load();
    return null;
  }

  Future<String?> deleteGroup(int id) async {
    final res = await _api.deleteGroup(id);
    if (!res.ok) return res.failure!.message;
    groups = groups.where((g) => g.id != id).toList();
    notifyListeners();
    await load();
    return null;
  }
}
