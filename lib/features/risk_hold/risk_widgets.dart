import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../core/theme/app_colors.dart';

enum RiskIcon {
  popupNotification('ic_popup_notification'),
  roundTick('ic_round_tick'),
  roundSettled('ic_round_settled'),
  cancelCircle('ic_risk_cancel_circle'),
  timeExtension('ic_time_extension'),
  tangeloError('ic_vivid_tangelo_error'),
  image('ic_risk_image'),
  ticket('ic_ticket'),
  supportRiskHold('ic_support_risk_hold'),
  chargeBack('ic_charge_back'),
  roundGreen('ic_round_green'),
  alert('ic_alert'),
  pdf('ic_pdf'),
  xls('ic_xls');

  const RiskIcon(this.file);
  final String file;

  Widget build({double size = 22, Color? color}) => SvgPicture.asset(
    'assets/risk/$file.svg',
    width: size,
    height: size,
    colorFilter: color == null ? null : ColorFilter.mode(color, BlendMode.srcIn),
  );
}

const chargebackBannerBg = Color(0xFFF3E3D9);
const rejectBoxBg = Color(0xFFFCEBEB);
const rejectBoxBorder = Color(0xFFF3C7C7);

Color riskStatusColor(String? apiColor) => switch (apiColor?.toUpperCase()) {
  'GREEN' => AppColors.laSalleGreen,
  'YELLOW' => AppColors.vividTangelo,
  _ => AppColors.bostonUniversityRed,
};

