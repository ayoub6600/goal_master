import 'package:flutter/material.dart';
import 'package:goal_master/core/components/custom_failure_toast.dart';
import 'package:goal_master/core/components/custom_success_toast.dart';
import 'package:goal_master/core/styles/app_colors.dart';
import 'package:goal_master/features/voice/friends/friends_groups_store.dart';
import 'package:goal_master/features/voice/voice_models.dart';

/// «أصحابي وفرقي»: friends by name + phone, and groups (نلعب معاهم / نلعب ضدهم / نتقسم بيناتنا) that a booking
/// can be linked to, so Captain Ayoub reminds everyone 30 minutes before the match.
class FriendsGroupsView extends StatefulWidget {
  const FriendsGroupsView({super.key, this.store});

  final FriendsGroupsStore? store;

  @override
  State<FriendsGroupsView> createState() => _FriendsGroupsViewState();
}

class _FriendsGroupsViewState extends State<FriendsGroupsView> with SingleTickerProviderStateMixin {
  late final FriendsGroupsStore store = widget.store ?? FriendsGroupsStore();
  late final TabController _tabs = TabController(length: 2, vsync: this)..addListener(() => setState(() {}));

  @override
  void initState() {
    super.initState();
    store.load();
  }

  @override
  void dispose() {
    _tabs.dispose();
    if (widget.store == null) store.dispose();
    super.dispose();
  }

  Future<void> _editFriend([VoiceFriend? friend]) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => FriendFormSheet(store: store, friend: friend),
    );
    if (saved == true) showCustomSuccessToast(friend == null ? 'تمت إضافة صاحبك 👌' : 'تم الحفظ');
  }

  Future<void> _deleteFriend(VoiceFriend f) async {
    final ok = await _confirm('تحذف ${f.name}؟', 'يتشال من أصحابك ومن كل فرقك.');
    if (ok != true) return;
    final err = await store.deleteFriend(f.id);
    if (err != null) showCustomFailureToast(err);
  }

  Future<void> _editGroup([VoiceGroup? group]) async {
    if (store.friends.isEmpty) {
      showCustomFailureToast('زيد أصحابك الأول، بعدين دير منهم فرقة');
      _tabs.animateTo(0);
      return;
    }
    final saved = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => GroupEditorView(store: store, group: group)));
    if (saved == true) showCustomSuccessToast(group == null ? 'الفرقة جاهزة ⚽' : 'تم الحفظ');
  }

  Future<void> _deleteGroup(VoiceGroup g) async {
    final ok = await _confirm('تحذف فرقة «${g.name}»؟', 'الحجوزات المربوطة بيها ما يوصلهاش تذكير.');
    if (ok != true) return;
    final err = await store.deleteGroup(g.id);
    if (err != null) showCustomFailureToast(err);
  }

  Future<bool?> _confirm(String title, String body) => showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(title),
          content: Text(body),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('لا')),
            TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('احذف', style: TextStyle(color: AppColors.errorRed))),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          title: const Text('أصحابي وفرقي'),
          bottom: TabBar(
            controller: _tabs,
            indicatorColor: Colors.white,
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white70,
            tabs: const [Tab(text: 'أصحابي'), Tab(text: 'فرقي')],
          ),
        ),
        floatingActionButton: FloatingActionButton.extended(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          onPressed: () => _tabs.index == 0 ? _editFriend() : _editGroup(),
          icon: Icon(_tabs.index == 0 ? Icons.person_add_alt_1_rounded : Icons.group_add_rounded),
          label: Text(_tabs.index == 0 ? 'إضافة صاحب' : 'فرقة جديدة'),
        ),
        body: ListenableBuilder(
          listenable: store,
          builder: (context, _) {
            if (store.loading && store.friends.isEmpty && store.groups.isEmpty) {
              return const Center(child: CircularProgressIndicator());
            }
            return TabBarView(controller: _tabs, children: [
              RefreshIndicator(onRefresh: store.load, child: _friendsList()),
              RefreshIndicator(onRefresh: store.load, child: _groupsList()),
            ]);
          },
        ),
      ),
    );
  }

  Widget _empty(IconData icon, String title, String body) => ListView(children: [
        const SizedBox(height: 80),
        Icon(icon, size: 64, color: AppColors.primary.withValues(alpha: .5)),
        const SizedBox(height: 12),
        Text(title, textAlign: TextAlign.center, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: Text(store.error ?? body, textAlign: TextAlign.center, style: TextStyle(color: AppColors.fontColor, height: 1.5)),
        ),
      ]);

  Widget _friendsList() {
    if (store.friends.isEmpty) {
      return _empty(Icons.people_alt_rounded, 'ما عندكش أصحاب لسه',
          'زيد أصحابك بالاسم والرقم، وكابتن أيوب يفكّرهم بالمباراة قبل 30 دقيقة ⚽\nتقدر تقوله في المكالمة: «زيد علي 091…»');
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
      itemCount: store.friends.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (_, i) {
        final f = store.friends[i];
        return Card(
          elevation: 0,
          color: AppColors.inactive3,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          child: ListTile(
            leading: CircleAvatar(
              backgroundColor: AppColors.primaryBlueLight2,
              child: Text(f.name.isEmpty ? '?' : f.name.characters.first, style: TextStyle(color: AppColors.primary, fontWeight: FontWeight.w700)),
            ),
            title: Text(f.name, style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text(f.phone, textDirection: TextDirection.ltr, textAlign: TextAlign.right),
            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
              if (f.onApp)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(color: AppColors.primaryBlueLight2, borderRadius: BorderRadius.circular(20)),
                  child: Text('على التطبيق', style: TextStyle(color: AppColors.primary, fontSize: 11, fontWeight: FontWeight.w600)),
                ),
              PopupMenuButton<String>(
                onSelected: (v) => v == 'edit' ? _editFriend(f) : _deleteFriend(f),
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'edit', child: Text('تعديل')),
                  PopupMenuItem(value: 'delete', child: Text('حذف', style: TextStyle(color: AppColors.errorRed))),
                ],
              ),
            ]),
            onTap: () => _editFriend(f),
          ),
        );
      },
    );
  }

  Widget _groupsList() {
    if (store.groups.isEmpty) {
      return _empty(Icons.groups_rounded, 'ما عندكش فرق لسه',
          'دير فرقة من أصحابك: نلعب معاهم، نلعب ضدهم، ولا نتقسم بيناتنا.\nبعدها اربطها بالحجز من تفاصيل الحجز.');
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
      itemCount: store.groups.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (_, i) {
        final g = store.groups[i];
        return Card(
          elevation: 0,
          color: AppColors.inactive3,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            leading: CircleAvatar(backgroundColor: AppColors.primary, child: Icon(_kindIcon(g.kind), color: Colors.white)),
            title: Row(children: [
              Flexible(child: Text(g.name, style: const TextStyle(fontWeight: FontWeight.w700), overflow: TextOverflow.ellipsis)),
              const SizedBox(width: 8),
              KindChip(kind: g.kind),
            ]),
            subtitle: Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(g.kind == VoiceGroupKind.mixed && g.members.isNotEmpty ? 'أ: ${g.side('A').length} · ب: ${g.side('B').length}  —  ${g.membersLine}' : g.membersLine),
            ),
            trailing: PopupMenuButton<String>(
              onSelected: (v) => v == 'edit' ? _editGroup(g) : _deleteGroup(g),
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'edit', child: Text('تعديل')),
                PopupMenuItem(value: 'delete', child: Text('حذف', style: TextStyle(color: AppColors.errorRed))),
              ],
            ),
            onTap: () => _editGroup(g),
          ),
        );
      },
    );
  }
}

