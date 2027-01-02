import 'dart:math' as math;

import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../app/ui/cutscene/cutscene_script.dart';
import '../../app/ui/scenes/cutscene_backdrops.dart';
import '../../l10n/arb_consts.dart';

const Color _ink = Color(0xFFF5F7FB);
const Color _inkMuted = Color(0xFFC2CADB);
const Color _gold = Color(0xFFFFC857);
const Color _darkCard = Color(0xCC0B1220);

/// Собирает сценарий кат-сцены по запросу sim-ядра (`CutsceneCue`).
/// Неизвестные сцены получают универсальную «афишу» без падения.
CutsceneScript buildCutsceneScript(CutsceneCue cue, {GameData? data, CareerState? career}) {
  final colors = _clubColors(data, cue);
  switch (cue.sceneId) {
    case 'signing_presentation':
      return _signing(cue, colors);
    case 'trophy_lift':
      return _trophy(cue, colors);
    case 'award_gala':
      return _awardGala(cue, colors);
    case 'board_ultimatum':
      return _boardUltimatum(cue, colors);
    case 'season_kickoff':
      return _seasonKickoff(cue, colors);
    case 'matchday_tunnel':
      return _matchdayTunnel(cue, colors);
    case 'injury_comeback':
      return _injuryComeback(cue, colors);
    case 'veteran_farewell':
      return _veteranFarewell(cue, colors);
    case 'academy_debut':
      return _academyDebut(cue, colors);
    case 'deadline_finale':
      return _deadlineFinale(cue, colors);
    case 'player_debut':
      return _playerDebut(cue, colors);
    case 'career_film':
      return _careerFilm(cue, colors, career);
    case 'takeover_unveiled':
      return _takeover(cue, colors);
    case 'stadium_opening':
      return _stadiumOpening(cue, colors);
    case 'promotion_parade':
      return _promotion(cue, colors);
    case 'derby_tifo':
      return _derbyTifo(cue, colors);
    default:
      return _generic(cue, colors);
  }
}

class _Colors {
  const _Colors(this.primary, this.secondary);

  final Color primary;
  final Color secondary;
}

_Colors _clubColors(GameData? data, CutsceneCue cue) {
  final clubId = cue.params['clubId'];
  final club = clubId == null ? null : data?.clubById(clubId);
  return _Colors(
    colorFromHex(club?.colors.primary ?? '#1B5E20'),
    colorFromHex(club?.colors.secondary ?? '#FFFFFF'),
  );
}

CutsceneShot _shot(
  double seconds,
  Widget Function(BuildContext context, CutsceneFrame frame) builder, {
  String? sfx,
  String? haptic,
  String caption = '',
}) {
  return CutsceneShot(
    duration: Duration(milliseconds: (seconds * 1000).round()),
    builder: builder,
    sfx: sfx,
    haptic: haptic,
    caption: caption,
  );
}

// ─────────────────────────── ОБЩИЕ ЭЛЕМЕНТЫ ───────────────────────────

/// Полноэкранная сцена: фон + затемнение + эффекты + контент по центру.
Widget _scene(
  BuildContext context,
  CutsceneFrame frame, {
  required CutsceneBackdrop backdrop,
  required _Colors colors,
  required Widget child,
  bool confetti = false,
  bool flashes = false,
  Color? accent,
}) {
  return LayoutBuilder(
    builder: (context, constraints) {
      final compact = constraints.maxHeight < 430 || constraints.maxWidth < 560;
      return Stack(
        fit: StackFit.expand,
        children: [
          CutsceneBackdropView(
            backdrop: backdrop,
            primary: colors.primary,
            secondary: colors.secondary,
            accent: accent,
            progress: frame.local,
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.black.withValues(alpha: 0.42),
                  Colors.black.withValues(alpha: 0.30),
                  Colors.black.withValues(alpha: 0.58),
                ],
              ),
            ),
          ),
          if (confetti)
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(
                  painter: _ConfettiPainter(
                    progress: frame.local,
                    colors: [colors.primary, colors.secondary, _gold, Colors.white],
                    seed: frame.cue.id.hashCode,
                  ),
                ),
              ),
            ),
          if (flashes)
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(
                  painter: _FlashPainter(
                    progress: frame.local,
                    seed: frame.cue.id.hashCode,
                  ),
                ),
              ),
            ),
          Center(
            child: SingleChildScrollView(
              physics: const NeverScrollableScrollPhysics(),
              padding: EdgeInsets.symmetric(horizontal: compact ? 18 : 30, vertical: compact ? 34 : 44),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 620),
                child: DefaultTextStyle(
                  style: const TextStyle(color: _ink, fontFamily: 'Manrope'),
                  child: child,
                ),
              ),
            ),
          ),
        ],
      );
    },
  );
}

Widget _headline(String text, {double size = 34, Color color = _ink, TextAlign align = TextAlign.center, Key? key}) {
  return Text(
    text,
    key: key,
    textAlign: align,
    maxLines: 3,
    overflow: TextOverflow.ellipsis,
    style: TextStyle(
      fontFamily: AppTypography.displayFamily,
      fontSize: size,
      height: 1.05,
      letterSpacing: 0.6,
      color: color,
      shadows: const [Shadow(color: Colors.black54, blurRadius: 12, offset: Offset(0, 3))],
    ),
  );
}

