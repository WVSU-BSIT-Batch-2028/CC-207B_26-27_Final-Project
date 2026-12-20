// Small progress header for the reservation flow:
// Date -> Checkout -> Submitted (customer redesign). Labels can be passed
// in; the default is the checkout flow.
//
// OWNER: Member 2.

import 'package:flutter/material.dart';

/// Shows progress through the reservation steps (1-based [step]).
class ReservationStepIndicator extends StatelessWidget {
  /// Creates the header.
  const ReservationStepIndicator({
    super.key,
    required this.step,
    this.labels = const ['Date', 'Checkout', 'Submitted'],
  });

  /// Current step, starting at 1.
  final int step;

  /// One label per step.
  final List<String> labels;

  @override
  Widget build(BuildContext context) {
    // Figma "Book Now": cream band, maroon numbered circles for reached
    // steps, white circles with a grey border for the rest.
    const reached = Color(0xFF810002);
    const pending = Color(0xFF6F6466);
    return Container(
      color: const Color(0xFFFAF8F3),
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 12),
      child: Semantics(
        label: 'Step $step of ${labels.length}: ${labels[step - 1]}',
        excludeSemantics: true,
        child: Row(
          children: [
            for (var index = 1; index <= labels.length; index++)
              Expanded(
                child: Column(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: index <= step ? reached : Colors.white,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: index <= step
                              ? reached
                              : const Color(0xFFD8D0C7),
                        ),
                      ),
                      // Finished steps show a tick, not just a color.
                      child: index < step
                          ? const Icon(
                              Icons.check,
                              size: 18,
                              color: Colors.white,
                            )
                          : Text(
                              '$index',
                              style: TextStyle(
                                color: index <= step ? Colors.white : pending,
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      labels[index - 1],
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: index <= step ? reached : pending,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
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
