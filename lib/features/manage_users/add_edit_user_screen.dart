import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/storage/app_storage.dart';
import '../../core/storage/pref_keys.dart';
import '../../core/theme/app_colors.dart';
import '../../core/ui/feedback.dart';
import '../../data/merchant_users.dart';
import '../../data/mock/mock_data.dart';
import '../../data/models/merchant_user.dart';
import '../../data/models/requests.dart';
import '../../data/session.dart';
import 'select_terminals_sheet.dart';
import 'terminal_picker.dart';
import 'user_validator.dart';
import 'user_widgets.dart';

/// Adds a Manager, or edits one when [userId] is set.
class AddEditUserScreen extends ConsumerStatefulWidget {
  const AddEditUserScreen({super.key, this.userId});

  final String? userId;

  @override
  ConsumerState<AddEditUserScreen> createState() => _AddEditUserScreenState();
}

class _AddEditUserScreenState extends ConsumerState<AddEditUserScreen> {
  final _name = TextEditingController();
  final _mobile = TextEditingController();
  bool _all = true;
  TerminalSelection _selection = (tids: const [], vpas: const []);
  String? _nameError;
  String? _mobileError;
  String? _accessError;
  bool _filled = false;
  bool _left = false;

  bool get _isEdit => widget.userId != null;

