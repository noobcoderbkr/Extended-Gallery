import 'dart:math';

import 'native_motion.dart';

enum Sr1ConnectionKind { usbSerial, bluetoothSpp }

class ImageTag {
  const ImageTag(this.name, {this.score = 1});
  final String name;
  final double score;
}

class GeneratedMotionProfile {
  const GeneratedMotionProfile({
    required this.energy,
    required this.strokeWidth,
    required this.center,
    required this.riseRatio,
    required this.irregularity,
    required this.periodVariation,
    required this.peakVariation,
    required this.seed,
  });

  final String energy;
  final double strokeWidth;
  final double center;
  final double riseRatio;
  final double irregularity;
  final double periodVariation;
  final double peakVariation;
  final int seed;

  double _cycleNoise(int cycle, int channel) =>
      sin((seed + cycle * 131 + channel * 977) * 12.9898);

  double periodScale(int cycle, double userIrregularity) =>
      NativeMotion.instance?.periodScale(
        seed,
        cycle,
        periodVariation,
        userIrregularity,
      ) ??
      (1 + _cycleNoise(cycle, 1) * periodVariation * userIrregularity).clamp(
        .65,
        1.35,
      );

  double position(double phase, double userIrregularity, {int cycle = 0}) {
    final native = NativeMotion.instance;
    if (native != null) {
      return native.position(
        seed,
        cycle,
        phase,
        userIrregularity,
        irregularity,
        riseRatio,
        strokeWidth,
        center,
        peakVariation,
      );
    }
    final variation = irregularity * userIrregularity;
    final seeded = sin((seed % 997) * .017 + phase * pi * 6);
    final warped = (phase + seeded * variation * .035) % 1;
    final ratio = (riseRatio + seeded * variation * .025).clamp(.25, .75);
    final progress = warped < ratio
        ? warped / ratio
        : 1 - ((warped - ratio) / (1 - ratio));
    final smooth = progress * progress * (3 - 2 * progress);
    final peakNoise = _cycleNoise(cycle, 2);
    final width =
        (strokeWidth *
                (1 + peakNoise * peakVariation * userIrregularity) *
                (1 + seeded * variation * .08))
            .clamp(.2, 1);
    return (center + (smooth - .5) * width).clamp(0, 1);
  }
}

class Sr1Analysis {
  const Sr1Analysis({
    required this.tags,
    required this.motion,
    required this.bpm,
    required this.fromModel,
    this.contextHints = const [],
  });
  final List<String> tags;
  final GeneratedMotionProfile motion;
  final int bpm;
  final bool fromModel;
  final List<String> contextHints;

  double stepDurationMs(
    int cycle,
    double scale,
    int minimumBpm,
    int maximumBpm,
  ) {
    final nominal = bpm.clamp(minimumBpm, maximumBpm);
    final period = 15000 / nominal * motion.periodScale(cycle, scale);
    return period.clamp(15000 / maximumBpm, 15000 / minimumBpm);
  }

  List<String> get poseTags {
    final normalizedTags = tags
        .map((tag) => tag.toLowerCase().replaceAll('_', ' ').trim())
        .toList();
    bool has(String term) => normalizedTags.any((tag) => tag.contains(term));
    final poses = <String>[];
    void add(String value) {
      if (!poses.contains(value)) poses.add(value);
    }

    if (has('reverse cowgirl')) {
      add('리버스 카우걸');
    } else if (has('cowgirl')) {
      add('카우걸');
    }
    if (has('missionary')) add('정상위');
    if (has('doggystyle') || has('sex from behind')) add('후배위');
    if (has('prone bone')) add('프론 본');
    if (has('all fours')) add('네발 자세');
    if (has('standing sex')) {
      add('입식');
    } else if (has('standing')) {
      add('선 자세');
    }
    if (has('sitting on person') ||
        has('sitting on lap') ||
        has('upright straddle')) {
      add('좌위');
    } else if (has('sitting') || has('seated')) {
      add('앉은 자세');
    }
    if (has('kneeling')) add('무릎 자세');
    if (has('squatting')) add('쪼그린 자세');
    if (has('bent over') || has('leaning forward')) add('숙인 자세');
    if (has('lying on person')) {
      add('겹쳐 누운 자세');
    } else if (has('lying') || has('on back')) {
      add('누운 자세');
    }
    if (has('on stomach')) add('엎드린 자세');
    if (has('legs up') || has('leg raised')) add('다리 올린 자세');
    if (has('spread legs')) add('다리 벌린 자세');
    if (has('arched back')) add('허리를 젖힌 자세');
    if (has('straddling') && !has('cowgirl') && !has('upright straddle')) {
      add('올라탄 자세');
    }
    return poses;
  }

  static const fallback = Sr1Analysis(
    tags: ['분석 대기'],
    motion: GeneratedMotionProfile(
      energy: '안전 기본',
      strokeWidth: .65,
      center: .5,
      riseRatio: .5,
      irregularity: .04,
      periodVariation: .05,
      peakVariation: .05,
      seed: 1,
    ),
    bpm: 14,
    fromModel: false,
  );
}