Widget _subline(String text, {double size = 14, Color color = _inkMuted, TextAlign align = TextAlign.center, int maxLines = 3, Key? key}) {
  return Text(
    text,
    key: key,
    textAlign: align,
    maxLines: maxLines,
    overflow: TextOverflow.ellipsis,
    style: TextStyle(fontSize: size, height: 1.3, fontWeight: FontWeight.w700, color: color),
  );
}

Widget _glassCard({required Widget child, Color? accent, EdgeInsets? padding}) {
  final tint = accent ?? Colors.white;
  return Container(
    padding: padding ?? const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    decoration: BoxDecoration(
      color: _darkCard,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: tint.withValues(alpha: 0.45), width: 1.3),
      boxShadow: [BoxShadow(color: tint.withValues(alpha: 0.18), blurRadius: 22, spreadRadius: 1)],
    ),
    child: child,
  );
}

Widget _pill(String text, {Color color = _gold, IconData? icon}) {
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.16),
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: color.withValues(alpha: 0.55)),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 4),
        ],
        Flexible(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: color, letterSpacing: 0.3),
          ),
        ),
      ],
    ),
  );
}

Widget _kicker(String text, {Color color = _gold}) {
  return Text(
    text.toUpperCase(),
    textAlign: TextAlign.center,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, letterSpacing: 2.2, color: color),
  );
}

// ─────────────────────────── 0.52.0: ВОСЕМЬ СЦЕН ───────────────────────────

CutsceneScript _signing(CutsceneCue cue, _Colors colors) {
  String p(String k, [String f = '']) => cue.params[k] ?? f;
  final playerName = p('playerName', ArbStrings.cutscenePlayerFallback);
  final position = p('position');
  final overall = p('overall');
  final fee = p('fee');
  final years = p('years');
  final number = p('number');
  final clubName = p('clubName', ArbStrings.cutsceneClubFallback);
  return CutsceneScript(
    sceneId: cue.sceneId,
    title: ArbStrings.cutsceneSigningTitle,
    shots: [
      _shot(0.9, (context, f) => _scene(
            context, f,
            backdrop: CutsceneBackdrop.desk,
            colors: colors,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _kicker(ArbStrings.cutsceneSigningKicker),
                const SizedBox(height: 12),
                _glassCard(
                  accent: _gold,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
                    child: Text(
                      'DONE',
                      style: TextStyle(
                        fontFamily: AppTypography.displayFamily,
                        fontSize: 34,
                        letterSpacing: 4,
                        color: _gold,
                        height: 1.1,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                _subline(playerName, size: 16),
              ],
            ),
          ), sfx: 'card', haptic: 'light', caption: ArbStrings.cutsceneSigningTitle),
      _shot(1.2, (context, f) => _scene(
            context, f,
            backdrop: CutsceneBackdrop.pitchDay,
            colors: colors,
            flashes: true,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _glassCard(
                  accent: colors.primary,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        number == '0' ? '★' : '#$number',
                        style: TextStyle(
                          fontFamily: AppTypography.displayFamily,
                          fontSize: 44,
                          color: Color.lerp(colors.secondary, Colors.white, 0.5),
                          height: 1.05,
                        ),
                      ),
                      const SizedBox(height: 4),
                      _headline(playerName, size: 26),
                      const SizedBox(height: 6),
                      Wrap(
                        alignment: WrapAlignment.center,
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          if (position.isNotEmpty) _pill(position, color: _ink),
                          if (overall.isNotEmpty) _pill(ArbStrings.cutsceneOverall(overall), color: _gold),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ), sfx: 'save', haptic: 'light'),
      _shot(1.5, (context, f) => _scene(
            context, f,
            backdrop: CutsceneBackdrop.pitchDay,
            colors: colors,
            confetti: true,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _headline(ArbStrings.cutsceneSigningWelcome(clubName), size: 28, key: const ValueKey('cutscene-signing-welcome')),
                const SizedBox(height: 10),
                _subline([
                  if (fee.isNotEmpty) fee,
                  if (years.isNotEmpty) ArbStrings.cutsceneContractYears(years),
                ].join(' · '), size: 14),
              ],
            ),
          ), sfx: 'crowd', haptic: 'medium'),
    ],
  );
}

CutsceneScript _trophy(CutsceneCue cue, _Colors colors) {
  String p(String k, [String f = '']) => cue.params[k] ?? f;
  final competition = p('competitionName', ArbStrings.cutsceneTrophyTitle);
  final clubName = p('clubName', ArbStrings.cutsceneClubFallback);
  final season = p('season');
  return CutsceneScript(
    sceneId: cue.sceneId,
    title: ArbStrings.cutsceneTrophyTitle,
    shots: [
      _shot(1.2, (context, f) => _scene(
            context, f,
            backdrop: CutsceneBackdrop.stadiumNight,
            colors: colors,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _kicker(season),
                const SizedBox(height: 8),
                _headline(competition, size: 30),
                const SizedBox(height: 8),
                _subline(clubName, size: 16),
              ],
            ),
          ), sfx: 'whistle', haptic: 'medium', caption: ArbStrings.cutsceneTrophyTitle),
      _shot(2.2, (context, f) => _scene(
            context, f,
            backdrop: CutsceneBackdrop.podium,
            colors: colors,
            confetti: true,
            accent: _gold,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _headline(ArbStrings.cutsceneChampions, size: 44, color: _gold, key: const ValueKey('cutscene-champions')),
                const SizedBox(height: 8),
                _subline('$clubName · $season', size: 15),
              ],
            ),
          ), sfx: 'goal', haptic: 'heavy'),
      _shot(1.4, (context, f) => _scene(
            context, f,
            backdrop: CutsceneBackdrop.stadiumNight,
            colors: colors,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.emoji_events_rounded, size: 46, color: _gold),
                const SizedBox(height: 8),
                _headline(competition, size: 24),
                const SizedBox(height: 6),
                _subline(ArbStrings.cutsceneTrophyThanks(clubName), size: 13),
              ],
            ),
          )),
    ],
  );
}

