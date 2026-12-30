import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_colors.dart';
import 'feedback.dart';

class AuthScaffold extends StatelessWidget {
  const AuthScaffold({
    super.key,
    required this.children,
    this.title,
    this.onBack,
    this.loading = false,
    this.showLogo = false,
    this.footer,
  });

  final List<Widget> children;

  final String? title;
  final VoidCallback? onBack;
  final bool loading;
  final bool showLogo;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: LoadingOverlay(
        loading: loading,
        child: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [AppColors.white, Color(0xFFF4D7F4)],
            ),
          ),
          child: CustomPaint(
            painter: const _BoltPainter(),
            child: SafeArea(
              child: LayoutBuilder(
                builder: (context, c) => SingleChildScrollView(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: c.maxHeight),
                    child: IntrinsicHeight(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (title != null) _BackHeader(title: title!, onBack: onBack),
                            if (showLogo) ...[
                              const SizedBox(height: 24),
                              Image.asset(
                                'assets/images/ic_logo.png',
                                width: 191,
                                height: 61,
                                alignment: Alignment.centerLeft,
                              ),
                            ],
                            ...children,
                            if (footer != null) ...[const Spacer(), const SizedBox(height: 24), footer!],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BoltPainter extends CustomPainter {
  const _BoltPainter();

  static const _points = [
    Offset(231, 170), Offset(189, 0), Offset(-69, 0), Offset(70, 170), //
    Offset(0, 195), Offset(360, 593), Offset(138, 195),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 360, sy = size.height / 693;
    final path = Path()..addPolygon([for (final p in _points) Offset(p.dx * sx, p.dy * sy)], true);
    canvas.drawPath(path, Paint()..color = AppColors.appThemeDark.withValues(alpha: 0.03));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _BackHeader extends StatelessWidget {
  const _BackHeader({required this.title, this.onBack});

  final String title;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 24),
    child: InkWell(
      onTap: onBack,
      child: Row(
        children: [
          if (onBack != null) ...[
            const Icon(Icons.arrow_back, color: AppColors.onyx, size: 24),
            const SizedBox(width: 18),
          ],
          Text(title, style: AuthText.header),
        ],
      ),
    ),
  );
}

class AuthText {
  AuthText._();

  static const header = TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.onyx);
  static const headline = TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: AppColors.onyx, height: 1.15);
  static const subtitle = TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.onyx);
  static const body = TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: AppColors.onyx);
  static const link = TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.appThemeDark);
}

class PrimaryButton extends StatelessWidget {
  const PrimaryButton({super.key, required this.label, required this.enabled, required this.onPressed});

  final String label;
  final bool enabled;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: enabled ? 1 : 0.4,
      child: SizedBox(
        width: double.infinity,
        height: 44,
        child: TextButton(
          onPressed: enabled ? onPressed : null,
          style: TextButton.styleFrom(
            backgroundColor: AppColors.appThemeDark,
            disabledBackgroundColor: AppColors.appThemeDark,
            foregroundColor: AppColors.white,
            disabledForegroundColor: AppColors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            textStyle: const TextStyle(fontFamily: 'Montserrat', fontSize: 13, fontWeight: FontWeight.w700),
          ),
          child: Text(label.toUpperCase()),
        ),
      ),
    );
  }
}

InputDecoration authFieldDecoration(String label, {Widget? suffixIcon}) => InputDecoration(
  labelText: label,
  labelStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Color(0xFF6E6E73)),
  filled: false,
  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
  suffixIcon: suffixIcon,
  enabledBorder: OutlineInputBorder(
    borderRadius: BorderRadius.circular(8),
    borderSide: const BorderSide(color: Color(0xFF8E8A93)),
  ),
  disabledBorder: OutlineInputBorder(
    borderRadius: BorderRadius.circular(8),
    borderSide: const BorderSide(color: AppColors.gainsboro),
  ),
  focusedBorder: OutlineInputBorder(
    borderRadius: BorderRadius.circular(8),
    borderSide: const BorderSide(color: AppColors.appThemeDark, width: 1.5),
  ),
);

