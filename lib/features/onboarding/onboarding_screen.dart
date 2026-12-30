import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/routes.dart';
import '../../core/storage/app_storage.dart';
import '../../core/storage/pref_keys.dart';
import '../../core/theme/app_colors.dart';

class _Slide {
  const _Slide(this.image, this.title, this.highlights);
  final String image;
  final String title;
  final List<String> highlights;
}

const _slides = [
  _Slide('onboarding_home_screen', 'Revamped Design for quick\naccess to Transaction\n& Payments details', [
    'Transaction',
    'Payments',
  ]),
  _Slide('onboarding_transaction_settlement', 'Get Instant Transaction\n& Settlement\nNotification', [
    'Transaction',
    'Settlement',
    'Notification',
  ]),
  _Slide('onboarding_chargeslip', 'Instant access to Customer\nand Merchant\nChargeslip', ['Chargeslip']),
  _Slide('onboarding_static_chargeslip', 'Instant access to\nSQR\nTransactions', ['SQR', 'Transactions']),
  _Slide('onboarding_report', 'Track your Transaction\n& view Settlement\nreports in a convenient way', [
    'Transaction',
    'Settlement',
  ]),
  _Slide('onboarding_risk_hold', 'Raise, track and view your\nService Request\nseamlessly', ['Service', 'Request']),
  _Slide('onboarding_profile', 'Voice out when transactions\nare made via\nQR', ['QR']),
];

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final _pager = PageController();
  int _page = 0;

  bool get _isLast => _page == _slides.length - 1;

  @override
  void dispose() {
    _pager.dispose();
    super.dispose();
  }

  void _go(int delta) =>
      _pager.animateToPage(_page + delta, duration: const Duration(milliseconds: 300), curve: Curves.easeOut);

  Future<void> _done() async {
    await ref.read(appStorageProvider).put(PrefKeys.isOnboardingCompleted, true);
    if (mounted) context.go(Routes.login);
  }

  @override
  Widget build(BuildContext context) {
    // Android fragment_on_boarding: white page, 300 dp pink panel (rounded top) behind the
    // bottom of each slide, Previous · dots · Next along the bottom edge.
    return Scaffold(
      backgroundColor: AppColors.white,
      body: SafeArea(
        child: Stack(
          children: [
            const Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: 300,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Color(0xFFE6CCE6),
                  borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
                ),
              ),
            ),
            Column(
              children: [
                Expanded(
                  child: PageView.builder(
                    controller: _pager,
                    itemCount: _slides.length,
                    onPageChanged: (i) => setState(() => _page = i),
                    itemBuilder: (_, i) => _SlideView(_slides[i]),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
                  child: Row(
                    children: [
                      TextButton(
                        onPressed: _page == 0 ? null : () => _go(-1),
                        child: Text(
                          'Previous',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w500,
                            color: _page == 0 ? AppColors.tropicalViolet : AppColors.appThemeDark,
                          ),
                        ),
                      ),
                      Expanded(
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            // Android indicator_item: 12 dp circles, current one dark purple.
                            for (var i = 0; i < _slides.length; i++)
                              AnimatedContainer(
                                duration: const Duration(milliseconds: 200),
                                margin: const EdgeInsets.symmetric(horizontal: 2.5),
                                width: 12,
                                height: 12,
                                decoration: BoxDecoration(
                                  color: i == _page ? AppColors.appThemeDark : AppColors.tropicalViolet,
                                  shape: BoxShape.circle,
                                ),
                              ),
                          ],
                        ),
                      ),
                      TextButton(
                        onPressed: _isLast ? _done : () => _go(1),
                        child: Text(
                          _isLast ? 'Done' : 'Next',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w500,
                            color: AppColors.appThemeDark,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SlideView extends StatelessWidget {
  const _SlideView(this.slide);

  final _Slide slide;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 40, 16, 8),
      child: Column(
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Image.asset('assets/images/${slide.image}.png', fit: BoxFit.contain),
            ),
          ),
          const SizedBox(height: 8),
          Text.rich(_highlighted(slide), textAlign: TextAlign.center),
        ],
      ),
    );
  }

  static TextSpan _highlighted(_Slide s) {
    const base = TextStyle(fontSize: 20, fontWeight: FontWeight.w500, color: AppColors.onyx, height: 1.4);
    const strong = TextStyle(fontWeight: FontWeight.w700, color: AppColors.appThemeDark);

    final ranges = <(int, int)>[];
    for (final h in s.highlights) {
      final i = s.title.indexOf(h);
      if (i >= 0) ranges.add((i, i + h.length));
    }
    ranges.sort((a, b) => a.$1.compareTo(b.$1));

    final spans = <TextSpan>[];
    var pos = 0;
    for (final (start, end) in ranges) {
      if (start < pos) continue;
      spans
        ..add(TextSpan(text: s.title.substring(pos, start)))
        ..add(TextSpan(text: s.title.substring(start, end), style: strong));
      pos = end;
    }
    spans.add(TextSpan(text: s.title.substring(pos)));
    return TextSpan(style: base, children: spans);
  }
}
