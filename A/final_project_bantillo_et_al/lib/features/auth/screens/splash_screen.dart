// Splash screen shown while the saved Supabase session and role load.
//
// It does not navigate by itself: AuthGuard keeps the app here until
// SessionController.isReady, then redirects guests/customers to Browse
// and staff/owners to Dashboard (or to the `from` link they opened).
// main() asks SessionController to stay not-ready for at least 3 seconds,
// so this page is always seen that long.
//
// Figma "Launching page": deep maroon page, the logo on a white rounded
// tile with a tan outline, then "Orange 150" in tan and the tagline.
//
// OWNER: team lead.

import 'package:flutter/material.dart';

import 'package:orange150_rental/features/auth/widgets/logo_image.dart';

/// Branded loading screen.
class SplashScreen extends StatelessWidget {
  /// Creates the splash screen.
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF4A0D18), // Figma launching maroon
      body: Center(
        child: Semantics(
          label: 'Orange 150 is loading',
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // The logo on a white rounded tile.
              Container(
                width: 130,
                height: 106,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Colors.white,
                  border: Border.all(
                    color: const Color(0xFFD9A066),
                    width: 1.5,
                  ),
                  borderRadius: BorderRadius.circular(44),
                ),
                child: const LogoImage(width: 84),
              ),
              const SizedBox(height: 24),
              const Text(
                'Orange 150',
                style: TextStyle(
                  color: Color(0xFFE0A36A),
                  fontSize: 28,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Gown & Suit Rentals',
                style: TextStyle(color: Color(0xFFF7E9EB), fontSize: 16),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
