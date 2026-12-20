import 'package:flutter/material.dart';
import 'package:websupark/repositories/auth_repository.dart';
import 'package:websupark/routes/app_routes.dart';
import 'package:websupark/services/app_services.dart';
import 'package:websupark/theme/app_colors.dart';

/// Confirms the guard's sign-out and clears the complete app navigation stack.
Future<void> confirmGuardSignOut(BuildContext context) async {
  final fullName = AppServices.auth.currentUser?.fullName.trim();
  final name = fullName == null || fullName.isEmpty
      ? 'Security Guard'
      : fullName;
  final navigator = Navigator.of(context, rootNavigator: true);
  final messenger = ScaffoldMessenger.maybeOf(context);

  final confirmed = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _GuardLogoutConfirmDialog(name: name),
  );
  if (confirmed != true || !context.mounted) return;

  try {
    await AppServices.auth.signOut();
  } on AuthException catch (error) {
    if (context.mounted) {
      messenger?.showSnackBar(SnackBar(content: Text(error.message)));
    }
    return;
  } catch (_) {
    if (context.mounted) {
      messenger?.showSnackBar(
        const SnackBar(content: Text('Unable to log out. Please try again.')),
      );
    }
    return;
  }

  if (!context.mounted) return;
  navigator.pushNamedAndRemoveUntil(AppRoutes.login, (_) => false);
  messenger?.showSnackBar(
    const SnackBar(content: Text('You have been signed out.')),
  );
}

class _GuardLogoutConfirmDialog extends StatelessWidget {
  const _GuardLogoutConfirmDialog({required this.name});

  final String name;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 28, 24, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: AppColors.danger.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.logout,
                  size: 30,
                  color: AppColors.danger,
                ),
              ),
              const SizedBox(height: 18),
              const Text(
                'Log out of WEBSUPARK?',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 10),
              Text(
                'You are signed in as $name. You will need to sign in again '
                'to open the Security Guard Portal.',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 13.5,
                  color: AppColors.textMuted,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 24),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('Stay signed in'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.danger,
                      ),
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text('Log out'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