CutsceneScript _awardGala(CutsceneCue cue, _Colors colors) {
  String p(String k, [String f = '']) => cue.params[k] ?? f;
  final season = p('season');
  final pos = p('playerOfSeason');
  final scorer = p('topScorer');
  final scorerGoals = p('topScorerGoals');
  final young = p('youngPlayer');
  Widget row(String label, String name, IconData icon, Color color, {String? trailing}) {
    if (name.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: color.withValues(alpha: 0.18),
              border: Border.all(color: color.withValues(alpha: 0.7)),
            ),
            child: Icon(icon, size: 18, color: color),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: color, letterSpacing: 0.4)),
                Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: _ink)),
              ],
            ),
          ),
          if (trailing != null && trailing.isNotEmpty)
            Text(trailing, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: _gold)),
        ],
      ),
    );
  }

  return CutsceneScript(
    sceneId: cue.sceneId,
    title: ArbStrings.cutsceneAwardsTitle,
    shots: [
      _shot(1.0, (context, f) => _scene(
            context, f,
            backdrop: CutsceneBackdrop.podium,
            colors: colors,
            accent: _gold,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _kicker(ArbStrings.cutsceneAwardsTitle, color: _gold),
                const SizedBox(height: 8),
                _headline(ArbStrings.cutsceneAwardsSeason(season), size: 28),
              ],
            ),
          ), sfx: 'click', haptic: 'light', caption: ArbStrings.cutsceneAwardsTitle),
      _shot(2.2, (context, f) => _scene(
            context, f,
            backdrop: CutsceneBackdrop.podium,
            colors: colors,
            confetti: true,
            accent: _gold,
            child: _glassCard(
              accent: _gold,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  row(ArbStrings.cutsceneAwardPlayer, pos, Icons.emoji_events_rounded, _gold),
                  row(ArbStrings.cutsceneAwardScorer, scorer, Icons.sports_soccer_rounded, _gold, trailing: scorerGoals.isEmpty ? null : ArbStrings.cutsceneGoalsCount(scorerGoals)),
                  row(ArbStrings.cutsceneAwardYoung, young, Icons.auto_awesome_rounded, _gold),
                ],
              ),
            ),
          ), sfx: 'crowd', haptic: 'medium'),
      _shot(1.0, (context, f) => _scene(
            context, f,
            backdrop: CutsceneBackdrop.cityNight,
            colors: colors,
            accent: _gold,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.military_tech_rounded, size: 44, color: _gold),
                const SizedBox(height: 8),
                _headline(ArbStrings.cutsceneAwardsPride, size: 24),
                const SizedBox(height: 6),
                _subline(p('clubName', ArbStrings.cutsceneClubFallback), size: 13),
              ],
            ),
          )),
    ],
  );
}

CutsceneScript _boardUltimatum(CutsceneCue cue, _Colors colors) {
  String p(String k, [String f = '']) => cue.params[k] ?? f;
  final trust = p('boardConfidence');
  final title = p('title', ArbStrings.cutsceneBoardTitle);
  final clubName = p('clubName', ArbStrings.cutsceneClubFallback);
  return CutsceneScript(
    sceneId: cue.sceneId,
    title: ArbStrings.cutsceneBoardTitle,
    shots: [
      _shot(1.2, (context, f) => _scene(
            context, f,
            backdrop: CutsceneBackdrop.boardroom,
            colors: colors,
            accent: _gold,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.mark_email_unread_rounded, size: 44, color: _gold),
                const SizedBox(height: 10),
                _kicker(ArbStrings.cutsceneBoardTitle, color: _gold),
                const SizedBox(height: 8),
                _headline(ArbStrings.cutsceneBoardUltimatum, size: 32),
                const SizedBox(height: 8),
                _subline(clubName, size: 14),
                if (trust.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  _pill(ArbStrings.cutsceneBoardTrust(trust), color: _gold, icon: Icons.shield_outlined),
                ],
              ],
            ),
          ), sfx: 'card', haptic: 'medium', caption: ArbStrings.cutsceneBoardTitle),
      _shot(1.8, (context, f) => _scene(
            context, f,
            backdrop: CutsceneBackdrop.boardroom,
            colors: colors,
            accent: _gold,
            child: _glassCard(
              accent: _gold,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _glassLabel(title),
                  const SizedBox(height: 8),
                  _subline(ArbStrings.cutsceneBoardDemand, size: 15, color: _ink),
                ],
              ),
            ),
          ), haptic: 'heavy'),
      _shot(0.9, (context, f) => _scene(
            context, f,
            backdrop: CutsceneBackdrop.boardroom,
            colors: colors,
            accent: _gold,
            child: _headline(ArbStrings.cutsceneBoardTime, size: 26, color: _gold),
          )),
    ],
  );
}

Widget _glassLabel(String text) => Text(
      text,
      textAlign: TextAlign.center,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(fontFamily: AppTypography.displayFamily, fontSize: 19, color: _gold, height: 1.15),
    );

