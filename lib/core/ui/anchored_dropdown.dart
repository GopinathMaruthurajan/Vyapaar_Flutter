import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

class OutlinedDropdownField<T> extends StatelessWidget {
  const OutlinedDropdownField({
    super.key,
    required this.label,
    required this.value,
    required this.items,
    required this.onChanged,
    this.display,
    this.enabled = true,
    this.floatingLabelAlways = true,
  });

  final String label;
  final T? value;
  final List<T> items;
  final ValueChanged<T> onChanged;
  final String Function(T)? display;
  final bool enabled;
  final bool floatingLabelAlways;

  String _show(T v) => display?.call(v) ?? '$v';

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: !enabled || items.isEmpty
          ? null
          : () async {
              final picked = await showAnchoredRadioList<T>(
                context,
                items: items,
                selected: value,
                display: _show,
              );
              if (picked != null && picked != value) onChanged(picked);
            },
      child: InputDecorator(
        isEmpty: value == null,
        decoration: InputDecoration(
          labelText: label,
          floatingLabelBehavior: floatingLabelAlways
              ? FloatingLabelBehavior.always
              : FloatingLabelBehavior.auto,
          labelStyle: const TextStyle(
            color: AppColors.sonicSilver,
            fontWeight: FontWeight.w600,
            fontSize: 16,
          ),
          filled: false,
          isDense: true,
          contentPadding: const EdgeInsets.fromLTRB(16, 18, 4, 18),
          suffixIcon: const Icon(
            Icons.arrow_drop_down,
            color: AppColors.onyx,
            size: 28,
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: AppColors.sonicSilver),
          ),
          disabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: AppColors.gainsboro),
          ),
        ),
        child: Text(
          value == null ? '' : _show(value as T),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: AppColors.onyx,
          ),
        ),
      ),
    );
  }
}

Future<T?> showAnchoredRadioList<T>(
  BuildContext anchor, {
  required List<T> items,
  required T? selected,
  required String Function(T) display,
}) {
  final box = anchor.findRenderObject()! as RenderBox;
  return Navigator.of(anchor, rootNavigator: true).push(
    _RadioListRoute<T>(
      anchor: box.localToGlobal(Offset.zero) & box.size,
      items: items,
      selected: selected,
      display: display,
      barrierLabel: MaterialLocalizations.of(anchor).modalBarrierDismissLabel,
    ),
  );
}

class _RadioListRoute<T> extends PopupRoute<T> {
  _RadioListRoute({
    required this.anchor,
    required this.items,
    required this.selected,
    required this.display,
    required this.barrierLabel,
  });

  final Rect anchor;
  final List<T> items;
  final T? selected;
  final String Function(T) display;

  @override
  final String barrierLabel;

  @override
  Color? get barrierColor => null;

  @override
  bool get barrierDismissible => true;

  @override
  Duration get transitionDuration => const Duration(milliseconds: 150);

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    final media = MediaQuery.of(context);
    final top = anchor.bottom + 2;
    return FadeTransition(
      opacity: animation,
      child: Stack(
        children: [
          Positioned(
            left: anchor.left,
            top: top,
            width: anchor.width,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: media.size.height - media.padding.bottom - top - 8,
              ),
              child: Material(
                color: AppColors.white,
                elevation: 4,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: const BorderSide(color: AppColors.gainsboro, width: 2),
                ),
                clipBehavior: Clip.antiAlias,
                child: RadioGroup<T>(
                  groupValue: selected,
                  onChanged: (v) => Navigator.pop(context, v),
                  child: ListView(
                    shrinkWrap: true,
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    children: [
                      for (final item in items)
                        InkWell(
                          onTap: () => Navigator.pop(context, item),
                          child: SizedBox(
                            height: 36,
                            child: Row(
                              children: [
                                Radio<T>(
                                  value: item,
                                  fillColor: WidgetStateProperty.resolveWith(
                                    (s) => s.contains(WidgetState.selected)
                                        ? AppColors.appThemeDark
                                        : AppColors.africanViolet,
                                  ),
                                  visualDensity: VisualDensity.compact,
                                  materialTapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                ),
                                Expanded(
                                  child: Text(
                                    display(item),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.onyx,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
