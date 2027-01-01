import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/widgets.dart';

/// How far a long list is loaded: [pages] asked for, whether they are still [loading], and whether the CRM has [more].
typedef PagesShown = ({int pages, bool loading, bool more});

class ListPages extends Notifier<PagesShown> {
  ListPages(this.list);

  final String list;

  @override
  PagesShown build() => (pages: 1, loading: false, more: false);

  void next() => state = (pages: state.pages + 1, loading: true, more: state.more);

  void loaded({required bool more}) => state = (pages: state.pages, loading: false, more: more);
}

/// By list name; back to one page when the list leaves the screen.
final listPagesProvider = NotifierProvider.autoDispose.family<ListPages, PagesShown, String>(ListPages.new);

/// The pages to load of [list]; the calling provider loads again when the user asks for more.
int pagesOf(Ref ref, String list) => ref.watch(listPagesProvider(list).select((s) => s.pages));

/// Notes what `ApiClient.getPages` answered (or the saved copy of it) for [showMore].
void pagesLoaded(Ref ref, String list, Map<String, dynamic>? meta) {
  if (ref.mounted) ref.read(listPagesProvider(list).notifier).loaded(more: meta?['more'] == true);
}

/// "Show more" under a list; empty once everything is shown.
List<Widget> showMore(WidgetRef ref, String list) {
  final s = ref.watch(listPagesProvider(list));
  if (!s.more) return const [];
  return [
    AppButton(
      label: 'Show more',
      kind: ButtonKind.secondary,
      loading: s.loading,
      onPressed: s.loading ? null : () => ref.read(listPagesProvider(list).notifier).next(),
    ),
  ];
}
