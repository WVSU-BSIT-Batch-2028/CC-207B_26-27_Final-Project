
import 'package:flutter/material.dart';

class WebsuParkLogo extends StatelessWidget {
  const WebsuParkLogo({
    super.key,
    this.size = 56,
    this.backgroundColor,
    this.padding = 0,
  });

  final double size;
  final Color? backgroundColor;
  final double padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(padding),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Image.asset(
        'assets/websupark_logo.png',
        fit: BoxFit.contain,
      ),
    );
  }
}
