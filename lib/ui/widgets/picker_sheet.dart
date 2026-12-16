import 'package:flutter/material.dart';

import '../../core/money.dart';
import '../../core/theme.dart';
import 'common.dart';

/// One row in the searchable picker sheet.
class PickerEntry {
  final int id;
  final String name;
  final String subtitle;
  final String search;
  final int? due;
  const PickerEntry({required this.id, required this.name, required this.subtitle, this.search = '', this.due});
}

/// Scrollable, searchable bottom sheet to pick one person by id. Every entry
/// can be found by typing part of the name, subject or phone in [search].
Future<int?> showPickerSheet(
  BuildContext context, {
  required String title,
  required List<PickerEntry> entries,
  String hint = 'دور بالاسم',
  String emptyText = 'مفيش نتايج',
}) =>
    showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _PickerSheet(title: title, entries: entries, hint: hint, emptyText: emptyText),
    );

class _PickerSheet extends StatefulWidget {
  final String title;
  final List<PickerEntry> entries;
  final String hint;
  final String emptyText;
  const _PickerSheet({required this.title, required this.entries, required this.hint, required this.emptyText});

  @override
  State<_PickerSheet> createState() => _PickerSheetState();
}

class _PickerSheetState extends State<_PickerSheet> {
  final _search = TextEditingController();
  String _q = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final q = _q.trim();
    final list = q.isEmpty
        ? widget.entries
        : widget.entries.where((e) => '${e.name} ${e.subtitle} ${e.search}'.contains(q)).toList();
    final viewInsets = MediaQuery.viewInsetsOf(context);
    final height = (MediaQuery.sizeOf(context).height - viewInsets.bottom) * 0.78;
    return Padding(
      padding: EdgeInsets.only(bottom: viewInsets.bottom),
      child: SizedBox(
        height: height,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 10, 6),
            child: Row(children: [
              Expanded(child: Text(widget.title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600))),
              IconButton(tooltip: 'إغلاق', onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close_rounded)),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: TextField(
              controller: _search,
              onChanged: (v) => setState(() => _q = v),
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: widget.hint,
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _q.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'مسح البحث',
                        onPressed: () {
                          _search.clear();
                          setState(() => _q = '');
                        },
                        icon: const Icon(Icons.clear_rounded),
                      ),
              ),
            ),
          ),
          const Divider(height: 1, color: AppColors.lineSoft),
          Expanded(
            child: list.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(widget.emptyText, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.muted)),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
                    itemCount: list.length,
                    separatorBuilder: (_, _) => const Divider(height: 1, color: AppColors.lineSoft),
                    itemBuilder: (_, i) {
                      final e = list[i];
                      final due = e.due;
                      return ListTile(
                        contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                        leading: InitialAvatar(e.name, size: 40),
                        title: Text(e.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: Text(e.subtitle, maxLines: 2, overflow: TextOverflow.ellipsis),
                        trailing: due == null
                            ? null
                            : Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                                Text(
                                  '${Money.format(due)} ج.م',
                                  style: TextStyle(color: due > 0 ? AppColors.red : AppColors.green, fontWeight: FontWeight.w700),
                                ),
                                Text(due > 0 ? 'الباقي' : 'خالص', style: const TextStyle(fontSize: 10.5, color: AppColors.muted)),
                              ]),
                        onTap: () => Navigator.pop(context, e.id),
                      );
                    },
                  ),
          ),
        ]),
      ),
    );
  }
}
