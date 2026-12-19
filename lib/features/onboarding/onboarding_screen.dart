import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../l10n/arb_consts.dart';
import '../common/widgets.dart';
import '../help/help_screen.dart';

/// Короткий интерактивный гид первого запуска с возможностью пропуска.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final PageController _pageController = PageController();
  int _page = 0;

  static final List<(String, String)> _pages = [
    (ArbStrings.onboardingPage1Title, ArbStrings.onboardingPage1Body),
    (ArbStrings.onboardingPage2Title, ArbStrings.onboardingPage2Body),
    (ArbStrings.onboardingPage3Title, ArbStrings.onboardingPage3Body),
    (ArbStrings.onboardingPage4Title, ArbStrings.onboardingPage4Body),
    (ArbStrings.onboardingPage5Title, ArbStrings.onboardingPage5Body),
  ];

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _finish() async {
    await AppFlags.markOnboardingSeen();
    if (mounted) Navigator.of(context).pop(true);
  }

  void _next() {
    if (_page >= _pages.length - 1) {
      _finish();
      return;
    }
    _pageController.nextPage(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    final isLast = _page == _pages.length - 1;
    return Scaffold(
      key: const ValueKey('onboarding-screen'),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      ArbStrings.onboardingTitle,
                      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
                    ),
                  ),
                  TextButton(
                    key: const ValueKey('onboarding-skip'),
                    onPressed: _finish,
                    child: const Text(ArbStrings.onboardingSkip),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Expanded(
                child: PageView.builder(
                  controller: _pageController,
                  itemCount: _pages.length,
                  onPageChanged: (index) => setState(() => _page = index),
                  itemBuilder: (context, index) {
                    final item = _pages[index];
                    return Panel(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            width: 46,
                            height: 46,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: AppColors.accent.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              '${index + 1}',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w900,
                                color: AppColors.accent,
                              ),
                            ),
                          ),
                          const SizedBox(height: 14),
                          Text(
                            item.$1,
                            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            item.$2,
                            style: TextStyle(
                              fontSize: 12.5,
                              color: AppColors.textMuted,
                              height: 1.4,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 0; i < _pages.length; i++)
                    Container(
                      width: i == _page ? 18 : 7,
                      height: 7,
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      decoration: BoxDecoration(
                        color: i == _page ? AppColors.accent : AppColors.border,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              FilledButton(
                key: ValueKey(isLast ? 'onboarding-start' : 'onboarding-next'),
                onPressed: _next,
                child: Text(isLast ? ArbStrings.onboardingStart : ArbStrings.onboardingNext),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