CutsceneScript _seasonKickoff(CutsceneCue cue, _Colors colors) {
  String p(String k, [String f = '']) => cue.params[k] ?? f;
  final clubName = p('clubName', ArbStrings.cutsceneClubFallback);
  final season = p('season');
  final objective = p('objective');
  return CutsceneScript(
    sceneId: cue.sceneId,
    title: ArbStrings.cutsceneSeasonTitle,
    shots: [
      _shot(1.2, (context, f) => _scene(
            context, f,
            backdrop: CutsceneBackdrop.trainingMorning,
            colors: colors,
            accent: _gold,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _kicker(ArbStrings.cutsceneSeasonTitle, color: _gold),
                const SizedBox(height: 8),
                _headline(clubName, size: 30),
                const SizedBox(height: 6),
                _subline(ArbStrings.cutsceneSeasonLabel(season), size: 15),
              ],
            ),
          ), sfx: 'whistle', haptic: 'light', caption: ArbStrings.cutsceneSeasonTitle),
      _shot(1.4, (context, f) => _scene(
            context, f,
            backdrop: CutsceneBackdrop.trainingMorning,
            colors: colors,
            accent: _gold,
            child: _glassCard(
              accent: _gold,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.flag_rounded, size: 26, color: _gold),
                  const SizedBox(height: 6),
                  _subline(objective.isEmpty ? clubName : ArbStrings.cutsceneObjective(objective), size: 16, color: _ink, maxLines: 3),
                ],
              ),
            ),
          )),
      _shot(0.9, (context, f) => _scene(
            context, f,
            backdrop: CutsceneBackdrop.pitchDay,
            colors: colors,
            accent: _gold,
            confetti: true,
            child: _headline(ArbStrings.cutsceneForward(clubName), size: 28, color: _gold),
          ), sfx: 'crowd', haptic: 'medium'),
    ],
  );
}

CutsceneScript _matchdayTunnel(CutsceneCue cue, _Colors colors) {
  String p(String k, [String f = '']) => cue.params[k] ?? f;
  final clubName = p('clubName', ArbStrings.cutsceneClubFallback);
  final opponent = p('opponentName', ArbStrings.cutsceneOpponentFallback);
  final competition = p('competitionName');
  final derby = cue.params['derby'] == '1';
  final title = derby ? ArbStrings.cutsceneDerbyTitle : ArbStrings.cutsceneMatchdayTitle;
  return CutsceneScript(
    sceneId: cue.sceneId,
    title: title,
    shots: [
      _shot(1.4, (context, f) => _scene(
            context, f,
            backdrop: CutsceneBackdrop.tunnel,
            colors: colors,
            accent: colors.primary,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _kicker(title, color: _gold),
                const SizedBox(height: 10),
                _headline('$clubName — $opponent', size: 26),
                if (competition.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  _subline(competition, size: 14),
                ],
              ],
            ),
          ), sfx: 'crowd', haptic: 'medium', caption: title),
      _shot(1.3, (context, f) => _scene(
            context, f,
            backdrop: CutsceneBackdrop.stadiumNight,
            colors: colors,
            accent: _gold,
            flashes: true,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _headline(ArbStrings.cutsceneKickoffTime, size: 30, color: _gold),
                const SizedBox(height: 8),
                _subline('$clubName — $opponent', size: 15),
              ],
            ),
          ), sfx: 'whistle', haptic: 'heavy'),
    ],
  );
}

CutsceneScript _injuryComeback(CutsceneCue cue, _Colors colors) {
  String p(String k, [String f = '']) => cue.params[k] ?? f;
  final playerName = p('playerName', ArbStrings.cutscenePlayerFallback);
  final weeks = p('weeks');
  return CutsceneScript(
    sceneId: cue.sceneId,
    title: ArbStrings.cutsceneComebackTitle,
    shots: [
      _shot(1.1, (context, f) => _scene(
            context, f,
            backdrop: CutsceneBackdrop.medical,
            colors: colors,
            accent: _gold,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _kicker(ArbStrings.cutsceneComebackTitle, color: _gold),
                const SizedBox(height: 8),
                _headline(playerName, size: 28),
                if (weeks.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  _subline(ArbStrings.cutsceneWeeksOut(weeks), size: 13),
                ],
              ],
            ),
          ), sfx: 'click', caption: ArbStrings.cutsceneComebackTitle),
      _shot(1.4, (context, f) => _scene(
            context, f,
            backdrop: CutsceneBackdrop.pitchDay,
            colors: colors,
            accent: _gold,
            confetti: true,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.favorite_rounded, size: 38, color: _gold),
                const SizedBox(height: 8),
                _headline(ArbStrings.cutsceneComebackWelcome(playerName), size: 26),
              ],
            ),
          ), sfx: 'crowd', haptic: 'medium'),
    ],
  );
}

