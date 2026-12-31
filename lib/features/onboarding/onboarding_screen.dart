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
      duration: const Duration(milliseconds: 280),
      curve: AppMotion.curve,
    );
  }

  @override
  Widget build(BuildContext context) {
    final isLast = _page == _pages.length - 1;
    return Scaffold(
      key: const ValueKey('onboarding-screen'),
      body: AppBackground(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const AppLogoMark(size: 32),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            ArbStrings.onboardingTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.title(size: 17, color: AppColors.text),
                          ),
                        ),
                        TextButton(
                          key: const ValueKey('onboarding-skip'),
                          onPressed: _finish,
                          child: const Text(ArbStrings.onboardingSkip),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    // Прогресс-бар: плавно растёт по мере пролистывания.
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: SizedBox(
                        height: 4,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            ColoredBox(color: AppColors.surfaceHigher),
                            TweenAnimationBuilder<double>(
                              tween: Tween(end: (_page + 1) / _pages.length),
                              duration: MotionScope.reduceMotionOf(context)
                                  ? Duration.zero
                                  : AppMotion.normal,
                              curve: AppMotion.curve,
                              builder: (context, value, _) => FractionallySizedBox(
                                alignment: Alignment.centerLeft,
                                widthFactor: value,
                                child: DecoratedBox(
                                  decoration: BoxDecoration(gradient: AppGradients.accent()),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Expanded(
                      child: AnimatedBuilder(
                        animation: _pageController,
                        builder: (context, _) {
                          double page = _page.toDouble();
                          if (_pageController.hasClients && _pageController.position.hasContentDimensions) {
                            page = _pageController.page ?? page;
                          }
                          return PageView.builder(
                            controller: _pageController,
                            itemCount: _pages.length,
                            onPageChanged: (index) => setState(() => _page = index),
                            itemBuilder: (context, index) {
                              final item = _pages[index];
                              final delta = (page - index).clamp(-1.0, 1.0);
                              return _OnboardingSlide(
                                index: index,
                                title: item.$1,
                                body: item.$2,
                                parallax: delta,
                              );
                            },
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        for (var i = 0; i < _pages.length; i++)
                          AnimatedContainer(
                            duration: MotionScope.reduceMotionOf(context)
                                ? Duration.zero
                                : AppMotion.normal,
                            curve: AppMotion.curve,
                            width: i == _page ? 22 : 7,
                            height: 7,
                            margin: const EdgeInsets.symmetric(horizontal: 3),
                            decoration: BoxDecoration(
                              color: i == _page ? AppColors.accent : AppColors.border,
                              borderRadius: BorderRadius.circular(4),
                              boxShadow: i == _page ? AppShadows.glow(null, 0.3) : null,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    GradientButton(
                      key: ValueKey(isLast ? 'onboarding-start' : 'onboarding-next'),
                      label: isLast ? ArbStrings.onboardingStart : ArbStrings.onboardingNext,
                      icon: isLast ? Icons.flag_rounded : Icons.arrow_forward_rounded,
                      onPressed: _next,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _OnboardingSlide extends StatelessWidget {
  const _OnboardingSlide({
    required this.index,
    required this.title,
    required this.body,
    required this.parallax,
  });

  final int index;
  final String title;
  final String body;
  final double parallax;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final shortScreen = constraints.maxHeight < 300;
        final illustrationHeight = shortScreen
            ? (constraints.maxHeight * 0.36).clamp(64.0, 110.0)
            : (constraints.maxHeight * 0.40).clamp(96.0, 190.0);
        return SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
          child: Panel(
            variant: PanelVariant.hero,
            padding: EdgeInsets.all(shortScreen ? 12 : 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Transform.translate(
                  offset: Offset(parallax * 44, 0),
                  child: OnboardingIllustration(index: index, height: illustrationHeight),
                ),
                SizedBox(height: shortScreen ? 6 : 12),
                Row(
                  children: [
                    GlassChip(
                      label: '${index + 1} / 5',
                      icon: Icons.auto_awesome_rounded,
                      dense: shortScreen,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.title(size: shortScreen ? 15 : 19, color: AppColors.text),
                      ),
                    ),
                  ],
                ),
                SizedBox(height: shortScreen ? 4 : 8),
                Text(
                  body,
                  style: AppTypography.body(
                    size: shortScreen ? 11 : 12.5,
                    color: AppColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
