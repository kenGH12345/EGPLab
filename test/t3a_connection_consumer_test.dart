/// T-3a IConnectionConsumer mixin unit tests.
///
/// Proves:
/// 1. CircuitDomain IS-A IConnectionConsumer (type check)
/// 2. onConnectionsResolved forwards pairs into ConnectionSystem
/// 3. Empty list is accepted (reset semantics)
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:egplab/core/contracts/connection_consumer.dart';
import 'package:egplab/core/ecs/ecs_index.dart';
import 'package:egplab/domains/circuit/circuit_domain.dart';

void main() {
  group('T-3a: IConnectionConsumer', () {
    test('CircuitDomain is an IConnectionConsumer', () {
      final domain = CircuitDomain();
      expect(domain, isA<IConnectionConsumer>());
    });

    test('onConnectionsResolved forwards pairs to ConnectionSystem', () {
      final world = EcsResourceWorld();
      final domain = CircuitDomain();
      domain.setupSystems(world);

      domain.onConnectionsResolved([
        ('1/positive', '2/a'),
        ('2/b', '3/negative'),
      ]);

      final adj = domain.connectionSystem.connections;
      // adjacency is symmetric: each key maps to its neighbors.
      expect(adj['1/positive'], contains('2/a'));
      expect(adj['2/a'], contains('1/positive'));
      expect(adj['2/b'], contains('3/negative'));
      expect(adj['3/negative'], contains('2/b'));
    });

    test('onConnectionsResolved accepts empty list (reset semantics)', () {
      final world = EcsResourceWorld();
      final domain = CircuitDomain();
      domain.setupSystems(world);

      domain.onConnectionsResolved([('1/a', '2/b')]);
      expect(domain.connectionSystem.connections.isNotEmpty, isTrue);

      domain.onConnectionsResolved(const []);
      expect(domain.connectionSystem.connections, isEmpty);
    });
  });
}
