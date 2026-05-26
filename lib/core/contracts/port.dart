/// Direction of a component port — controls signal flow semantics.
///
/// - `bidirectional`: general two-terminal component (resistor, bulb)
/// - `input`: signal consumer (sensor probe)
/// - `output`: signal producer (battery positive, generator)
enum PortDirection { input, output, bidirectional }

/// Immutable reference to a specific port on a component.
class PortRef {
  final String componentId;
  final String portKey;

  const PortRef({required this.componentId, required this.portKey});

  /// Unique string identifier for this port, e.g. "battery1/positive".
  String get key => '$componentId/$portKey';

  @override
  bool operator ==(Object other) =>
      other is PortRef &&
      other.componentId == componentId &&
      other.portKey == portKey;

  @override
  int get hashCode => key.hashCode;

  @override
  String toString() => 'PortRef($key)';
}

/// Directed connection between two ports.
class Connection {
  final PortRef from;
  final PortRef to;

  const Connection({required this.from, required this.to});

  @override
  String toString() => 'Connection(${from.key} -> ${to.key})';
}

/// JSON serializable record for a port reference.
class PortRefDTO {
  final String componentId;
  final String portKey;

  const PortRefDTO({required this.componentId, required this.portKey});

  Map<String, dynamic> toJson() => {
    'componentId': componentId,
    'portKey': portKey,
  };

  factory PortRefDTO.fromJson(Map<String, dynamic> json) => PortRefDTO(
    componentId: json['componentId'] as String,
    portKey: json['portKey'] as String,
  );

  PortRef toModel() => PortRef(componentId: componentId, portKey: portKey);
}
