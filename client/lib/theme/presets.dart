const _skinPresets = <String, Map<String, String?>>{
  'neo-gel': {
    'Default': null,
    'Sunset':
        '{"color.accent": "#FF7A45", "color.balloon": "#FFB38A", '
        '"radius.tile": 24}',
    'Lagoon':
        '{"color.accent": "#2EC4B6", "color.balloon": "#A8F0E8", '
        '"color.onBalloon": "#00332D", "bg.blob1": "#BF0F766E", '
        '"bg.blob2": "#802EC4B6", "bg.blob3": "#99255E9B"}',
  },
  'minimal': {
    'Default': null,
    'Ink': '{"color.accent": "#1F4FB8", "color.danger": "#B3141B"}',
    'Forest': '{"color.accent": "#2B752F", "radius.tile": 6}',
  },
};

/// Named token overrides for [skinId]; null means the skin's defaults.
Map<String, String?> themePresetsFor(String skinId) =>
    _skinPresets[skinId] ?? const {'Default': null};