Future<void> showRiskInfoDialog(
  BuildContext context, {
  required String title,
  required String message,
  required String positiveText,
  Color? positiveColor,
  VoidCallback? onPositive,
  String? negativeText,
  VoidCallback? onNegative,
  Widget? icon,
  bool dismissible = true,
  bool closeIcon = false,
}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: dismissible,
    builder: (ctx) => PopScope(
      canPop: dismissible,
      child: Dialog(
        backgroundColor: AppColors.white,
        surfaceTintColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  if (icon != null) ...[icon, const SizedBox(width: 10)],
                  Expanded(
                    child: Text(
                      title,
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.onyx),
                    ),
                  ),
                  if (closeIcon)
                    InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () {
                        Navigator.pop(ctx);
                        onNegative?.call();
                      },
                      child: Container(
                        width: 22,
                        height: 22,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: AppColors.bostonUniversityRed, width: 1.5),
                        ),
                        child: const Icon(Icons.close, size: 13, color: AppColors.bostonUniversityRed),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                message,
                style: const TextStyle(fontSize: 13, height: 1.45, fontWeight: FontWeight.w500, color: AppColors.onyx),
              ),
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (negativeText != null && !closeIcon) ...[
                    RiskOutlinedButton(
                      label: negativeText,
                      onPressed: () {
                        Navigator.pop(ctx);
                        onNegative?.call();
                      },
                    ),
                    const SizedBox(width: 10),
                  ],
                  RiskFilledButton(
                    label: positiveText,
                    color: positiveColor,
                    onPressed: () {
                      Navigator.pop(ctx);
                      onPositive?.call();
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

const _buttonText = TextStyle(fontFamily: 'Montserrat', fontSize: 12, fontWeight: FontWeight.w700);

class RiskFilledButton extends StatelessWidget {
  const RiskFilledButton({super.key, required this.label, required this.onPressed, this.faded = false, this.color});

  final String label;
  final VoidCallback? onPressed;

  final bool faded;
  final Color? color;

  @override
  Widget build(BuildContext context) => Opacity(
    opacity: faded || onPressed == null ? 0.4 : 1,
    child: FilledButton(
      onPressed: onPressed ?? () {},
      style: FilledButton.styleFrom(
        backgroundColor: color ?? AppColors.appThemeDark,
        foregroundColor: AppColors.white,
        minimumSize: const Size(0, 44),
        padding: const EdgeInsets.symmetric(horizontal: 20),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        textStyle: _buttonText,
      ),
      child: Text(label.toUpperCase(), textAlign: TextAlign.center),
    ),
  );
}

class RiskOutlinedButton extends StatelessWidget {
  const RiskOutlinedButton({super.key, required this.label, required this.onPressed, this.faded = false});

  final String label;
  final VoidCallback? onPressed;
  final bool faded;

  @override
  Widget build(BuildContext context) => Opacity(
    opacity: faded || onPressed == null ? 0.4 : 1,
    child: OutlinedButton(
      onPressed: onPressed ?? () {},
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.appThemeDark,
        side: const BorderSide(color: AppColors.appThemeDark, width: 1.5),
        minimumSize: const Size(0, 44),
        padding: const EdgeInsets.symmetric(horizontal: 18),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        textStyle: _buttonText,
      ),
      child: Text(label.toUpperCase(), textAlign: TextAlign.center),
    ),
  );
}

class RiskFileChip extends StatelessWidget {
  const RiskFileChip({super.key, required this.name, this.onTap, this.onRemove, this.faded = false});

  final String name;
  final VoidCallback? onTap;
  final VoidCallback? onRemove;

  final bool faded;

  static String _middleEllipsis(String s, [int max = 34]) =>
      s.length <= max ? s : '${s.substring(0, max ~/ 2 - 1)}…${s.substring(s.length - max ~/ 2 + 1)}';

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 6),
    child: Material(
      color: AppColors.isabelline,
      borderRadius: BorderRadius.circular(24),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(24),
        child: Padding(
          padding: EdgeInsets.fromLTRB(16, 12, onRemove == null ? 16 : 6, 12),
          child: Row(
            children: [
              RiskIcon.image.build(size: 16),
              const SizedBox(width: 8),
              Expanded(
                child: Opacity(
                  opacity: faded ? 0.5 : 1,
                  child: Text(
                    _middleEllipsis(name),
                    maxLines: 1,
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.appThemeDark),
                  ),
                ),
              ),
              if (onRemove != null)
                InkResponse(
                  onTap: onRemove,
                  radius: 16,
                  child: const Padding(
                    padding: EdgeInsets.all(5),
                    child: Icon(Icons.close, size: 15, color: AppColors.sonicSilver),
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

class RiskStepNumber extends StatelessWidget {
  const RiskStepNumber(this.number, {super.key});
  final String number;

  @override
  Widget build(BuildContext context) => Container(
    width: 22,
    height: 22,
    alignment: Alignment.center,
    decoration: const BoxDecoration(color: AppColors.appThemeDark, shape: BoxShape.circle),
    child: Text(
      number,
      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.white, height: 1),
    ),
  );
}

class RiskDateSeparator extends StatelessWidget {
  const RiskDateSeparator(this.label, {super.key});
  final String label;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
    child: Row(
      children: [
        const Expanded(child: Divider(height: 1, color: AppColors.gainsboro)),
        Container(
          margin: const EdgeInsets.symmetric(horizontal: 10),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          decoration: BoxDecoration(color: AppColors.isabelline, borderRadius: BorderRadius.circular(4)),
          child: Text(
            label,
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.onyx),
          ),
        ),
        const Expanded(child: Divider(height: 1, color: AppColors.gainsboro)),
      ],
    ),
  );
}

class RiskPageScaffold extends StatelessWidget {
  const RiskPageScaffold({
    super.key,
    required this.title,
    required this.body,
    this.trailing,
    this.below,
    this.bottom,
    this.appBar,
  });

  final String title;
  final Widget? trailing;

  final Widget? below;
  final Widget body;
  final Widget? bottom;
  final PreferredSizeWidget? appBar;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.white,
    appBar: appBar,
    body: Column(
      children: [
        Container(
          decoration: const BoxDecoration(
            color: AppColors.white,
            boxShadow: [BoxShadow(color: Color(0x14000000), blurRadius: 4, offset: Offset(0, 2))],
          ),
          padding: const EdgeInsets.only(right: 16),
          constraints: const BoxConstraints(minHeight: 48),
          child: Row(
            children: [
              Expanded(
                child: InkWell(
                  onTap: () => Navigator.maybePop(context),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(10, 12, 8, 12),
                    child: Row(
                      children: [
                        const Icon(Icons.chevron_left, color: AppColors.onyx, size: 24),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: AppColors.onyx),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              ?trailing,
            ],
          ),
        ),
        ?below,
        Expanded(child: body),
      ],
    ),
    bottomNavigationBar: bottom,
  );
}