IconData _kindIcon(VoiceGroupKind k) => switch (k) {
      VoiceGroupKind.withUs => Icons.handshake_rounded,
      VoiceGroupKind.against => Icons.sports_kabaddi_rounded,
      VoiceGroupKind.mixed => Icons.compare_arrows_rounded,
    };

class KindChip extends StatelessWidget {
  const KindChip({super.key, required this.kind});

  final VoiceGroupKind kind;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(color: AppColors.primaryBlueLight2, borderRadius: BorderRadius.circular(20)),
        child: Text(kind.label, style: TextStyle(color: AppColors.primary, fontSize: 11, fontWeight: FontWeight.w600)),
      );
}

/// Add / edit one friend: name + Libyan phone.
class FriendFormSheet extends StatefulWidget {
  const FriendFormSheet({super.key, required this.store, this.friend});

  final FriendsGroupsStore store;
  final VoiceFriend? friend;

  @override
  State<FriendFormSheet> createState() => _FriendFormSheetState();
}

class _FriendFormSheetState extends State<FriendFormSheet> {
  late final _name = TextEditingController(text: widget.friend?.name ?? '');
  late final _phone = TextEditingController(text: widget.friend?.phone ?? '');
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    final err = await widget.store.saveFriend(id: widget.friend?.id, name: _name.text, phone: _phone.text);
    if (!mounted) return;
    if (err == null) {
      Navigator.of(context).pop(true);
    } else {
      setState(() {
        _saving = false;
        _error = err;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(widget.friend == null ? 'صاحب جديد' : 'تعديل ${widget.friend!.name}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
          const SizedBox(height: 16),
          TextField(
            controller: _name,
            maxLength: 40,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(labelText: 'الاسم', border: OutlineInputBorder(), prefixIcon: Icon(Icons.person_rounded)),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _phone,
            keyboardType: TextInputType.phone,
            textDirection: TextDirection.ltr,
            onSubmitted: (_) => _save(),
            decoration: const InputDecoration(labelText: 'رقم الهاتف', hintText: '09xxxxxxxx', border: OutlineInputBorder(), prefixIcon: Icon(Icons.phone_rounded)),
          ),
          if (_error != null) ...[
            const SizedBox(height: 10),
            Text(_error!, style: const TextStyle(color: AppColors.errorRed)),
          ],
          const SizedBox(height: 16),
          SizedBox(
            height: 50,
            child: FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppColors.primary, shape: const StadiumBorder()),
              onPressed: _saving ? null : _save,
              child: _saving
                  ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Text('حفظ', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            ),
          ),
        ]),
      ),
    );
  }
}