Sr1Analysis generateMotionFromTags(
  Iterable<ImageTag> rawTags, {
  String imageKey = '',
}) {
  final confidence = <String, double>{};
  for (final tag in rawTags) {
    if (!tag.score.isFinite) continue;
    final name = tag.name.trim().toLowerCase().replaceAll(
      RegExp(r'[_\s-]+'),
      ' ',
    );
    if (name.isEmpty) continue;
    // The tagger emits tags at .20. Signals near that cutoff contribute little.
    final weight = ((tag.score - .20) / .70).clamp(0.0, 1.0);
    if (weight > 0) confidence[name] = max(weight, confidence[name] ?? 0);
  }
  double strongest(List<String> names) =>
      names.fold(0.0, (best, name) => max(best, confidence[name] ?? 0));

  final kinetic = strongest(const [
    'motion lines',
    'speed lines',
    'running',
    'jumping',
    'dancing',
    'struggling',
    'dynamic pose',
    'rough motion',
  ]);
  final walking = strongest(const ['walking', 'stretching']);
  final quiet = strongest(const [
    'closed eyes',
    'sleeping',
    'resting',
    'relaxed',
  ]);
  final upright = strongest(const [
    'standing',
    'upright',
    'standing on one leg',
  ]);
  final seated = strongest(const [
    'sitting',
    'seated',
    'kneeling',
    'squatting',
  ]);
  final elevated = strongest(const [
    'straddling',
    'upright straddle',
    'cowgirl position',
    'reverse cowgirl position',
  ]);
  final leaning = strongest(const [
    'bent over',
    'leaning forward',
    'arched back',
    'doggystyle',
  ]);
  final grounded = strongest(const [
    'lying',
    'on back',
    'on stomach',
    'on side',
    'prone bone',
    'missionary',
  ]);
  final close = strongest(const [
    'close up',
    'portrait',
    'face focus',
    'upper body',
  ]);
  final wide = strongest(const ['full body', 'wide shot', 'scenery']);
  final lower = strongest(const ['lower body', 'from below']);
  final angle = strongest(const [
    'foreshortening',
    'dutch angle',
    'from above',
  ]);
  final tags = confidence.keys.toList(growable: false);
  final seed =
      (imageKey.isNotEmpty ? imageKey : (tags.toList()..sort()).join('|'))
          .codeUnits
          .fold(
            2166136261,
            (hash, unit) => ((hash ^ unit) * 16777619) & 0x7fffffff,
          );
  final noHumanEvidence = strongest(const ['no humans', 'scenery']);
  final noSubject =
      noHumanEvidence >= .60 &&
      [
        upright,
        seated,
        grounded,
        kinetic,
        elevated,
        leaning,
      ].every((cue) => cue < .25);
  if (noSubject) {
    return Sr1Analysis(
      tags: tags,
      motion: Sr1Analysis.fallback.motion,
      bpm: Sr1Analysis.fallback.bpm,
      fromModel: true,
      contextHints: const ['뚜렷한 인물·동작 없음'],
    );
  }
  final tempoAccent = ((seed >> 8) & 255) / 255 * 2 - 1;
  final widthAccent = ((seed >> 19) & 255) / 255 * 2 - 1;
  final activity = (kinetic + .35 * walking - .85 * quiet).clamp(-1.0, 1.0);
  final framing = wide - close;
  final bpm =
      (27 +
              30 * activity +
              8 * upright +
              4 * seated +
              9 * elevated +
              7 * leaning -
              8 * grounded +
              4 * framing +
              3 * tempoAccent)
          .round()
          .clamp(12, 68);
  final width =
      (.65 +
              .21 * wide -
              .30 * close +
              .18 * upright -
              .13 * grounded -
              .07 * seated +
              .08 * kinetic -
              .18 * elevated +
              .14 * leaning +
              .07 * widthAccent)
          .clamp(.28, 1.0);
  final center =
      (.5 + .09 * close - .10 * lower + .06 * elevated - .06 * leaning).clamp(
        .40,
        .60,
      );
  final variation = (.12 + .18 * kinetic + .10 * angle - .07 * quiet).clamp(
    .05,
    .38,
  );
  return Sr1Analysis(
    tags: tags,
    motion: GeneratedMotionProfile(
      energy: activity > .55
          ? '강함'
          : activity < -.25
          ? '느림'
          : '보통',
      strokeWidth: width,
      center: center,
      riseRatio:
          (.48 -
                  .12 * activity +
                  .04 * grounded +
                  .10 * elevated -
                  .06 * leaning)
              .clamp(.30, .66),
      irregularity: variation,
      periodVariation: (.06 + variation * .85).clamp(.08, .34),
      peakVariation: (.08 + variation * .95).clamp(.10, .38),
      seed: seed,
    ),
    bpm: bpm,
    fromModel: true,
    contextHints: [
      if (activity > .35) '역동적 장면' else if (activity < -.25) '정적인 장면',
      if (framing > .25) '넓은 구도' else if (framing < -.25) '클로즈업',
    ],
  );
}
