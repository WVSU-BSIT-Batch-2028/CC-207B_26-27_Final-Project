import 'dart:async';
import 'dart:ui' show ImageFilter;
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../widgets/icons.dart';
import '../../../widgets/page_header.dart';
import '../../../data/account_content.dart';
import '../../../app/theme.dart';
import '../../../widgets/element_design.dart' show AppCheckbox;

const double kAccountMaxWidth = 560;
const Color _kPink = Color(0xFFFBE9F5);

/* -------------------------------------------------------------------- Icons */

String _s(String inner) =>
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="#000" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">$inner</svg>';

/// Extra icons for the Account section (same style as [Ic]).
class AcIc {
  static final String bell = _s('<path d="M6 16v-5a6 6 0 0 1 12 0v5l1.5 2h-15z"/><path d="M10 21a2 2 0 0 0 4 0"/>');
  static final String bellOff = _s(
      '<path d="M6 16v-5a6 6 0 0 1 9-5.2M18 11v5l1.5 2H8"/><path d="M10 21a2 2 0 0 0 4 0"/><path d="M3 3l18 18"/>');
  static final String feedback = _s('<path d="M4 5h16v11H9l-5 4z"/><path d="M8 9.5h8M8 12.5h5"/>');
  static final String trash =
      _s('<path d="M4 7h16M9 7V4h6v3M6 7l1 13h10l1-13"/><path d="M10 11v6M14 11v6"/>');
  static final String book = _s(
      '<path d="M4 5.5C4 4.7 4.7 4 5.5 4H11v16H5.5C4.7 20 4 19.3 4 18.5z"/><path d="M20 5.5c0-.8-.7-1.5-1.5-1.5H13v16h5.5c.8 0 1.5-.7 1.5-1.5z"/>');
  static final String faq = _s(
      '<circle cx="12" cy="12" r="9"/><path d="M9.6 9.5a2.5 2.5 0 1 1 3.6 2.2c-.8.5-1.2 1-1.2 1.8"/><path d="M12 17h.01"/>');
  static final String support = _s(
      '<path d="M4 13v-1a8 8 0 0 1 16 0v1"/><rect x="3" y="13" width="4" height="6" rx="1.5"/><rect x="17" y="13" width="4" height="6" rx="1.5"/><path d="M19 19c0 1.5-2 2.5-5 2.5"/>');
  static final String info = _s('<circle cx="12" cy="12" r="9"/><path d="M12 11v5M12 8h.01"/>');
  static final String logout = _s('<path d="M10 4H5v16h5"/><path d="M15 8l4 4-4 4M19 12H9"/>');
  static final String chevron = _s('<path d="m6 9 6 6 6-6"/>');
  static final String edit = _s('<path d="M4 20h4L19 9l-4-4L4 16z"/><path d="M13.5 6.5l4 4"/>');
  static final String lock =
      _s('<rect x="5" y="11" width="14" height="9" rx="2"/><path d="M8 11V8a4 4 0 0 1 8 0v3"/>');
  static final String warning = _s('<path d="M12 4 2.5 20h19z"/><path d="M12 10v5M12 17.5h.01"/>');
  static final String shield = _s('<path d="M12 3l8 3v6c0 4.5-3.2 8-8 9-4.8-1-8-4.5-8-9V6z"/><path d="M9 12l2 2 4-4"/>');
  static final String question = _s(
      '<circle cx="12" cy="12" r="9"/><path d="M9.6 9.5a2.5 2.5 0 1 1 3.6 2.2c-.8.5-1.2 1-1.2 1.8"/><path d="M12 17h.01"/>');

  /// Maps the icon keys used in account_content.dart to SVGs.
  static String byKey(String key) => switch (key) {
        'bell' => bell,
        'feedback' => feedback,
        'trash' => trash,
        'book' => book,
        'faq' => faq,
        'support' => support,
        'info' => info,
        _ => info,
      };
}

/* --------------------------------------------------------------------- Scope */

/// Who is using the Account section (profile + guest/registered), available to every Account page.
class AccountScope extends InheritedWidget {
  const AccountScope({super.key, required this.user, required this.type, required super.child});
  final AccountUser user;
  final AccountType type;

  bool get isGuest => type == AccountType.guest;

  static AccountScope of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AccountScope>();
    assert(scope != null, 'AccountScope not found. Account pages must be built inside AccountFlow.');
    return scope!;
  }

  @override
  bool updateShouldNotify(AccountScope old) => user != old.user || type != old.type;
}

