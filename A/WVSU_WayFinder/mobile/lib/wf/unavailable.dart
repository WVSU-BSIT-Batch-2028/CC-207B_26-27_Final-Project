import 'package:flutter/material.dart';

import 'core.dart';
import 'ui.dart';

class UnavailableScreen extends StatelessWidget {
  const UnavailableScreen(this.title, this.message, {super.key, this.back = '/home'});

  final String title, message, back;

  @override
  Widget build(BuildContext context) => Screen(child: Column(children: [
    TopBar(title: title, back: back),
    Expanded(child: ListView(padding: const EdgeInsets.all(20), children: [
      Text(title, style: T.h1()),
      const SizedBox(height: 12),
      Text(message, style: T.body),
      const SizedBox(height: 16),
      Btn('Continue to WayFinder', to: back, kind: BK.outline),
    ])),
  ]));
}