CutsceneScript _veteranFarewell(CutsceneCue cue, _Colors colors) {
  String p(String k, [String f = '']) => cue.params[k] ?? f;
  final playerName = p('playerName', ArbStrings.cutscenePlayerFallback);
  final clubName = p('clubName', ArbStrings.cutsceneClubFallback);
  return CutsceneScript(
    sceneId: cue.sceneId,
    title: ArbStrings.cutsceneFarewellTitle,
    shots: [
      _shot(1.4, (context, f) => _scene(
            context, f,
            backdrop: CutsceneBackdrop.stadiumNight,
            colors: colors,
            accent: _gold,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _kicker(ArbStrings.cutsceneFarewellKicker, color: _gold),
                const SizedBox(height: 8),
                _headline(playerName, size: 32),
                const SizedBox(height: 6),
                _subline(clubName, size: 14),
              ],
            ),
          ), sfx: 'crowd', caption: ArbStrings.cutsceneFarewellTitle),
      _shot(1.9, (context, f) => _scene(
            context, f,
            backdrop: CutsceneBackdrop.terrace,
            colors: colors,
            accent: _gold,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.favorite_rounded, size: 40, color: _gold),
                const SizedBox(height: 8),
                _headline(ArbStrings.cutsceneFarewellThanks, size: 32, color: _gold),
                const SizedBox(height: 8),
                _subline(playerName, size: 16),
              ],
            ),
          ), haptic: 'medium'),
      _shot(1.0, (context, f) => _scene(
            context, f,
            backdrop: CutsceneBackdrop.cityNight,
            colors: colors,
            accent: _gold,
            child: _headline(ArbStrings.cutsceneFarewellLegend(playerName), size: 22),
          )),
    ],
  );
}

// ─────────────────────────── 0.54.0 / 0.55.0: ОСТАЛЬНЫЕ СЦЕНЫ ───────────────────────────

CutsceneScript _academyDebut(CutsceneCue cue, _Colors colors) {
  String p(String k, [String f = '']) => cue.params[k] ?? f;
  final playerName = p('playerName', ArbStrings.cutscenePlayerFallback);
  final age = p('age');
  final position = p('position');
  final clubName = p('clubName', ArbStrings.cutsceneClubFallback);
  return CutsceneScript(
    sceneId: cue.sceneId,
    title: ArbStrings.cutsceneDebutTitle,
    shots: [
      _shot(1.2, (context, f) => _scene(
            context, f,
            backdrop: CutsceneBackdrop.trainingMorning,
            colors: colors,
            accent: _gold,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _kicker(ArbStrings.cutsceneDebutTitle, color: _gold),
                const SizedBox(height: 8),
                _headline(playerName, size: 30),
                const SizedBox(height: 8),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    if (age.isNotEmpty) _pill(ArbStrings.cutsceneAge(age), color: _gold),
                    if (position.isNotEmpty) _pill(position, color: _ink),
                  ],
                ),
              ],
            ),
          ), caption: ArbStrings.cutsceneDebutTitle),
      _shot(1.5, (context, f) => _scene(
            context, f,
            backdrop: CutsceneBackdrop.pitchDay,
            colors: colors,
            accent: _gold,
            confetti: true,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _headline(ArbStrings.cutsceneDebutSubtitle, size: 28, color: _gold),
                const SizedBox(height: 8),
                _subline(clubName, size: 14),
              ],
            ),
          ), sfx: 'crowd', haptic: 'medium'),
    ],
  );
}

CutsceneScript _deadlineFinale(CutsceneCue cue, _Colors colors) {
  String p(String k, [String f = '']) => cue.params[k] ?? f;
  final clubName = p('clubName', ArbStrings.cutsceneClubFallback);
  final deals = p('deals');
  return CutsceneScript(
    sceneId: cue.sceneId,
    title: ArbStrings.cutsceneDeadlineTitle,
    shots: [
      _shot(1.2, (context, f) => _scene(
            context, f,
            backdrop: CutsceneBackdrop.desk,
            colors: colors,
            accent: _gold,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _kicker(ArbStrings.cutsceneDeadlineKicker, color: _gold),
                const SizedBox(height: 8),
                _headline(ArbStrings.cutsceneDeadlineTitle, size: 32),
                const SizedBox(height: 8),
                _subline(clubName, size: 14),
              ],
            ),
          ), sfx: 'card', haptic: 'medium', caption: ArbStrings.cutsceneDeadlineTitle),
      _shot(1.5, (context, f) => _scene(
            context, f,
            backdrop: CutsceneBackdrop.boardroom,
            colors: colors,
            accent: _gold,
            child: _glassCard(
              accent: _gold,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.lock_clock_rounded, size: 32, color: _gold),
                  const SizedBox(height: 8),
                  _subline(deals.isEmpty ? ArbStrings.cutsceneDeadlineTitle : ArbStrings.cutsceneDeadlineDeals(deals), size: 16, color: _ink),
                ],
              ),
            ),
          )),
    ],
  );
}

CutsceneScript _playerDebut(CutsceneCue cue, _Colors colors) {
  String p(String k, [String f = '']) => cue.params[k] ?? f;
  final playerName = p('playerName', ArbStrings.cutscenePlayerFallback);
  final number = p('number');
  final position = p('position');
  final clubName = p('clubName', ArbStrings.cutsceneClubFallback);
  return CutsceneScript(
    sceneId: cue.sceneId,
    title: ArbStrings.cutscenePlayerDebutTitle,
    shots: [
      _shot(1.3, (context, f) => _scene(
            context, f,
            backdrop: CutsceneBackdrop.tunnel,
            colors: colors,
            accent: _gold,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _kicker(ArbStrings.cutscenePlayerDebutTitle, color: _gold),
                const SizedBox(height: 8),
                _headline(playerName, size: 32),
                const SizedBox(height: 8),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    if (number.isNotEmpty && number != '0') _pill('#$number', color: _gold),
                    if (position.isNotEmpty) _pill(position, color: _ink),
                    _pill(clubName, color: _ink),
                  ],
                ),
              ],
            ),
          ), sfx: 'whistle', haptic: 'light', caption: ArbStrings.cutscenePlayerDebutTitle),
      _shot(1.4, (context, f) => _scene(
            context, f,
            backdrop: CutsceneBackdrop.stadiumNight,
            colors: colors,
            accent: _gold,
            confetti: true,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _headline(ArbStrings.cutscenePlayerDebutSubtitle, size: 30, color: _gold),
                const SizedBox(height: 8),
                _subline(playerName, size: 15),
              ],
            ),
          ), sfx: 'crowd', haptic: 'medium'),
    ],
  );
}