/* ------------------------------------------------------------------- Layout */

/// Light pink header: back + label, heading, then the subtitle (or Welcome message).
class AccountHeader extends StatelessWidget {
  const AccountHeader({
    super.key,
    required this.backLabel,
    required this.title,
    required this.subtitle,
    this.onBack,
  });
  final String backLabel;
  final String title;
  final String subtitle;

  /// Null on the Account tab itself: it shows just the TARA ILO label.
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) => PageHeader(
        title: title,
        subtitle: subtitle,
        label: onBack == null ? 'TARA ILO' : backLabel,
        background: _kPink,
        accent: AppColors.pur,
        titleColor: AppColors.deep,
        onBack: onBack,
      );
}

/// Page frame used by every Account page: header (from [kPageInfo]) + scrolling body.
/// The bottom padding keeps the last item clear of the floating bottom nav.
class AccountScaffold extends StatelessWidget {
  const AccountScaffold({super.key, required this.route, required this.onBack, required this.child});
  final AccountRoute route;
  final VoidCallback onBack;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final info = kPageInfo[route]!;
    return Scaffold(
      backgroundColor: Colors.white,
      body: Column(
        children: [
          AccountHeader(
            backLabel: info.backLabel,
            title: info.title,
            subtitle: info.subtitle ?? welcomeText(AccountScope.of(context).user),
            onBack: route == AccountRoute.account ? null : onBack,
          ),
          Expanded(
            child: SingleChildScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.fromLTRB(20, 22, 20, 24),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: kAccountMaxWidth),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [child]),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.big = false});
  final String text;
  final bool big;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: big
          ? jost(size: 26, weight: FontWeight.w700, color: AppColors.deep)
          : jost(size: 18, weight: FontWeight.w600, color: AppColors.deep),
    );
  }
}

class ProfileAvatar extends StatelessWidget {
  const ProfileAvatar({super.key, required this.name, this.size = 84, this.photoUrl});
  final String name;
  final double size;

  /// Uploaded photo; shown instead of the preset when [name] is 'custom'.
  final String? photoUrl;

  @override
  Widget build(BuildContext context) {
    Widget fallback(BuildContext _, Object _, StackTrace? _) =>
        Center(child: Icn(Ic.user, size: size * 0.5, color: AppColors.pur));
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: _kPink,
        border: Border.all(color: AppColors.lite, width: 2),
      ),
      child: ClipOval(
        child: name == 'custom' && photoUrl != null
            ? Image.network(photoUrl!, fit: BoxFit.cover, errorBuilder: fallback)
            : Image.asset('assets/avatars/$name.png', fit: BoxFit.cover, errorBuilder: fallback),
      ),
    );
  }
}

/* -------------------------------------------------------------- Press tiles */

enum TileTone { purple, red }

/// Card row with an arrow. White by default; on touch it turns glass-purple (or red)
/// with white text and icons, then runs [onTap]. Used for the Account menu, Help cards,
/// FAQ navigation cards and the Help options.
///
/// When [disabled] (e.g. a feature guests can't use) it turns gray with a lock icon,
/// shows [disabledNote] instead of the description, and ignores taps.
class PressTile extends StatefulWidget {
  const PressTile({
    super.key,
    required this.title,
    required this.onTap,
    this.description,
    this.leadingSvg,
    this.tone = TileTone.purple,
    this.showArrow = true,
    this.large = false,
    this.disabled = false,
    this.disabledNote = kGuestLockedNote,
    this.onLockedTap,
  });

  final String title;
  final String? description;
  final String? leadingSvg;
  final VoidCallback onTap;
  final TileTone tone;
  final bool showArrow;
  final bool large;
  final bool disabled;
  final String disabledNote;

  /// Called when a disabled tile is tapped (shows the "Log in to unlock" prompt).
  final VoidCallback? onLockedTap;

  @override
  State<PressTile> createState() => _PressTileState();
}

class _PressTileState extends State<PressTile> {
  bool _on = false;
  bool _down = false;

  Future<void> _go() async {
    if (_on || widget.disabled) return;
    setState(() => _on = true);
    await Future.delayed(const Duration(milliseconds: 280));
    if (mounted) widget.onTap();
    await Future.delayed(const Duration(milliseconds: 600));
    if (mounted) setState(() => _on = false);
  }

