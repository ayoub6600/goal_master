import 'dart:async';

import 'package:flutter/material.dart';
import 'package:goal_master/core/routing/app_router.dart';
import 'package:goal_master/core/routing/routes_keys.dart';
import 'package:goal_master/features/assistant/data/assistant_avatar_cache.dart';
import 'package:goal_master/features/voice/voice_api.dart';
import 'package:goal_master/features/voice/voice_call_controller.dart';
import 'package:goal_master/features/voice/voice_call_screen.dart';
import 'package:goal_master/features/voice/voice_models.dart';
import 'package:goal_master/features/voice/voice_session_models.dart';

/// The 📞 in Captain Ayoub's chat header and in «خدمة العملاء»: back to the call when one is on, else the
/// call sheet (cost line, or why he can't be called now). Hidden when calls are off for this account
/// (`enabled: false` — switched off, or not on the allowlist), per API.md §2.
class VoiceCallButton extends StatefulWidget {
  const VoiceCallButton({super.key, this.bookingId, this.color = Colors.white});

  final int? bookingId;
  final Color color;

  /// The last `enabled` read from `GET config` (null = unknown: the button shows), kept for a few minutes.
  static final ValueNotifier<bool?> enabled = ValueNotifier(null);
  static DateTime? _checkedAt;

  /// Re-reads `enabled` at most every 3 minutes; a failed read leaves the button as it was.
  static Future<void> refresh({VoiceApi? api}) async {
    final now = DateTime.now();
    if (_checkedAt != null && now.difference(_checkedAt!) < const Duration(minutes: 3)) return;
    _checkedAt = now;
    try {
      final res = await (api ?? VoiceApi()).config();
      if (res.ok) enabled.value = res.data!.enabled;
    } catch (_) {
      // no API in this context (tests) / offline: keep the button
    }
  }

  @override
  State<VoiceCallButton> createState() => _VoiceCallButtonState();
}

class _VoiceCallButtonState extends State<VoiceCallButton> {
  @override
  void initState() {
    super.initState();
    VoiceCallButton.refresh();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool?>(
      valueListenable: VoiceCallButton.enabled,
      builder: (context, enabled, _) => ValueListenableBuilder<VoiceCallController?>(
        valueListenable: VoiceCallController.active,
        builder: (context, call, _) {
          final onCall = call != null && call.isOn;
          if (enabled == false && !onCall) return const SizedBox.shrink();
          return IconButton(
            tooltip: 'كلّم كابتن أيوب',
            onPressed: () => startCaptainCall(context, bookingId: widget.bookingId),
            icon: Icon(onCall ? Icons.phone_in_talk_rounded : Icons.call_rounded, color: widget.color),
          );
        },
      ),
    );
  }
}

/// Opens the running call, or the sheet that checks `GET voice/config` before calling.
Future<void> startCaptainCall(BuildContext context, {int? bookingId}) async {
  final nav = parentKey.currentState ?? Navigator.of(context);
  final current = VoiceCallController.active.value;
  if (current != null && current.isOn) {
    await openVoiceCallScreen(nav, current);
    return;
  }
  final go = await showModalBottomSheet<VoiceConfig>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => const VoiceCallSheet(),
  );
  if (go == null) return;
  final avatar = go.avatarUrl ?? AssistantAvatarCache.read().avatarUrl;
  final call = VoiceCallController.begin(
    VoiceCallRequest(purpose: 'support', bookingId: bookingId, name: go.voiceName, avatarUrl: avatar),
    backend: VoiceApi(),
  );
  unawaited(openVoiceCallScreen(nav, call));
}

/// «كلّم كابتن أيوب»: the price before the call (first minute free, then X LYD/min), or the refusal with its way out.
class VoiceCallSheet extends StatefulWidget {
  const VoiceCallSheet({super.key, this.api});

  final VoiceApi? api;

  @override
  State<VoiceCallSheet> createState() => _VoiceCallSheetState();
}

