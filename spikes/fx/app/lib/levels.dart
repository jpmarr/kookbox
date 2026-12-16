enum FxLevel {
  baseline(shaderBg: false, octaves: 0, grain: 0, gel: false, ambient: 0, burst: 0),
  off(shaderBg: false, octaves: 0, grain: 0, gel: false, ambient: 0, burst: 0),
  shader(shaderBg: true, octaves: 5, grain: 1, gel: true, ambient: 0, burst: 0),
  lite(shaderBg: true, octaves: 2, grain: 0, gel: true, ambient: 150, burst: 50),
  full(shaderBg: true, octaves: 5, grain: 1, gel: true, ambient: 600, burst: 200),
  stress(shaderBg: true, octaves: 5, grain: 1, gel: true, ambient: 2000, burst: 200);

  const FxLevel({
    required this.shaderBg,
    required this.octaves,
    required this.grain,
    required this.gel,
    required this.ambient,
    required this.burst,
  });

  final bool shaderBg;
  final int octaves;
  final double grain;
  final bool gel;
  final int ambient;
  final int burst;

  bool get flame => ambient > 0 || burst > 0;

  static FxLevel parse(String? name) =>
      FxLevel.values.firstWhere((l) => l.name == name, orElse: () => FxLevel.full);
}

const benchLevels = [FxLevel.off, FxLevel.shader, FxLevel.lite, FxLevel.full, FxLevel.stress];