class PhoneField extends StatelessWidget {
  const PhoneField({super.key, required this.controller, this.enabled = true, this.onChanged});

  final TextEditingController controller;
  final bool enabled;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      enabled: enabled,
      onChanged: onChanged,
      keyboardType: TextInputType.phone,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(10)],
      style: _fieldStyle,
      decoration: authFieldDecoration('Mobile Number'),
    );
  }
}

class PinField extends StatefulWidget {
  const PinField({
    super.key,
    required this.controller,
    this.label = 'Pin',
    this.enabled = true,
    this.onChanged,
    this.obscure,
  });

  final TextEditingController controller;
  final String label;
  final bool enabled;
  final ValueChanged<String>? onChanged;

  final bool? obscure;

  @override
  State<PinField> createState() => _PinFieldState();
}

class _PinFieldState extends State<PinField> {
  bool _hidden = true;

  @override
  Widget build(BuildContext context) {
    final external = widget.obscure;
    return TextField(
      controller: widget.controller,
      enabled: widget.enabled,
      onChanged: widget.onChanged,
      obscureText: external ?? _hidden,
      keyboardType: TextInputType.number,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(4)],
      style: _fieldStyle,
      decoration: authFieldDecoration(
        widget.label,
        suffixIcon: external != null
            ? null
            : IconButton(
                icon: Icon(_hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                onPressed: () => setState(() => _hidden = !_hidden),
              ),
      ),
    );
  }
}

const _fieldStyle = TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.onyx);

class OtpInput extends StatefulWidget {
  const OtpInput({super.key, required this.controller, this.length = 6, this.enabled = true, this.onChanged});

  final TextEditingController controller;
  final int length;
  final bool enabled;
  final ValueChanged<String>? onChanged;

  @override
  State<OtpInput> createState() => _OtpInputState();
}

class _OtpInputState extends State<OtpInput> {
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_rebuild);
    _focus.addListener(_rebuild);
  }

  void _rebuild() => setState(() {});

  @override
  void dispose() {
    widget.controller.removeListener(_rebuild);
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = widget.controller.text;
    return GestureDetector(
      onTap: () => _focus.requestFocus(),
      child: Stack(
        children: [
          // Invisible field that actually receives input.
          Opacity(
            opacity: 0,
            child: TextField(
              controller: widget.controller,
              focusNode: _focus,
              enabled: widget.enabled,
              autofocus: true,
              onChanged: widget.onChanged,
              keyboardType: TextInputType.number,
              autofillHints: const [AutofillHints.oneTimeCode],
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(widget.length),
              ],
            ),
          ),
          // Boxes are 44 wide but shrink to fit narrow spaces (e.g. the Verify Email dialog on a
          // 360dp phone), keeping at least an 8px gap.
          LayoutBuilder(
            builder: (context, c) {
              final box = ((c.maxWidth - 8 * (widget.length - 1)) / widget.length).clamp(28.0, 44.0);
              return Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: List.generate(widget.length, (i) {
                  final active = _focus.hasFocus && i == text.length.clamp(0, widget.length - 1);
                  return Container(
                    width: box,
                    height: 48,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: AppColors.white,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: active ? AppColors.appThemeDark : AppColors.gainsboro,
                        width: active ? 1.5 : 1,
                      ),
                    ),
                    child: Text(
                      i < text.length ? text[i] : '',
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.onyx),
                    ),
                  );
                }),
              );
            },
          ),
        ],
      ),
    );
  }
}

class LinkText extends StatelessWidget {
  const LinkText({super.key, required this.prefix, required this.link, required this.onTap});

  final String prefix;
  final String link;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Text.rich(
        TextSpan(
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: AppColors.sonicSilver),
          children: [
            TextSpan(text: prefix),
            TextSpan(
              text: link,
              style: const TextStyle(fontWeight: FontWeight.w600, color: AppColors.appThemeDark),
              recognizer: TapGestureRecognizer()..onTap = onTap,
            ),
          ],
        ),
      ),
    );
  }
}
