import 'package:flutter/material.dart';
import 'package:goal_master/core/components/custom_failure_toast.dart';
import 'package:goal_master/core/components/custom_success_toast.dart';
import 'package:goal_master/core/styles/app_colors.dart';
import 'package:goal_master/features/booking/data/model/booking_history_response.dart';
import 'package:goal_master/features/voice/friends/friends_groups_view.dart';
import 'package:goal_master/features/voice/voice_api.dart';
import 'package:goal_master/features/voice/voice_models.dart';

/// «المجموعة» on the booking details: which of the player's groups plays this match. Captain Ayoub reminds the
/// owner and every member on the app 30 minutes before the start (`POST bookings/{id}/group`).
class BookingGroupPicker extends StatefulWidget {
  const BookingGroupPicker({super.key, required this.booking, this.api});

  final Booking booking;
  final VoiceApi? api;

  /// Only for a match still to come that is not cancelled.
  static bool appliesTo(Booking b, {DateTime? now}) {
    if (b.status == 3 || b.id <= 0) return false;
    final day = DateTime.tryParse(b.date);
    if (day == null) return false;
    final today = now ?? DateTime.now();
    return !DateTime(day.year, day.month, day.day).isBefore(DateTime(today.year, today.month, today.day));
  }

  @override
  State<BookingGroupPicker> createState() => _BookingGroupPickerState();
}

class _BookingGroupPickerState extends State<BookingGroupPicker> {
  late final VoiceApi _api = widget.api ?? VoiceApi();
  late int? _groupId = widget.booking.groupId;
  List<VoiceGroup> _groups = const [];
  bool _loaded = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final results = await Future.wait([_api.groups(), _api.bookingGroup(widget.booking.id)]);
    if (!mounted) return;
    final groups = results[0], linked = results[1];
    setState(() {
      _loaded = true;
      if (groups.ok) _groups = groups.data! as List<VoiceGroup>;
      if (linked.ok) {
        final id = linked.data! as int;
        _groupId = id > 0 ? id : null;
      }
    });
  }

  String get _current {
    if (_groupId == null) return 'بدون مجموعة';
    for (final g in _groups) {
      if (g.id == _groupId) return g.name;
    }
    return _loaded ? 'بدون مجموعة' : '…';
  }

  Future<void> _pick() async {
    final choice = await showModalBottomSheet<int>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: SafeArea(
          child: ListView(shrinkWrap: true, padding: const EdgeInsets.symmetric(vertical: 12), children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 4, 20, 8),
              child: Text('مين يلعب المباراة هذي؟', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            ),
            for (final g in _groups)
              ListTile(
                leading: Icon(g.id == _groupId ? Icons.radio_button_checked : Icons.radio_button_off, color: AppColors.primary),
                title: Text(g.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text('${g.kind.label} · ${g.membersLine}'),
                onTap: () => Navigator.pop(ctx, g.id),
              ),
            ListTile(
              leading: Icon(_groupId == null ? Icons.radio_button_checked : Icons.radio_button_off, color: AppColors.fontColor),
              title: const Text('بدون مجموعة'),
              onTap: () => Navigator.pop(ctx, 0),
            ),
            const Divider(),
            ListTile(
              leading: Icon(Icons.group_add_rounded, color: AppColors.primary),
              title: const Text('أصحابي وفرقي'),
              subtitle: const Text('زيد أصحاب ودير فرقة جديدة'),
              onTap: () => Navigator.pop(ctx, -1),
            ),
          ]),
        ),
      ),
    );
    if (choice == null || !mounted) return;
    if (choice == -1) {
      await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const FriendsGroupsView()));
      if (mounted) await _load();
      return;
    }
    final groupId = choice == 0 ? null : choice;
    if (groupId == _groupId) return;
    setState(() => _saving = true);
    final res = await _api.linkBookingGroup(widget.booking.id, groupId);
    if (!mounted) return;
    setState(() {
      _saving = false;
      if (res.ok) _groupId = groupId;
    });
    if (res.ok) {
      showCustomSuccessToast(groupId == null ? 'تم فك المجموعة من الحجز' : 'تمام! كابتن أيوب يفكّر الفرقة قبل المباراة بـ30 دقيقة ⏰');
    } else {
      showCustomFailureToast(res.failure!.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
      child: Material(
        color: AppColors.primaryBlueLight2,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: _saving ? null : _pick,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(children: [
              Icon(Icons.groups_rounded, color: AppColors.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('المجموعة', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                  const SizedBox(height: 2),
                  Text(_groups.isEmpty && _loaded && _groupId == null ? 'اربط فرقتك بالحجز وكابتن أيوب يفكّرهم ⚽' : _current,
                      style: TextStyle(color: AppColors.fontColor, fontSize: 13)),
                ]),
              ),
              _saving
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : Icon(Icons.chevron_left_rounded, color: AppColors.primary),
            ]),
          ),
        ),
      ),
    );
  }
}
