import 'package:egplab/core/factory/declarative_factory.dart';

/// 测试环境的工厂热身：用一组内联 YAML 声明 8 个核心元件 + LED 示例，
/// 对应 `assets/components/*.yaml` 的内容，但不依赖 rootBundle。
///
/// 多次调用幂等：内部依赖 [DeclarativeFactory.ready] 短路，重复调用零开销。
void ensureFactoryWarmed() {
  if (DeclarativeFactory.instance.ready) return;
  DeclarativeFactory.instance.warmUpFromStrings(_kInlineYamls);
}

const List<String> _kInlineYamls = [
  '''
kind: battery
overrides: [voltage, internalResistance]
components:
  - type: VoltageSourceComponent
    props: { voltage: 9.0, internalResistance: 0.001 }
  - type: ResistanceComponent
    props: { resistance: 0.001 }
  - type: PortComponent
    props: { key: positive, direction: output }
  - type: PortComponent
    props: { key: negative, direction: output }
  - type: VisualComponent
    props: { shape: rectangle, icon: battery_full, primaryColor: amber, width: 64, height: 64 }
''',
  '''
kind: resistor
overrides: [resistance]
components:
  - type: ResistanceComponent
    props: { resistance: 100.0 }
  - type: PortComponent
    props: { key: a }
  - type: PortComponent
    props: { key: b }
  - type: VisualComponent
    props: { shape: rectangle, icon: linear_scale, primaryColor: blue, width: 60, height: 24 }
''',
  '''
kind: bulb
overrides: [resistance, ratedPower, destroyed]
components:
  - type: ResistanceComponent
    props: { resistance: 10.0 }
  - type: RatedPowerComponent
    props: { ratedPower: 0.5 }
  - type: BurnoutComponent
    props: { destroyed: false }
  - type: PortComponent
    props: { key: a }
  - type: PortComponent
    props: { key: b }
  - type: VisualComponent
    props: { shape: circle, icon: lightbulb, primaryColor: yellow, width: 64, height: 64 }
''',
  '''
kind: switch
overrides: [isOpen, resistance]
components:
  - type: SwitchComponent
    props: { isOpen: true }
  - type: ResistanceComponent
    props: { resistance: 0.01 }
  - type: PortComponent
    props: { key: a }
  - type: PortComponent
    props: { key: b }
  - type: VisualComponent
    props: { shape: rectangle, icon: toggle_on, primaryColor: green, width: 64, height: 32 }
''',
  '''
kind: wire
overrides: [resistance]
components:
  - type: ResistanceComponent
    props: { resistance: 0.001 }
  - type: PortComponent
    props: { key: a }
  - type: PortComponent
    props: { key: b }
  - type: VisualComponent
    props: { shape: rectangle, icon: electrical_services, primaryColor: grey, width: 48, height: 8 }
''',
  '''
kind: ammeter
components:
  - type: ResistanceComponent
    props: { resistance: 0.001 }
  - type: PortComponent
    props: { key: a }
  - type: PortComponent
    props: { key: b }
  - type: VisualComponent
    props: { shape: circle, icon: bolt, primaryColor: purple, width: 48, height: 48 }
''',
  '''
kind: voltmeter
components:
  - type: ResistanceComponent
    props: { resistance: infinity }
  - type: PortComponent
    props: { key: a }
  - type: PortComponent
    props: { key: b }
  - type: VisualComponent
    props: { shape: circle, icon: bolt, primaryColor: teal, width: 48, height: 48 }
''',
  '''
kind: burnt_bulb
aliases: [burnt-bulb]
overrides: [resistance]
components:
  - type: ResistanceComponent
    props: { resistance: infinity }
  - type: BurnoutComponent
    props: { destroyed: true }
  - type: PortComponent
    props: { key: a }
  - type: PortComponent
    props: { key: b }
  - type: VisualComponent
    props: { shape: circle, icon: lightbulb_outline, primaryColor: grey, width: 64, height: 64 }
''',
  '''
kind: led
overrides: [resistance, ratedPower]
components:
  - type: ResistanceComponent
    props: { resistance: 50.0 }
  - type: RatedPowerComponent
    props: { ratedPower: 0.1 }
  - type: BurnoutComponent
    props: { destroyed: false }
  - type: PortComponent
    props: { key: anode, direction: input }
  - type: PortComponent
    props: { key: cathode, direction: output }
  - type: VisualComponent
    props: { shape: circle, icon: highlight, primaryColor: red, width: 32, height: 32 }
''',
  '''
kind: water
overrides: [density, gravity]
components:
  - type: FluidComponent
    props: { density: 1000.0, gravity: 9.8 }
  - type: VisualComponent
    props: { shape: rectangle, icon: water_drop, primaryColor: blue, width: 420, height: 160 }
''',
  '''
kind: cork
overrides: [mass, volume]
components:
  - type: BuoyantBodyComponent
    props: { mass: 0.24, volume: 0.001, submergence: partial }
  - type: VisualComponent
    props: { shape: rectangle, icon: spa, primaryColor: deepOrange, width: 48, height: 48 }
''',
  '''
kind: wood
overrides: [mass, volume]
components:
  - type: BuoyantBodyComponent
    props: { mass: 0.5, volume: 0.001, submergence: partial }
  - type: VisualComponent
    props: { shape: rectangle, icon: park, primaryColor: brown, width: 48, height: 48 }
''',
  '''
kind: stone
overrides: [mass, volume]
components:
  - type: BuoyantBodyComponent
    props: { mass: 2.5, volume: 0.001, submergence: full }
  - type: VisualComponent
    props: { shape: rectangle, icon: terrain, primaryColor: grey, width: 48, height: 48 }
''',
  '''
kind: lever_beam
overrides: [length, pivotX]
components:
  - type: LeverBeamComponent
    props: { length: 1.0, pivotX: 0.5 }
  - type: VisualComponent
    props: { shape: rectangle, icon: horizontal_rule, primaryColor: brown, width: 240, height: 12 }
''',
  '''
kind: weight
overrides: [mass, anchorX]
components:
  - type: WeightComponent
    props: { mass: 1.0, anchorX: 0.5 }
  - type: VisualComponent
    props: { shape: rectangle, icon: fitness_center, primaryColor: blueGrey, width: 36, height: 36 }
''',
  '''
kind: light_source
aliases: [light, lamp]
overrides: [directionDeg, maxDistance]
components:
  - type: LightSourceComponent
    props: { directionDeg: 30.0, maxDistance: 800.0 }
  - type: VisualComponent
    props: { shape: circle, icon: wb_sunny, primaryColor: yellow, width: 36, height: 36 }
''',
  '''
kind: mirror
overrides: [x1, y1, x2, y2]
components:
  - type: MirrorComponent
    props: { x1: 0.0, y1: 0.0, x2: 100.0, y2: 0.0 }
  - type: VisualComponent
    props: { shape: rectangle, icon: horizontal_rule, primaryColor: blueGrey, width: 120, height: 8 }
''',
  '''
kind: refractive_surface
aliases: [glass_surface, water_surface]
overrides: [x1, y1, x2, y2, refractiveIndex]
components:
  - type: RefractiveSurfaceComponent
    props: { x1: 0.0, y1: 0.0, x2: 100.0, y2: 0.0, refractiveIndex: 1.33 }
  - type: VisualComponent
    props: { shape: rectangle, icon: water, primaryColor: cyan, width: 160, height: 8 }
''',
];
