import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../icons/app_icon.dart';
import 'skeleton.dart';
import 'widgets.dart';

/// Stands in for the part of a form that needs HO's lists: loading, or a way to try again.
class ListsPending extends StatelessWidget {
  const ListsPending(this.lists, {super.key, required this.onRetry});

  final AsyncValue<Object?> lists;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => lists.hasError || lists.hasValue
      ? MessageBlock(
          icon: AppIcons.alert,
          title: "Couldn't load this part of the form",
          body: 'Check your connection and try again.',
          action: AppButton(label: 'Try again', kind: ButtonKind.secondary, onPressed: onRetry),
        )
      : const SkeletonScope(
          label: 'Loading the form',
          child: SkeletonRows(count: 2, lead: BoneLead.tile),
        );
}

/// The first of HO's options until the user picks one; then as [listed].
T? pickedOrFirst<T>(T? value, List<(T, String)> options) =>
    value == null ? options.firstOrNull?.$1 : listed(value, options);

/// The picked value if HO's list still has it, else null, so an option HO removed has to be picked again.
T? listed<T>(T? value, List<(T, String)> options) => options.any((o) => o.$1 == value) ? value : null;