class _VoiceCallSheetState extends State<VoiceCallSheet> {
  VoiceConfig? _config;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _error = null;
      _config = null;
    });
    final res = await (widget.api ?? VoiceApi()).config();
    if (!mounted) return;
    setState(() {
      if (res.ok) {
        _config = res.data;
        VoiceCallButton.enabled.value = res.data!.enabled;
      } else {
        _error = res.failure!.message;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final cfg = _config;
    final avatar = cfg?.avatarUrl ?? AssistantAvatarCache.read().avatarUrl;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [VoiceCallColors.top, VoiceCallColors.bottom]),
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        padding: EdgeInsets.fromLTRB(24, 14, 24, 24 + MediaQuery.of(context).padding.bottom),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 42, height: 4, decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(4))),
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.all(4),
            decoration: const BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(colors: [VoiceCallColors.accent, VoiceCallColors.gold])),
            child: VoiceAvatar(url: avatar, size: 92),
          ),
          const SizedBox(height: 12),
          Text(cfg?.voiceName ?? 'كابتن أيوب', style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          const Text('على الخط ⚽ احجز، اسأل، وخليه يفكرك قبل المباراة', textAlign: TextAlign.center, style: TextStyle(color: Colors.white70, fontSize: 14)),
          const SizedBox(height: 18),
          if (cfg == null && _error == null) const Padding(padding: EdgeInsets.all(18), child: CircularProgressIndicator(color: VoiceCallColors.accent)),
          if (_error != null) ...[
            Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFFFFC7A8), fontSize: 15, height: 1.4)),
            const SizedBox(height: 14),
            _SheetButton(label: 'جرّب مرة ثانية', icon: Icons.refresh_rounded, onTap: _load, outlined: true),
          ],
          if (cfg != null) ..._body(cfg),
        ]),
      ),
    );
  }

  List<Widget> _body(VoiceConfig cfg) {
    final cost = cfg.costLine;
    return [
      if (cost.isNotEmpty)
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(color: Colors.white.withValues(alpha: .08), borderRadius: BorderRadius.circular(16)),
          child: Column(children: [
            Text(cost, textAlign: TextAlign.center, style: const TextStyle(color: VoiceCallColors.gold, fontSize: 16, fontWeight: FontWeight.w700)),
            if (cfg.pricePerMinute > 0) ...[
              const SizedBox(height: 4),
              Text('رصيدك ${voiceMoney(cfg.balance)} د.ل${cfg.canCall && cfg.lengthHint != null ? ' · ${cfg.lengthHint}' : ''}',
                  textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70, fontSize: 13)),
            ],
          ]),
        ),
      const SizedBox(height: 16),
      if (cfg.canCall)
        _SheetButton(label: 'اتصل الآن', icon: Icons.call_rounded, onTap: () => Navigator.of(context).pop(cfg))
      else ...[
        Text(cfg.refusal, textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFFFFC7A8), fontSize: 15, height: 1.4)),
        const SizedBox(height: 14),
        if (cfg.needsTopUp)
          _SheetButton(
            label: 'اشحن محفظتك',
            icon: Icons.account_balance_wallet_rounded,
            onTap: () {
              Navigator.of(context).pop();
              AppRouter.router.push(RoutesKeys.kCard);
            },
          )
        else
          _SheetButton(label: 'تمام', icon: Icons.check_rounded, onTap: () => Navigator.of(context).pop(), outlined: true),
      ],
    ];
  }
}

class _SheetButton extends StatelessWidget {
  const _SheetButton({required this.label, required this.icon, required this.onTap, this.outlined = false});

  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final bool outlined;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 52,
      child: outlined
          ? OutlinedButton.icon(
              onPressed: onTap,
              icon: Icon(icon, color: Colors.white),
              label: Text(label, style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700)),
              style: OutlinedButton.styleFrom(side: const BorderSide(color: Colors.white38), shape: const StadiumBorder()),
            )
          : FilledButton.icon(
              onPressed: onTap,
              icon: Icon(icon),
              label: Text(label, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              style: FilledButton.styleFrom(backgroundColor: VoiceCallColors.answer, foregroundColor: Colors.white, shape: const StadiumBorder()),
            ),
    );
  }
}