CutsceneScript _careerFilm(CutsceneCue cue, _Colors colors, CareerState? career) {
  final highlights = <ChronicleEntry>[];
  if (career != null) {
    final sorted = [...career.chronicle]..sort((a, b) {
        final byWeight = b.weight.compareTo(a.weight);
        if (byWeight != 0) return byWeight;
        return b.date.compareTo(a.date);
      });
    highlights.addAll(sorted.where((e) => e.weight >= 2).take(6));
  }
  final seasons = career?.seasonHistory.length ?? 0;
  final trophies = career == null
      ? 0
      : career.chronicle.where((e) => e.kind == 'trophy' || e.kind == 'promotion').length;
  final coach = cue.params['coach'] ?? (career?.coachName ?? ArbStrings.cutsceneCoachFallback);
  final shots = <CutsceneShot>[
    _shot(1.3, (context, f) => _scene(
          context, f,
          backdrop: CutsceneBackdrop.cityNight,
          colors: colors,
          accent: _gold,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _kicker(ArbStrings.cutsceneFilmTitle, color: _gold),
              const SizedBox(height: 8),
              _headline(ArbStrings.cutsceneFilmStart, size: 30),
              const SizedBox(height: 8),
              _subline(coach, size: 16),
            ],
          ),
        ), sfx: 'click', caption: ArbStrings.cutsceneFilmTitle),
  ];
  for (final entry in highlights) {
    final backdrop = switch (entry.kind) {
      'trophy' || 'promotion' || 'award' => CutsceneBackdrop.podium,
      'transfer' => CutsceneBackdrop.desk,
      'board' || 'takeover' => CutsceneBackdrop.boardroom,
      'relegation' => CutsceneBackdrop.lockerRoom,
      _ => CutsceneBackdrop.stadiumNight,
    };
    final showConfetti = entry.weight >= 3;
    shots.add(_shot(1.7, (context, f) => _scene(
          context, f,
          backdrop: backdrop,
          colors: colors,
          accent: _gold,
          confetti: showConfetti,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _kicker(ArbStrings.cutsceneFilmSeason(entry.season), color: _gold),
              const SizedBox(height: 8),
              _headline(entry.title, size: 24),
              if (entry.text.isNotEmpty) ...[
                const SizedBox(height: 8),
                _subline(entry.text, size: 13, maxLines: 3),
              ],
            ],
          ),
        ), caption: entry.title));
  }
  shots.add(_shot(2.0, (context, f) => _scene(
        context, f,
        backdrop: CutsceneBackdrop.stadiumNight,
        colors: colors,
        accent: _gold,
        confetti: true,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.movie_filter_rounded, size: 36, color: _gold),
            const SizedBox(height: 8),
            _headline(ArbStrings.cutsceneFilmFinal(coach), size: 26, key: const ValueKey('cutscene-film-final')),
            const SizedBox(height: 10),
            _subline(ArbStrings.cutsceneFilmTotals('$seasons', '$trophies'), size: 14),
          ],
        ),
      ), sfx: 'crowd', haptic: 'heavy'));
  return CutsceneScript(
    sceneId: cue.sceneId,
    title: ArbStrings.cutsceneFilmTitle,
    shots: shots,
  );
}

CutsceneScript _takeover(CutsceneCue cue, _Colors colors) {
  String p(String k, [String f = '']) => cue.params[k] ?? f;
  final clubName = p('clubName', ArbStrings.cutsceneClubFallback);
  final amount = p('amount');
  return CutsceneScript(
    sceneId: cue.sceneId,
    title: ArbStrings.cutsceneTakeoverTitle,
    shots: [
      _shot(1.2, (context, f) => _scene(
            context, f,
            backdrop: CutsceneBackdrop.boardroom,
            colors: colors,
            accent: _gold,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.handshake_rounded, size: 42, color: _gold),
                const SizedBox(height: 8),
                _kicker(ArbStrings.cutsceneTakeoverTitle, color: _gold),
                const SizedBox(height: 8),
                _headline(clubName, size: 30),
                const SizedBox(height: 6),
                _subline(ArbStrings.cutsceneTakeoverSubtitle, size: 14),
              ],
            ),
          ), sfx: 'save', haptic: 'medium', caption: ArbStrings.cutsceneTakeoverTitle),
      _shot(1.6, (context, f) => _scene(
            context, f,
            backdrop: CutsceneBackdrop.boardroom,
            colors: colors,
            accent: _gold,
            child: _glassCard(
              accent: _gold,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.account_balance_rounded, size: 30, color: _gold),
                  const SizedBox(height: 8),
                  _subline(amount.isEmpty ? ArbStrings.cutsceneTakeoverSubtitle : ArbStrings.cutsceneTakeoverInvest(amount), size: 16, color: _ink),
                ],
              ),
            ),
          )),
    ],
  );
}

