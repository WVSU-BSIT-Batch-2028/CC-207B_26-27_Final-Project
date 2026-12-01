import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../app/providers.dart' show PrefKeys;
import '../../map/controllers/places_tracker.dart';
import '../../../widgets/icons.dart';
import '../../../data/account_content.dart';
import '../../../app/theme.dart';
import '../widgets/account_widgets.dart';
import '../../../widgets/element_design.dart' show AppCheckbox, AvatarPicker;

/* ------------------------------------------------- Notification Settings */

class NotificationSettingsScreen extends StatefulWidget {
  const NotificationSettingsScreen({super.key, required this.onBack});
  final VoidCallback onBack;

  @override
  State<NotificationSettingsScreen> createState() => _NotificationSettingsScreenState();
}

class _NotificationSettingsScreenState extends State<NotificationSettingsScreen> {
  bool _on = false;
  bool _expanded = false;
  // which categories are selected (ids from kNotificationOptions)
  final Set<String> _selected = {for (final o in kNotificationOptions) o.id};

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((prefs) {
      if (mounted) setState(() => _on = prefs.getBool(PrefKeys.notificationsOn) ?? false);
    });
  }

  Future<void> _toggle(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    if (value) {
      // Stays off if the phone's permission is refused.
      final allowed = await PlacesTracker.instance.requestNotificationPermission();
      await prefs.setBool(PrefKeys.notificationsOn, allowed);
      if (mounted) setState(() => _on = allowed);
      return;
    }
    // Turning off needs confirmation; Cancel leaves everything as it was.
    if (!mounted) return;
    final confirmed = await showNotificationOffDialog(context);
    if (!mounted || !confirmed) return;
    await prefs.setBool(PrefKeys.notificationsOn, false);
    setState(() {
      _on = false;
      _expanded = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return AccountScaffold(
      route: AccountRoute.notifications,
      onBack: widget.onBack,
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: rgba(205, 123, 180, .55), width: 1.5),
          boxShadow: [BoxShadow(color: rgba(165, 70, 136, .13), blurRadius: 18, offset: const Offset(0, 6))],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        kNotificationHeading,
                        style: jost(size: 17, weight: FontWeight.w700, letterSpacing: 0.4, color: AppColors.deep),
                      ),
                      const SizedBox(height: 8),
                      Text(kNotificationBody, style: jost(size: 14.4, height: 1.55, color: AppColors.soft)),
                    ],
                  ),
                ),
                const SizedBox(width: 14),
                AppToggle(value: _on, onChanged: _toggle, label: 'Notifications'),
              ],
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 300),
              curve: Curves.ease,
              alignment: Alignment.topCenter,
              child: !_on
                  ? const SizedBox(width: double.infinity)
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const SizedBox(height: 14),
                        Divider(height: 1, color: rgba(205, 123, 180, .35)),
                        Semantics(
                          button: true,
                          expanded: _expanded,
                          label: kNotificationExpandLabel,
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => setState(() => _expanded = !_expanded),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      kNotificationExpandLabel,
                                      style: jost(size: 15.2, weight: FontWeight.w600, color: AppColors.pur),
                                    ),
                                  ),
                                  AnimatedRotation(
                                    turns: _expanded ? 0.5 : 0,
                                    duration: const Duration(milliseconds: 280),
                                    child: Icn(AcIc.chevron, size: 22, color: AppColors.pur),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        AnimatedSize(
                          duration: const Duration(milliseconds: 300),
                          curve: Curves.ease,
                          alignment: Alignment.topCenter,
                          child: !_expanded
                              ? const SizedBox(width: double.infinity)
                              : Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    for (final o in kNotificationOptions)
                                      AppCheckbox(
                                        checked: _selected.contains(o.id),
                                        onChanged: (v) => setState(() {
                                          if (v) {
                                            _selected.add(o.id);
                                          } else {
                                            _selected.remove(o.id);
                                          }
                                        }),
                                        label: Text(o.label, style: jost(size: 15.2, height: 1.4)),
                                      ),
                                  ],
                                ),
                        ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/* ----------------------------------------------------------------- About Us */

