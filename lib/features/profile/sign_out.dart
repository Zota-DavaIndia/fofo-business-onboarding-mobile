import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/auth/session.dart';
import '../../core/sync/checkin_queue.dart';
import '../../core/widgets/form.dart';
import '../field/day_tracker.dart';

/// Signs a staff user out, which deletes everything the app kept on the phone for them. Asks first when
/// that would lose a check-in the CRM doesn't have yet.
Future<void> signOutStaff(BuildContext context, WidgetRef ref) async {
  final session = ref.read(sessionProvider.notifier);
  final route = ref.read(dayTrackerProvider);
  final left = (await ref.read(checkinQueueProvider.notifier).ready).length;
  if (left > 0) {
    if (!context.mounted) return;
    final go = await showChoiceSheet<bool>(
      context,
      title: left == 1
          ? "1 check-in hasn't been sent. Signing out deletes it."
          : "$left check-ins haven't been sent. Signing out deletes them.",
      options: const [(false, 'Stay signed in'), (true, 'Sign out and delete')],
    );
    if (go != true) return;
  }
  // Recording ends here; the last points of the route go while the sign-in still works.
  await route.stop().timeout(const Duration(seconds: 5), onTimeout: () {});
  await session.logout();
}
