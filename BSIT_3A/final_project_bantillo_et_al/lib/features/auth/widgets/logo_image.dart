// The Orange 150 logo picture (assets/images/logo.png), cropped like the
// Figma frames crop it (the PNG has wide empty margins).

import 'package:flutter/material.dart';

/// The Orange 150 logo, [width] px wide (height follows the design ratio).
class LogoImage extends StatelessWidget {
  /// Creates the logo.
  const LogoImage({super.key, this.width = 138});

  /// Width of the visible logo box.
  final double width;

  @override
  Widget build(BuildContext context) {
    final height = width * 119 / 138;
    return Semantics(
      label: 'Orange 150 logo',
      image: true,
      child: ClipRect(
        child: SizedBox(
          width: width,
          height: height,
          // Figma crop: image is 121.63% x 129.11% of the box, offset
          // -7.78% / -13.62%, which is this alignment.
          child: OverflowBox(
            maxWidth: width * 1.2163,
            maxHeight: height * 1.2911,
            alignment: const Alignment(-0.28, -0.064),
            child: Image.asset(
              'assets/images/logo.png',
              width: width * 1.2163,
              height: height * 1.2911,
              fit: BoxFit.fill,
            ),
          ),
        ),
      ),
    );
  }
}