/// About the app and the team. Everything is in the app, so it works offline.
class AboutUsScreen extends StatelessWidget {
  const AboutUsScreen({super.key, required this.onBack});
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final body = jost(size: 15.2, height: 1.55, color: AppColors.ink);
    return AccountScaffold(
      route: AccountRoute.aboutUs,
      onBack: onBack,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _AboutCard(
            children: [
              Row(
                children: [
                  Image.asset(assetImg('logo_android_app'), width: 56, height: 56),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(kAboutAppName, style: jost(size: 22, weight: FontWeight.w700, color: AppColors.deep)),
                        Text(kAboutVersion, style: jost(size: 13.6, color: AppColors.soft)),
                      ],
                    ),
                  ),
                ],
              ),
              for (final p in kAboutParagraphs) ...[
                const SizedBox(height: 12),
                Text(p, style: body),
              ],
            ],
          ),
          const SizedBox(height: 24),
          const SectionTitle('What you can do'),
          const SizedBox(height: 10),
          _AboutCard(
            children: [
              for (final f in kAboutFeatures)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Padding(
                        padding: EdgeInsets.only(top: 3, right: 10),
                        child: Icon(Icons.check_circle, size: 18, color: AppColors.pur),
                      ),
                      Expanded(child: Text(f, style: body)),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 24),
          const SectionTitle('Team FLAME'),
          const SizedBox(height: 10),
          _AboutCard(
            children: [
              for (var i = 0; i < kTeam.length; i++) ...[
                if (i > 0) Divider(height: 20, color: rgba(205, 123, 180, .35)),
                Row(
                  children: [
                    CircleAvatar(
                      radius: 20,
                      backgroundColor: rgba(251, 233, 245, 1),
                      child: Text(
                        kTeam[i].name[0],
                        style: jost(size: 17, weight: FontWeight.w700, color: AppColors.pur),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(kTeam[i].name, style: jost(size: 15.2, weight: FontWeight.w700, color: AppColors.deep)),
                          Text(kTeam[i].role, style: jost(size: 13.6, color: AppColors.soft)),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
          const SizedBox(height: 16),
          Text(kAboutProject, textAlign: TextAlign.center, style: jost(size: 13.6, color: AppColors.soft)),
        ],
      ),
    );
  }
}

/// White rounded card used by the About Us sections.
class _AboutCard extends StatelessWidget {
  const _AboutCard({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: rgba(205, 123, 180, .55), width: 1.5),
        boxShadow: [BoxShadow(color: rgba(165, 70, 136, .13), blurRadius: 18, offset: const Offset(0, 6))],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
    );
  }
}

/* ------------------------------------------------------------ Change Avatar */

/// Guests can't edit their profile, but they can pick any of the six built-in avatars.
/// No photo upload here (allowCustom is off).
class ChangeAvatarScreen extends StatefulWidget {
  const ChangeAvatarScreen({super.key, required this.initial, required this.onBack, required this.onSave});
  final String initial;
  final VoidCallback onBack;
  final ValueChanged<String> onSave;

  @override
  State<ChangeAvatarScreen> createState() => _ChangeAvatarScreenState();
}

class _ChangeAvatarScreenState extends State<ChangeAvatarScreen> {
  late String _avatar = widget.initial;

  @override
  Widget build(BuildContext context) {
    return AccountScaffold(
      route: AccountRoute.changeAvatar,
      onBack: widget.onBack,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(child: ProfileAvatar(name: _avatar, size: 110)),
          const SizedBox(height: 10),
          AvatarPicker(
            value: _avatar,
            customPath: null,
            allowCustom: false,
            showLabel: false,
            onChanged: (v, _) => setState(() => _avatar = v),
          ),
          const SizedBox(height: 24),
          TintButton(
            label: kChangeAvatarSave,
            tint: TintColor.purple,
            // TODO(backend): save the guest's avatar
            onPressed: () => widget.onSave(_avatar),
          ),
        ],
      ),
    );
  }
}