  @override
  void initState() {
    super.initState();
    final state = ref.read(merchantUsersProvider);
    _fill(state);
    if (state.users == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) ref.read(merchantUsersProvider.notifier).load();
      });
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _mobile.dispose();
    super.dispose();
  }

  /// Copies the user being edited into the form, once.
  void _fill(MerchantUsersState state) {
    final user = _isEdit ? state.user(widget.userId!) : null;
    if (user == null || _filled) return;
    _filled = true;
    _name.text = user.name;
    _mobile.text = user.mobileNo;
    _all = user.hasAllAccess;
    if (!_all) _selection = (tids: user.tidList, vpas: user.vpaList);
  }

  void _leave() {
    if (_left || !mounted) return;
    _left = true;
    context.pop();
  }

  void _setAccess(bool all) => setState(() {
    _all = all;
    _accessError = null;
  });

  void _select(TerminalSelection selection) => setState(() {
    _selection = selection;
    _accessError = null;
  });

  Future<void> _pick() async {
    final session = ref.readSession();
    final picked = await showSelectTerminalsSheet(
      context,
      TerminalPicker(
        tids: [...session.tids, ...MockData.tids],
        vpas: [...session.vpas, ...MockData.vpas],
        selected: _selection,
      ),
    );
    if (picked != null && mounted) _select(picked);
  }

  Future<void> _save() async {
    final name = UserValidator.cleanName(_name.text);
    final mobile = _mobile.text;
    final (:tids, :vpas) = _selection;
    setState(() {
      _nameError = UserValidator.nameError(name);
      _mobileError = _isEdit
          ? null
          : UserValidator.mobileError(
              mobile,
              ownerMobile: ref.read(appStorageProvider).getString(PrefKeys.mobileNo),
              users: ref.read(merchantUsersProvider).users ?? const [],
            );
      _accessError = UserValidator.accessError(all: _all, tids: tids, vpas: vpas);
    });
    if (_nameError != null || _mobileError != null || _accessError != null) return;

    FocusScope.of(context).unfocus();
    final request = MerchantUserRequest(
      name: name,
      mobileNo: _isEdit ? null : mobile,
      accessType: _all ? MerchantUser.accessAll : MerchantUser.accessSelected,
      tidList: _all ? const [] : tids,
      vpaList: _all ? const [] : vpas,
    );
    final users = ref.read(merchantUsersProvider.notifier);
    final saved = _isEdit ? await users.update(widget.userId!, request) : await users.add(request);
    if (!saved) return;
    AppToast.success(_isEdit ? 'User details updated' : 'User added successfully');
    _leave();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(merchantUsersProvider);
    ref.listen(merchantUsersProvider, (_, next) {
      if (!_isEdit || next.users == null) return;
      // Deleted elsewhere
      if (next.user(widget.userId!) == null) return _leave();
      if (!_filled) setState(() => _fill(next));
    });
    final savedName = _isEdit ? state.user(widget.userId!)?.name ?? '' : '';

    Widget chip(String value, TerminalSelection Function() without) => InputChip(
      label: Text(
        value,
        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: AppColors.onyx),
      ),
      backgroundColor: AppColors.chipBgColor,
      side: BorderSide.none,
      deleteIcon: const Icon(Icons.close, size: 16),
      deleteButtonTooltipMessage: 'Remove $value',
      onDeleted: () => _select(without()),
    );

    return UserPage(
      title: _isEdit ? 'Edit User' : 'Add User',
      busy: state.busy,
      child: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              children: [
                const UmLabel('Full Name'),
                const SizedBox(height: 6),
                TextField(
                  key: const Key('userName'),
                  controller: _name,
                  maxLength: 50,
                  keyboardType: TextInputType.name,
                  textCapitalization: TextCapitalization.words,
                  textInputAction: _isEdit ? TextInputAction.done : TextInputAction.next,
                  style: umInputText,
                  decoration: umInput('Enter name'),
                  onChanged: (_) => setState(() => _nameError = null),
                ),
                UmError(_nameError),
                const UmLabel('Mobile Number'),
                const SizedBox(height: 6),
                TextField(
                  key: const Key('userMobile'),
                  controller: _mobile,
                  enabled: !_isEdit,
                  maxLength: 10,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  style: umInputText,
                  decoration: umInput('Enter 10-digit mobile number', enabled: !_isEdit),
                  onChanged: (_) => setState(() => _mobileError = null),
                ),
                UmError(_mobileError),
                const UmLabel('Role'),
                const SizedBox(height: 6),
                InputDecorator(
                  decoration: umInput('', enabled: false),
                  child: const Text('Manager', style: umInputText),
                ),
                const UmLabel('Terminal ID / VPA access'),
                const SizedBox(height: 4),
                RadioGroup<bool>(
                  groupValue: _all,
                  onChanged: (v) => _setAccess(v ?? true),
                  child: Column(
                    children: [
                      for (final (value, label) in const [(true, 'All terminals'), (false, 'Selected terminals')])
                        RadioListTile<bool>(
                          value: value,
                          title: Text(label, style: umInputText),
                          activeColor: AppColors.appThemeDark,
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                        ),
                    ],
                  ),
                ),
                if (!_all) ...[
                  InkWell(
                    onTap: _pick,
                    borderRadius: BorderRadius.circular(8),
                    child: InputDecorator(
                      decoration: umInput('').copyWith(
                        suffixIcon: const Icon(Icons.chevron_right, color: AppColors.appThemeDark),
                        suffixIconConstraints: const BoxConstraints(minWidth: 36),
                      ),
                      child: const Text('Select Terminal IDs / VPAs', style: umInputText),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final t in _selection.tids)
                        chip(t, () => (tids: [..._selection.tids.where((v) => v != t)], vpas: _selection.vpas)),
                      for (final p in _selection.vpas)
                        chip(p, () => (tids: _selection.tids, vpas: [..._selection.vpas.where((v) => v != p)])),
                    ],
                  ),
                ],
                UmError(_accessError),
                const SizedBox(height: 16),
                Text(
                  _isEdit
                      ? 'Changes apply to $savedName at once. No re-login needed.'
                      : 'An SMS with the app link will be sent to this number.',
                  style: umHint,
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Expanded(child: UmButton('CANCEL', outlined: true, onPressed: _leave)),
                const SizedBox(width: 12),
                Expanded(child: UmButton(_isEdit ? 'SAVE' : 'ADD USER', onPressed: state.busy ? null : _save)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