  void _lockedTap() => widget.onLockedTap?.call();

  @override
  Widget build(BuildContext context) {
    final dis = widget.disabled;
    final red = widget.tone == TileTone.red;
    final (int r, int g, int b) = red ? (205, 50, 85) : (165, 70, 136);
    final on = _on && !dis;
    const grey = Color(0xFF9A93A0);
    final titleColor = dis ? grey : (on ? Colors.white : (red ? const Color(0xFFB02A4A) : AppColors.deep));
    final bodyColor = dis ? grey : (on ? Colors.white : AppColors.soft);
    final iconColor = dis ? grey : (on ? Colors.white : (red ? const Color(0xFFB02A4A) : AppColors.pur));
    final description = dis ? widget.disabledNote : widget.description;

    return Semantics(
      button: true,
      label: dis ? '${widget.title}, locked. Log in to unlock.' : widget.title,
      child: AnimatedScale(
        scale: (on || _down) ? (dis ? 0.985 : 0.98) : 1,
        duration: const Duration(milliseconds: 160),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => setState(() => _down = true),
          onTapUp: (_) => setState(() => _down = false),
          onTapCancel: () => setState(() => _down = false),
          onTap: dis ? _lockedTap : _go,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            curve: Curves.ease,
            constraints: BoxConstraints(minHeight: widget.large ? 84 : 58),
            padding: EdgeInsets.symmetric(horizontal: 16, vertical: widget.large ? 16 : 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: dis
                    ? const [Color(0xFFF3F1F4), Color(0xFFF3F1F4)]
                    : on
                        ? [Color.fromRGBO(r, g, b, .95), Color.fromRGBO(r, g, b, .82)]
                        : const [Colors.white, Colors.white],
              ),
              border: Border.all(
                color: dis
                    ? rgba(150, 146, 160, .35)
                    : on
                        ? rgba(255, 255, 255, .7)
                        : (red ? rgba(235, 140, 160, .7) : rgba(205, 123, 180, .55)),
                width: 1.5,
              ),
              boxShadow: dis
                  ? const []
                  : [
                      BoxShadow(
                        color: Color.fromRGBO(r, g, b, on ? .40 : .10),
                        blurRadius: on ? 14 : 12,
                        offset: const Offset(0, 5),
                      ),
                    ],
            ),
            child: Row(
              children: [
                if (widget.leadingSvg != null) ...[
                  TweenAnimationBuilder<Color?>(
                    tween: ColorTween(end: iconColor),
                    duration: const Duration(milliseconds: 300),
                    builder: (_, c, __) => Icn(widget.leadingSvg!, size: 24, color: c ?? iconColor),
                  ),
                  const SizedBox(width: 14),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      AnimatedDefaultTextStyle(
                        duration: const Duration(milliseconds: 300),
                        style: jost(
                          size: widget.large ? 18 : 16,
                          weight: FontWeight.w600,
                          height: 1.25,
                          color: titleColor,
                        ),
                        child: Text(widget.title),
                      ),
                      if (description != null) ...[
                        const SizedBox(height: 3),
                        AnimatedDefaultTextStyle(
                          duration: const Duration(milliseconds: 300),
                          style: jost(size: 13.6, height: 1.4, color: bodyColor),
                          child: Text(description),
                        ),
                      ],
                    ],
                  ),
                ),
                if (dis) ...[
                  const SizedBox(width: 12),
                  Icn(AcIc.lock, size: 20, color: grey),
                ] else if (widget.showArrow) ...[
                  const SizedBox(width: 12),
                  TweenAnimationBuilder<Color?>(
                    tween: ColorTween(end: iconColor),
                    duration: const Duration(milliseconds: 300),
                    builder: (_, c, __) => Icn(Ic.arrow, size: 20, color: c ?? iconColor),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/* ------------------------------------------------------------- Tint buttons */

enum TintColor { purple, red, gray }

/// Glass button in purple, red/pink or neutral gray. Translucent by default,
/// solid + white text while pressed (same behaviour as GlassButton).
class TintButton extends StatefulWidget {
  const TintButton({
    super.key,
    required this.label,
    required this.tint,
    this.onPressed,
    this.disabled = false,
    this.fit = false,
    this.leadingBuilder,
  });

  final String label;
  final TintColor tint;
  final FutureOr<void> Function()? onPressed;
  final bool disabled;
  final bool fit;
  final Widget Function(Color textColor)? leadingBuilder;

  @override
  State<TintButton> createState() => _TintButtonState();
}

class _TintButtonState extends State<TintButton> {
  bool _down = false;
  bool _solid = false;
  bool _busy = false;

  Future<void> _tap() async {
    if (_busy || widget.disabled) return;
    setState(() {
      _busy = true;
      _solid = true;
      _down = true;
    });
    await Future.delayed(const Duration(milliseconds: 260));
    if (mounted) setState(() => _down = false);
    try {
      await widget.onPressed?.call();
    } finally {
      await Future.delayed(const Duration(milliseconds: 160));
      if (mounted) {
        setState(() {
          _solid = false;
          _busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final pressed = _down || _solid;
    final (int r, int g, int b) = switch (widget.tint) {
      TintColor.purple => (165, 70, 136),
      TintColor.red => (214, 45, 90),
      TintColor.gray => (120, 120, 132),
    };
    Color c(double a) => Color.fromRGBO(r, g, b, a);
    final solidC = c(1);
    final textNormal = switch (widget.tint) {
      TintColor.purple => const Color(0xFF7D2F66),
      TintColor.red => const Color(0xFF9E1F45),
      TintColor.gray => const Color(0xFF4A4A55),
    };
    final textColor = pressed ? Colors.white : textNormal;
    final gradient = pressed ? [solidC, solidC] : [c(.34), c(.2)];
    final border = pressed ? solidC : rgba(255, 255, 255, .7);
    final shadow = pressed
        ? [BoxShadow(color: c(.45), blurRadius: 8, offset: const Offset(0, 3))]
        : [BoxShadow(color: c(.30), blurRadius: 18, offset: const Offset(0, 7))];

    final leading = widget.leadingBuilder?.call(textColor);
    return Semantics(
      button: true,
      enabled: !widget.disabled,
      label: widget.label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) {
          if (!_busy && !widget.disabled) setState(() => _down = true);
        },
        onTapUp: (_) {
          if (!_busy) setState(() => _down = false);
        },
        onTapCancel: () {
          if (!_busy) setState(() => _down = false);
        },
        onTap: _tap,
        child: AnimatedScale(
          scale: _down ? 0.95 : 1,
          duration: const Duration(milliseconds: 160),
          child: AnimatedOpacity(
            opacity: widget.disabled ? 0.45 : 1,
            duration: const Duration(milliseconds: 250),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 350),
              curve: Curves.ease,
              width: widget.fit ? null : double.infinity,
              constraints: BoxConstraints(minWidth: widget.fit ? 120 : 0, minHeight: 50),
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(6), boxShadow: shadow),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 350),
                    curve: Curves.ease,
                    padding: EdgeInsets.symmetric(horizontal: widget.fit ? 18 : 24, vertical: 12),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(6),
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: gradient,
                      ),
                      border: Border.all(color: border, width: 1),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (leading != null) ...[leading, const SizedBox(width: 8)],
                        Flexible(
                          child: AnimatedDefaultTextStyle(
                            duration: const Duration(milliseconds: 350),
                            style: jost(size: 16, weight: FontWeight.w600, color: textColor),
                            child: Text(widget.label, maxLines: 1, overflow: TextOverflow.ellipsis),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/* ------------------------------------------------------------------ Toggle */

/// Round on/off switch.
class AppToggle extends StatelessWidget {
  const AppToggle({super.key, required this.value, required this.onChanged, this.label = 'Toggle'});
  final bool value;
  final ValueChanged<bool> onChanged;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      toggled: value,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onChanged(!value),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 280),
          curve: Curves.ease,
          width: 58,
          height: 32,
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            gradient: LinearGradient(
              colors: value
                  ? [AppColors.pur, AppColors.deep]
                  : [rgba(120, 120, 132, .35), rgba(120, 120, 132, .35)],
            ),
            boxShadow: [
              BoxShadow(
                color: value ? rgba(165, 70, 136, .35) : rgba(0, 0, 0, .06),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: AnimatedAlign(
            duration: const Duration(milliseconds: 280),
            curve: Curves.ease,
            alignment: value ? Alignment.centerRight : Alignment.centerLeft,
            child: Container(
              width: 26,
              height: 26,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white,
                boxShadow: [BoxShadow(color: rgba(0, 0, 0, .2), blurRadius: 4, offset: const Offset(0, 1))],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/* ----------------------------------------------------------------- Dialogs */

/// Centered modal with a fade + gentle scale.
Future<T?> showAppDialog<T>(BuildContext context, {required WidgetBuilder builder, bool dismissible = true}) {
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: dismissible,
    barrierLabel: 'Close',
    barrierColor: rgba(42, 34, 48, .45),
    transitionDuration: const Duration(milliseconds: 280),
    pageBuilder: (c, _, __) => builder(c),
    transitionBuilder: (c, anim, _, child) {
      final curved = CurvedAnimation(parent: anim, curve: Curves.easeOutCubic);
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(scale: Tween<double>(begin: 0.92, end: 1).animate(curved), child: child),
      );
    },
  );
}

/// White rounded card used by every modal.
class DialogCard extends StatelessWidget {
  const DialogCard({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: Material(
              color: Colors.transparent,
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: rgba(205, 123, 180, .55), width: 1.5),
                  boxShadow: [BoxShadow(color: rgba(165, 70, 136, .25), blurRadius: 30, offset: const Offset(0, 12))],
                ),
                padding: const EdgeInsets.fromLTRB(22, 26, 22, 22),
                child: SingleChildScrollView(child: child),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

Widget _iconBadge(String svg, Color color, Color bg) => Container(
      width: 64,
      height: 64,
      decoration: BoxDecoration(shape: BoxShape.circle, color: bg),
      child: Center(child: Icn(svg, size: 32, color: color)),
    );

/// "Turn Off Notifications?" Returns true when the user confirms.
Future<bool> showNotificationOffDialog(BuildContext context) async {
  final ok = await showAppDialog<bool>(context, builder: (_) => const _NotificationOffDialog());
  return ok ?? false;
}

class _NotificationOffDialog extends StatelessWidget {
  const _NotificationOffDialog();

  @override
  Widget build(BuildContext context) {
    return DialogCard(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(child: _iconBadge(AcIc.bellOff, AppColors.pur, _kPink)),
          const SizedBox(height: 16),
          Text(
            kNotificationOffTitle,
            textAlign: TextAlign.center,
            style: jost(size: 22, weight: FontWeight.w700, color: AppColors.deep),
          ),
          const SizedBox(height: 8),
          Text(
            kNotificationOffDescription,
            textAlign: TextAlign.center,
            style: jost(size: 15.2, height: 1.5, color: AppColors.soft),
          ),
          const SizedBox(height: 14),
          Text(kNotificationOffIntro, style: jost(size: 15.2, weight: FontWeight.w600, height: 1.45, color: AppColors.ink)),
          const SizedBox(height: 8),
          for (final item in kNotificationOffList)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 8, right: 10, left: 4),
                    child: Container(
                      width: 6,
                      height: 6,
                      decoration: const BoxDecoration(shape: BoxShape.circle, color: AppColors.pur),
                    ),
                  ),
                  Expanded(child: Text(item, style: jost(size: 15, height: 1.45, color: AppColors.ink))),
                ],
              ),
            ),
          const SizedBox(height: 16),
          TintButton(
            label: kNotificationOffConfirm,
            tint: TintColor.purple,
            onPressed: () => Navigator.of(context).pop(true),
          ),
          const SizedBox(height: 10),
          TintButton(
            label: kCancelLabel,
            tint: TintColor.gray,
            onPressed: () => Navigator.of(context).pop(false),
          ),
        ],
      ),
    );
  }
}

/// Asked once after entering the app. Returns true if the user wants notifications.
Future<bool> showNotificationAskDialog(BuildContext context) async {
  final ok = await showAppDialog<bool>(context, builder: (_) => const _NotificationAskDialog());
  return ok ?? false;
}

class _NotificationAskDialog extends StatelessWidget {
  const _NotificationAskDialog();

  @override
  Widget build(BuildContext context) {
    return DialogCard(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(child: _iconBadge(AcIc.bell, AppColors.pur, _kPink)),
          const SizedBox(height: 16),
          Text(
            kNotificationAskTitle,
            textAlign: TextAlign.center,
            style: jost(size: 22, weight: FontWeight.w700, color: AppColors.deep),
          ),
          const SizedBox(height: 8),
          Text(
            kNotificationAskDescription,
            textAlign: TextAlign.center,
            style: jost(size: 15.2, height: 1.5, color: AppColors.soft),
          ),
          const SizedBox(height: 16),
          TintButton(
            label: kNotificationAskConfirm,
            tint: TintColor.purple,
            onPressed: () => Navigator.of(context).pop(true),
          ),
          const SizedBox(height: 10),
          TintButton(
            label: kNotificationAskLater,
            tint: TintColor.gray,
            onPressed: () => Navigator.of(context).pop(false),
          ),
        ],
      ),
    );
  }
}

/// Delete-account confirmation. Returns true only after the checkbox is ticked
/// and Delete This Account is pressed.
Future<bool> showDeleteAccountDialog(BuildContext context) async {
  final ok = await showAppDialog<bool>(context, builder: (_) => const _DeleteAccountDialog());
  return ok ?? false;
}

class _DeleteAccountDialog extends StatefulWidget {
  const _DeleteAccountDialog();

  @override
  State<_DeleteAccountDialog> createState() => _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends State<_DeleteAccountDialog> {
  bool _agreed = false;

  @override
  Widget build(BuildContext context) {
    const red = Color(0xFFC62828);
    return DialogCard(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(child: _iconBadge(AcIc.trash, red, const Color(0xFFFDE7EC))),
          const SizedBox(height: 16),
          Text(
            kDeleteTitle,
            textAlign: TextAlign.center,
            style: jost(size: 19, weight: FontWeight.w800, height: 1.25, color: red),
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(kDeleteDescription, style: jost(size: 15, height: 1.5, color: AppColors.ink)),
              ),
              const SizedBox(width: 10),
              // Visible but not tappable for now. Later it will open the TARA Guide section on account deletion.
              ExcludeSemantics(
                child: Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: AppColors.soft, width: 1.5),
                  ),
                  child: Center(
                    child: Text('?', style: jost(size: 14, weight: FontWeight.w700, color: AppColors.soft)),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(kDeleteWarning, style: jost(size: 15, weight: FontWeight.w600, height: 1.5, color: const Color(0xFF9E1F45))),
          AppCheckbox(
            checked: _agreed,
            onChanged: (v) => setState(() => _agreed = v),
            label: Text(kDeleteCheckbox, style: jost(size: 14.4, height: 1.4)),
          ),
          const SizedBox(height: 8),
          TintButton(
            label: kDeleteConfirm,
            tint: TintColor.red,
            disabled: !_agreed,
            onPressed: () => Navigator.of(context).pop(true),
          ),
          const SizedBox(height: 10),
          TintButton(
            label: kCancelLabel,
            tint: TintColor.gray,
            onPressed: () => Navigator.of(context).pop(false),
          ),
        ],
      ),
    );
  }
}


/// "Log in to unlock" prompt for features guests can't use.
/// Returns true when the user chooses Log in.
Future<bool> showLoginRequiredDialog(BuildContext context, {required String feature}) async {
  final ok = await showAppDialog<bool>(context, builder: (_) => _LoginRequiredDialog(feature: feature));
  return ok ?? false;
}

class _LoginRequiredDialog extends StatelessWidget {
  const _LoginRequiredDialog({required this.feature});
  final String feature;

  @override
  Widget build(BuildContext context) {
    return DialogCard(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(child: _iconBadge(AcIc.lock, AppColors.pur, _kPink)),
          const SizedBox(height: 16),
          Text(
            kLoginRequiredTitle,
            textAlign: TextAlign.center,
            style: jost(size: 22, weight: FontWeight.w700, color: AppColors.deep),
          ),
          const SizedBox(height: 8),
          Text(
            loginRequiredBody(feature),
            textAlign: TextAlign.center,
            style: jost(size: 15.2, height: 1.5, color: AppColors.soft),
          ),
          const SizedBox(height: 18),
          TintButton(
            label: kLoginRequiredConfirm,
            tint: TintColor.purple,
            onPressed: () => Navigator.of(context).pop(true),
          ),
          const SizedBox(height: 10),
          TintButton(
            label: kLoginRequiredCancel,
            tint: TintColor.gray,
            onPressed: () => Navigator.of(context).pop(false),
          ),
        ],
      ),
    );
  }
}

/// Opens [path] on the TaraIlo info website in an in-app browser tab;
/// closing the tab returns to the app.
Future<void> openInfoSite(String path) =>
    launchUrl(Uri.parse('$kInfoSite$path'), mode: LaunchMode.inAppBrowserView);
