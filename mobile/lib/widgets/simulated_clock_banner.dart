import 'package:flutter/material.dart';

import '../utils/philippine_time.dart';
import '../utils/simulated_clock.dart';

/// Says so, loudly, when the app is running on a simulated business date.
///
/// Without it the simulated clock is worse than not working: every date on
/// screen is confidently wrong and nothing explains why. The staging control
/// panel already treats this as a thing to shout about — it turns its clock
/// chip red and names whoever moved it — and the app needs the same.
///
/// Renders nothing at all when the offset is zero, which is every build that
/// talks to a backend with simulation switched off.
class SimulatedClockBanner extends StatelessWidget {
  const SimulatedClockBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final label = SimulatedClock.label;
    if (label == null) {
      return const SizedBox.shrink();
    }

    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: theme.colorScheme.errorContainer,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: theme.colorScheme.error),
      ),
      child: Row(
        children: [
          Icon(
            Icons.schedule_rounded,
            size: 18,
            color: theme.colorScheme.onErrorContainer,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Simulated clock $label — this app is showing '
              '${formatPhilippineCalendarDate(philippineToday(), 'EEEE, MMMM d, yyyy')} '
              'as today. Reset it in the staging simulation panel.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onErrorContainer,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
