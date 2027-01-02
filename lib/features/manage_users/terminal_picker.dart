/// Terminal IDs and VPAs chosen for a Manager.
typedef TerminalSelection = ({List<String> tids, List<String> vpas});

sealed class PickerRow {
  const PickerRow(this.isVpa);
  final bool isVpa;
}

class PickerHeader extends PickerRow {
  const PickerHeader(super.isVpa, this.count);
  final int count;
}

class PickerItem extends PickerRow {
  const PickerItem(super.isVpa, this.value, {required this.checked});
  final String value;
  final bool checked;
}

/// Selection state of the Terminal ID / VPA picker, free of widgets so it can be tested.
class TerminalPicker {
  TerminalPicker({required List<String> tids, required List<String> vpas, required TerminalSelection selected})
    // Also lists assigned items the merchant no longer has, so they can be unticked.
    : _tids = {...tids, ...selected.tids}.toList(),
      _vpas = {...vpas, ...selected.vpas}.toList(),
      _pickedTids = {...selected.tids},
      _pickedVpas = {...selected.vpas};

  final List<String> _tids;
  final List<String> _vpas;
  final Set<String> _pickedTids;
  final Set<String> _pickedVpas;

  String query = '';

  /// In merchant order, whatever order the items were ticked in.
  TerminalSelection get selection =>
      (tids: [..._tids.where(_pickedTids.contains)], vpas: [..._vpas.where(_pickedVpas.contains)]);

  int get count => _pickedTids.length + _pickedVpas.length;
  bool get allSelected => count > 0 && count == _tids.length + _vpas.length;

  void toggle(String value, {required bool isVpa}) {
    final picked = isVpa ? _pickedVpas : _pickedTids;
    if (!picked.remove(value)) picked.add(value);
  }

  /// Applies to every TID / VPA of the merchant, not only the ones matching the search.
  void selectAll(bool select) {
    _pickedTids.clear();
    _pickedVpas.clear();
    if (!select) return;
    _pickedTids.addAll(_tids);
    _pickedVpas.addAll(_vpas);
  }

  List<PickerRow> rows() => [..._group(_tids, _pickedTids, isVpa: false), ..._group(_vpas, _pickedVpas, isVpa: true)];

  List<PickerRow> _group(List<String> all, Set<String> picked, {required bool isVpa}) {
    final q = query.trim().toLowerCase();
    final matches = all.where((v) => v.toLowerCase().contains(q));
    return [
      if (matches.isNotEmpty) PickerHeader(isVpa, all.length),
      for (final v in matches) PickerItem(isVpa, v, checked: picked.contains(v)),
    ];
  }
}