CutsceneScript _stadiumOpening(CutsceneCue cue, _Colors colors) {
  String p(String k, [String f = '']) => cue.params[k] ?? f;
  final clubName = p('clubName', ArbStrings.cutsceneClubFallback);
  final capacity = p('capacity');
  final stadium = p('stadium');
  return CutsceneScript(
    sceneId: cue.sceneId,
    title: ArbStrings.cutsceneStadiumTitle,
    shots: [
      _shot(1.3, (context, f) => _scene(
            context, f,
            backdrop: CutsceneBackdrop.cityNight,
            colors: colors,
            accent: _gold,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _kicker(ArbStrings.cutsceneStadiumTitle, color: _gold),
                const SizedBox(height: 8),
                _headline(clubName, size: 30),
                if (stadium.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  _subline(stadium, size: 14),
                ],
              ],
            ),
          ), sfx: 'whistle', haptic: 'light', caption: ArbStrings.cutsceneStadiumTitle),
      _shot(1.8, (context, f) => _scene(
            context, f,
            backdrop: CutsceneBackdrop.stadiumNight,
            colors: colors,
            accent: _gold,
            confetti: true,
            flashes: true,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.stadium_rounded, size: 42, color: _gold),
                const SizedBox(height: 8),
                _headline(ArbStrings.cutsceneStadiumTitle, size: 30, color: _gold),
                if (capacity.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  _subline(ArbStrings.cutsceneStadiumCapacity(capacity), size: 14),
                ],
              ],
            ),
          ), sfx: 'crowd', haptic: 'heavy'),
    ],
  );
}

CutsceneScript _promotion(CutsceneCue cue, _Colors colors) {
  String p(String k, [String f = '']) => cue.params[k] ?? f;
  final clubName = p('clubName', ArbStrings.cutsceneClubFallback);
  final league = p('leagueName', ArbStrings.cutsceneLeagueFallback);
  final season = p('season');
  return CutsceneScript(
    sceneId: cue.sceneId,
    title: ArbStrings.cutscenePromotionTitle,
    shots: [
      _shot(1.4, (context, f) => _scene(
            context, f,
            backdrop: CutsceneBackdrop.lockerRoom,
            colors: colors,
            accent: _gold,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _kicker(season, color: _gold),
                const SizedBox(height: 8),
                _headline(clubName, size: 30),
              ],
            ),
          ), sfx: 'crowd', haptic: 'medium', caption: ArbStrings.cutscenePromotionTitle),
      _shot(2.2, (context, f) => _scene(
            context, f,
            backdrop: CutsceneBackdrop.podium,
            colors: colors,
            accent: _gold,
            confetti: true,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.trending_up_rounded, size: 44, color: _gold),
                const SizedBox(height: 8),
                _headline(ArbStrings.cutscenePromotionLine(league), size: 30, color: _gold),
                const SizedBox(height: 8),
                _subline(clubName, size: 15),
              ],
            ),
          ), sfx: 'goal', haptic: 'heavy'),
    ],
  );
}

CutsceneScript _derbyTifo(CutsceneCue cue, _Colors colors) {
  final clubName = cue.params['clubName'] ?? ArbStrings.cutsceneClubFallback;
  final opponent = cue.params['opponentName'] ?? ArbStrings.cutsceneOpponentFallback;
  return CutsceneScript(
    sceneId: cue.sceneId,
    title: ArbStrings.cutsceneTifoTitle,
    shots: [
      _shot(2.4, (context, f) => _scene(
            context, f,
            backdrop: CutsceneBackdrop.terrace,
            colors: colors,
            accent: _gold,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _kicker(ArbStrings.cutsceneTifoTitle, color: _gold),
                const SizedBox(height: 8),
                _headline(clubName, size: 30),
                const SizedBox(height: 6),
                _subline(ArbStrings.cutsceneTifoLine, size: 14),
                const SizedBox(height: 4),
                _subline(ArbStrings.cutsceneTifoAgainst(opponent), size: 12),
              ],
            ),
          ), sfx: 'crowd', haptic: 'medium', caption: ArbStrings.cutsceneTifoTitle),
    ],
  );
}

CutsceneScript _generic(CutsceneCue cue, _Colors colors) {
  String p(String k, [String f = '']) => cue.params[k] ?? f;
  final title = p('title', ArbStrings.cutsceneDefaultTitle);
  final subtitle = p('subtitle');
  return CutsceneScript(
    sceneId: cue.sceneId,
    title: title,
    shots: [
      _shot(2.0, (context, f) => _scene(
            context, f,
            backdrop: CutsceneBackdrop.stadiumNight,
            colors: colors,
            accent: _gold,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _kicker(ArbStrings.cutsceneDefaultKicker, color: _gold),
                const SizedBox(height: 8),
                _headline(title, size: 28),
                if (subtitle.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  _subline(subtitle, size: 14),
                ],
              ],
            ),
          ), caption: title),
    ],
  );
}