/// A group: its name, its kind, and which friends are in it (and on which side, for «نتقسم بيناتنا»).
class GroupEditorView extends StatefulWidget {
  const GroupEditorView({super.key, required this.store, this.group});

  final FriendsGroupsStore store;
  final VoiceGroup? group;

  @override
  State<GroupEditorView> createState() => _GroupEditorViewState();
}

class _GroupEditorViewState extends State<GroupEditorView> {
  late final _name = TextEditingController(text: widget.group?.name ?? '');
  late VoiceGroupKind _kind = widget.group?.kind ?? VoiceGroupKind.withUs;
  late final Map<int, String?> _picked = {for (final m in widget.group?.members ?? const <VoiceGroupMember>[]) m.friendId: m.side};
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _toggle(int friendId, bool on) => setState(() {
        if (on) {
          // New members of a mixed group alternate between the sides.
          final a = _picked.values.where((s) => s != 'B').length, b = _picked.values.where((s) => s == 'B').length;
          _picked[friendId] = _kind == VoiceGroupKind.mixed ? (a <= b ? 'A' : 'B') : null;
        } else {
          _picked.remove(friendId);
        }
      });

  void _setKind(VoiceGroupKind k) => setState(() {
        _kind = k;
        var i = 0;
        for (final id in _picked.keys.toList()) {
          _picked[id] = k == VoiceGroupKind.mixed ? (_picked[id] ?? ((i++).isEven ? 'A' : 'B')) : null;
        }
      });

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    final err = await widget.store.saveGroup(id: widget.group?.id, name: _name.text, kind: _kind, picked: Map.of(_picked));
    if (!mounted) return;
    if (err == null) {
      Navigator.of(context).pop(true);
    } else {
      setState(() {
        _saving = false;
        _error = err;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final friends = widget.store.friends;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          title: Text(widget.group == null ? 'فرقة جديدة' : 'تعديل الفرقة'),
        ),
        body: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 110), children: [
          TextField(
            controller: _name,
            maxLength: 40,
            decoration: const InputDecoration(labelText: 'اسم الفرقة', hintText: 'مثلاً: شلة الخميس', border: OutlineInputBorder()),
          ),
          const SizedBox(height: 8),
          const Text('نوع الفرقة', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
          const SizedBox(height: 8),
          for (final k in VoiceGroupKind.values)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => _setKind(k),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: _kind == k ? AppColors.primary : AppColors.inactive4, width: _kind == k ? 2 : 1),
                    color: _kind == k ? AppColors.primaryBlueLight2 : null,
                  ),
                  child: Row(children: [
                    Icon(_kindIcon(k), color: AppColors.primary),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(k.label, style: const TextStyle(fontWeight: FontWeight.w700)),
                        Text(k.hint, style: TextStyle(color: AppColors.fontColor, fontSize: 12)),
                      ]),
                    ),
                    if (_kind == k) Icon(Icons.check_circle_rounded, color: AppColors.primary),
                  ]),
                ),
              ),
            ),
          const SizedBox(height: 8),
          Text(_kind == VoiceGroupKind.mixed ? 'الأصحاب والفريق (أ / ب)' : 'الأصحاب', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
          const SizedBox(height: 4),
          for (final f in friends)
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              activeColor: AppColors.primary,
              value: _picked.containsKey(f.id),
              onChanged: (on) => _toggle(f.id, on == true),
              title: Text(f.name),
              subtitle: Text(f.phone, textDirection: TextDirection.ltr, textAlign: TextAlign.right),
              secondary: _kind == VoiceGroupKind.mixed && _picked.containsKey(f.id)
                  ? SegmentedButton<String>(
                      showSelectedIcon: false,
                      segments: const [ButtonSegment(value: 'A', label: Text('أ')), ButtonSegment(value: 'B', label: Text('ب'))],
                      selected: {_picked[f.id] ?? 'A'},
                      onSelectionChanged: (s) => setState(() => _picked[f.id] = s.first),
                    )
                  : null,
            ),
          if (_error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_error!, style: const TextStyle(color: AppColors.errorRed))),
        ]),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: SizedBox(
              height: 52,
              child: FilledButton(
                style: FilledButton.styleFrom(backgroundColor: AppColors.primary, shape: const StadiumBorder()),
                onPressed: _saving ? null : _save,
                child: _saving
                    ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : Text('حفظ (${_picked.length})', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
