import 'package:footballmanager_sim/coach_career_sim.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/motion.dart';
import '../../app/ui/cutscene/cutscene_host.dart';
import '../story/cutscene_catalog.dart';

/// Экран «Фильм карьеры» / «Фильм эпохи»: полноэкранная кат-сцена из
/// ключевых моментов хроники. Закрывается сама по завершении или по скипу.
class CareerFilmScreen extends StatelessWidget {
  const CareerFilmScreen({
    super.key,
    required this.coachName,
    this.clubName = '',
    this.highlights = const [],
    this.seasons = 0,
    this.trophies = 0,
  });

  final String coachName;
  final String clubName;
  final List<String> highlights;
  final int seasons;
  final int trophies;

  @override
  Widget build(BuildContext context) {
    final reduce = MotionScope.reduceMotionOf(context);
    final cue = CutsceneCue(
      id: 'cue:film',
      sceneId: 'career_film',
      params: {'coach': coachName, 'title': coachName},
      priority: 3,
      source: 'film',
      createdAt: '',
    );
    final script = buildAlmanacFilmScript(
      coachName: coachName,
      clubName: clubName,
      highlights: highlights,
      seasons: seasons,
      trophies: trophies,
    );
    return Scaffold(
      key: const ValueKey('career-film-screen'),
      backgroundColor: Colors.black,
      body: CutsceneHost(
        cue: cue,
        script: script,
        reduceMotion: reduce,
        playAudio: true,
      ),
    );
  }
}
