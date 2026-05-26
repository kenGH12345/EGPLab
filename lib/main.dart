import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'core/services/common_sense_validator_registry.dart';
import 'core/services/domain_router.dart';
import 'core/services/knowledge_boot_validator.dart';
import 'domains/buoyancy/buoyancy_domain.dart';
import 'domains/circuit/circuit_domain.dart';
import 'core/factory/declarative_factory.dart';
import 'domains/lever/lever_domain.dart';
import 'domains/oscillator/oscillator_domain.dart';
import 'domains/optics/optics_domain.dart';
import 'providers/experiment_provider.dart';
import 'widgets/experiment_app_bar.dart';
import 'widgets/experiment_canvas.dart';
import 'widgets/interactive_demo.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // 启动时一次性预热 YAML 元件库；assets 失败时使用 _fallbackYamls 兜底，
  // 避免设备 / 测试机环境异常导致整个应用启动失败。
  await DeclarativeFactory.instance.warmUp(fallbackYamls: _fallbackYamls);

  // 预加载物理常识知识库（JSON 配置化，零 Dart 代码改动即可扩展新学科）。
  await CommonSenseValidatorRegistry.preloadFromAssets('physics');

  // §4.5.7 启动期 fail-fast：校验每个 domain 的 conceptualAids schema。
  // debug 模式下任何 CRITICAL/HIGH 违规会抛错阻断启动；release 模式下记录日志。
  await KnowledgeBootValidator.validateAllAndEnforce();

  // 注册各学科领域 —— 之后 Provider.loadAssembly 才能 tryResolve(domainName)。
  DomainRouter.instance.register(CircuitDomain());
  DomainRouter.instance.register(BuoyancyDomain());
  DomainRouter.instance.register(OpticsDomain());
  DomainRouter.instance.register(LeverDomain());
  DomainRouter.instance.register(OscillatorDomain());

  // 创建 Provider 并预加载内置实验库（assets/experiments/*.json）。
  final provider = ExperimentProvider();
  await provider.initialize();

  // 默认装载第一个内置实验，让首屏不空白。
  if (provider.library.isNotEmpty) {
    provider.loadAssembly(provider.library.first);
  }

  runApp(ChangeNotifierProvider.value(value: provider, child: const MyApp()));
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'EGPLab',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue),
        useMaterial3: true,
      ),
      home: const ExperimentPage(),
    );
  }
}

class ExperimentPage extends StatelessWidget {
  const ExperimentPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const ExperimentAppBar(),
      body: const ExperimentCanvas(),
      floatingActionButton: FloatingActionButton(
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const InteractiveDemoPage()),
        ),
        tooltip: 'T-13 Interactive Demo',
        child: const Icon(Icons.touch_app),
      ),
    );
  }
}

/// 启动时如果 assets 加载失败，使用这份内联 YAML 让应用至少能起来。
/// 与 `assets/components/` 下的 8 个核心元件保持一致；LED 等扩展元件
/// 仅通过 assets 提供，fallback 不包含。
const List<String> _fallbackYamls = [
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
];
