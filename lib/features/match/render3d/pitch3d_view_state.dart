part of 'pitch3d_view.dart';

class _PoseState {
  _PoseState({
    required this.pose,
    required double duration,
    required this.fromPose,
    required this.fromPhase,
    double startPhase = 0.0,
  }) : total = duration,
       elapsed = duration * startPhase.clamp(0.0, 0.95),
       blendTotal = 0.14;

  final Pitch3DPose pose;
  final double total;
  final Pitch3DPose fromPose;
  final double fromPhase;
  final double blendTotal;
  double elapsed;
  double blendElapsed = 0.0;
}

class _ParticleState {
  _ParticleState({
    required this.x,
    required this.y,
    required this.z,
    required this.vx,
    required this.vy,
    required this.vz,
    required this.life,
    required this.size,
    required this.color,
  });

  double x;
  double y;
  double z;
  double vx;
  double vy;
  double vz;
  double age = 0.0;
  final double life;
  final double size;
  final Color color;
}

class _PlayerAnim {
  const _PlayerAnim(this.x, this.y, this.stride, this.facing);

  final double x;
  final double y;
  final double stride;
  final double facing;
}

class _ActionPoseSample {
  _ActionPoseSample({
    required this.action,
    required this.pose,
    required this.phase,
    required this.blend,
  });

  final String action;
  Pitch3DPose pose;
  double phase;
  double blend;
  Pitch3DPose fromPose = Pitch3DPose.run;
  double fromPhase = 0.0;
}