/// Фильм эпохи для «Зала славы»: строится по сохранённым ключевым моментам
/// из альманаха (без состояния карьеры).
CutsceneScript buildAlmanacFilmScript({
  required String coachName,
  required String clubName,
  required List<String> highlights,
  required int seasons,
  required int trophies,
}) {
  final colors = _Colors(colorFromHex('#1B5E20'), colorFromHex('#FFFFFF'));
  final shots = <CutsceneShot>[
    _shot(1.2, (context, f) => _scene(
          context, f,
          backdrop: CutsceneBackdrop.cityNight,
          colors: colors,
          accent: _gold,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _kicker(ArbStrings.cutsceneFilmTitle, color: _gold),
              const SizedBox(height: 8),
              _headline(coachName.isEmpty ? ArbStrings.cutsceneFilmStart : coachName, size: 28),
              if (clubName.isNotEmpty) ...[
                const SizedBox(height: 8),
                _subline(clubName, size: 15),
              ],
            ],
          ),
        ), sfx: 'click', caption: ArbStrings.cutsceneFilmTitle),
  ];
  const backdrops = [
    CutsceneBackdrop.stadiumNight,
    CutsceneBackdrop.podium,
    CutsceneBackdrop.desk,
    CutsceneBackdrop.boardroom,
    CutsceneBackdrop.terrace,
    CutsceneBackdrop.lockerRoom,
  ];
  for (var i = 0; i < highlights.length && i < 6; i++) {
    final text = highlights[i];
    final dot = text.indexOf('. ');
    final title = dot > 0 ? text.substring(0, dot) : text;
    final body = dot > 0 ? text.substring(dot + 2) : '';
    shots.add(_shot(1.8, (context, f) => _scene(
          context, f,
          backdrop: backdrops[i % backdrops.length],
          colors: colors,
          accent: _gold,
          confetti: i == 0,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _kicker(ArbStrings.cutsceneFilmChapter('${i + 1}'), color: _gold),
              const SizedBox(height: 8),
              _headline(title, size: 23),
              if (body.isNotEmpty) ...[
                const SizedBox(height: 8),
                _subline(body, size: 13, maxLines: 3),
              ],
            ],
          ),
        ), caption: title));
  }
  shots.add(_shot(2.0, (context, f) => _scene(
        context, f,
        backdrop: CutsceneBackdrop.stadiumNight,
        colors: colors,
        accent: _gold,
        confetti: true,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.movie_filter_rounded, size: 36, color: _gold),
            const SizedBox(height: 8),
            _headline(ArbStrings.cutsceneFilmFinal(coachName), size: 24),
            const SizedBox(height: 10),
            _subline(ArbStrings.cutsceneFilmTotals('$seasons', '$trophies'), size: 14),
          ],
        ),
      ), sfx: 'crowd', haptic: 'heavy'));
  return CutsceneScript(
    sceneId: 'career_film',
    title: ArbStrings.cutsceneFilmTitle,
    shots: shots,
  );
}

// ─────────────────────────── ХУДОЖЕСТВЕННЫЕ ЭФФЕКТЫ ───────────────────────────

class _ConfettiPainter extends CustomPainter {
  _ConfettiPainter({required this.progress, required this.colors, required this.seed});

  final double progress;
  final List<Color> colors;
  final int seed;

  @override
  void paint(Canvas canvas, Size size) {
    final rnd = math.Random(seed & 0x7fffffff);
    for (var i = 0; i < 70; i++) {
      final baseX = rnd.nextDouble();
      final delay = rnd.nextDouble() * 0.45;
      final speed = 0.55 + rnd.nextDouble() * 0.8;
      final sway = rnd.nextDouble() * 2 * math.pi;
      final t = ((progress - delay).clamp(0.0, 1.0).toDouble()) * speed;
      if (t <= 0) continue;
      final x = (baseX + math.sin(sway + t * 6) * 0.04) * size.width;
      final y = -20 + t * (size.height + 40);
      if (y > size.height + 12) continue;
      final color = colors[i % colors.length].withValues(alpha: 0.9);
      final paint = Paint()..color = color;
      final w = 4.0 + (i % 4) * 1.4;
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(t * 4 + sway);
      canvas.drawRect(Rect.fromCenter(center: Offset.zero, width: w, height: w * 0.55), paint);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _ConfettiPainter oldDelegate) => oldDelegate.progress != progress || oldDelegate.seed != seed;
}

class _FlashPainter extends CustomPainter {
  _FlashPainter({required this.progress, required this.seed});

  final double progress;
  final int seed;

  @override
  void paint(Canvas canvas, Size size) {
    // Не больше трёх вспышек за шот — защита от мерцания.
    final rnd = math.Random(seed & 0x7fffffff);
    for (var i = 0; i < 3; i++) {
      final start = 0.1 + i * 0.28 + rnd.nextDouble() * 0.06;
      final d = progress - start;
      if (d < 0 || d > 0.16) continue;
      final t = d / 0.16;
      final center = Offset(size.width * (0.12 + rnd.nextDouble() * 0.76), size.height * (0.12 + rnd.nextDouble() * 0.4));
      final radius = 26 + t * 40;
      final paint = Paint()
        ..color = Colors.white.withValues(alpha: (1 - t) * 0.55)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8);
      canvas.drawCircle(center, radius * 0.5, paint);
      final star = Paint()
        ..color = Colors.white.withValues(alpha: (1 - t) * 0.9)
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round;
      for (var k = 0; k < 4; k++) {
        final angle = k * math.pi / 4;
        final dx = math.cos(angle) * (8 + t * 22);
        final dy = math.sin(angle) * (8 + t * 22);
        canvas.drawLine(center - Offset(dx, dy), center + Offset(dx, dy), star);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _FlashPainter oldDelegate) => oldDelegate.progress != progress || oldDelegate.seed != seed;
}
