/// Buoyancy domain physics system — Forge2D backend.
///
/// This system replaces the logic-based dynamics in [BuoyancyDynamicsSystem]
/// with real rigid-body physics using the Forge2D engine.
///
/// Pipeline position: runs in `SystemStage.solver` phase, before
/// [BuoyancyResultWriteSystem] consumes the computed positions.
///
/// Key differences from logic-based dynamics:
/// 1. Real collision detection (body-body, body-boundary)
/// 2. Real friction and restitution
/// 3. Real multi-body interactions (stacking, rolling)
/// 4. Automatic equilibrium calculation (no manual floating logic)
///
/// Usage: set `useForge2D = true` in [BuoyancyDynamicsSystem] to
/// delegate physics to this system.

import 'dart:ui' as ui;
import 'package:forge2d/forge2d.dart';

import '../../../../core/ecs/ecs_index.dart';
import '../../../../core/physics/forge2d/forge2d_body_mapper.dart';
import '../../../../core/physics/forge2d/physics_contact_listener.dart';
import '../../../../core/mechanics/mechanics_state.dart';
import '../../../../core/mechanics/mechanics_entity_type.dart';
import 'package:flutter/foundation.dart';
import '../buoyancy_components.dart';

/// Forge2D-powered physics system for buoyancy experiments.
///
/// Owns a [World] instance and syncs ECS state ↔ Forge2D bodies
/// each frame via [Forge2DBodyMapper].
class BuoyancyPhysicsSystem extends EcsSystem {
  final World _world;
  final Forge2DBodyMapper _mapper;

  /// Collision event buffer — populated by [PhysicsContactListener]
  /// and consumed by [_processCollisionEvents] after [stepDt].
  final List<ContactEventSnapshot> _collisionEvents = [];

  /// Previous MechanicsStates for acceleration calculation.
  List<MechanicsState>? _previousStates;

  /// Gravity vector (m/s²). Default: (0, 9.8) — Earth gravity.
  Vector2 get gravity => _world.gravity;

  set gravity(Vector2 g) => _world.gravity = g;

  BuoyancyPhysicsSystem({
    double gravity = 9.8,
  })  : _world = World(Vector2(0, gravity)),
        _mapper = Forge2DBodyMapper() {
    // Add contact listener for collision events (body-body stacking, etc.)
    _world.setContactListener(PhysicsContactListener(
      onBeginContact: _handleBeginContact,
      onPostSolve: _handlePostSolve,
    ));
  }

  @override
  SystemStage get stage => SystemStage.solver;

  @override
  Set<String> get after => {'BuoyancyEquilibriumSystem'};

  @override
  void update(dynamic world, {double dt = 0.0}) {
    if (dt <= 0) return;

    final w = world as EcsResourceWorld;
    final sceneConfig = w.getResource<BuoyancySceneConfig>() ??
        const BuoyancySceneConfig();

    // 1. Ensure boundary walls exist
    _ensureBoundaryWalls(sceneConfig);

    // 2. Sync ECS entities → Forge2D bodies
    _syncEntitiesToWorld(w);

    // 3. Apply buoyancy force to Forge2D bodies (Forge2D has no built-in buoyancy)
    _applyBuoyancyForces(w);

    // 4. Clear collision event buffer before stepping
    _collisionEvents.clear();

    // 5. Step the physics world (contact callbacks fire during this call)
    _world.stepDt(dt);

    // 6. Process collision events (stacking behavior, etc.)
    _processCollisionEvents(w);

    // 7. Extract results → write back to ECS (pass previous states and dt)
    _syncWorldToEntities(w, dt);
  }

  /// Create static walls matching the container boundaries.
  void _ensureBoundaryWalls(BuoyancySceneConfig config) {
    // Idempotence: walls are created once and persist.
    // Wall bodies are tagged with userData['isWall'] = true.
    final walls = _world.bodies.where(
      (b) => (b.userData is Map) && (b.userData as Map)['isWall'] == true,
    );
    if (walls.isNotEmpty) return; // Already created

    // Common wall BodyDef (non-bottom walls)
    final wallDef = BodyDef()
      ..type = BodyType.static
      ..userData = {'isWall': true};

    // Bottom wall (container floor) — tagged with isBottomWall = true
    final bottomWallDef = BodyDef()
      ..type = BodyType.static
      ..userData = {'isWall': true, 'isBottomWall': true};
    final bottomWall = _world.createBody(bottomWallDef);
    final bottomShape = EdgeShape()
      ..set(
        Vector2(config.containerLeft, config.containerBottomY),
        Vector2(config.containerRight, config.containerBottomY),
      );
    bottomWall.createFixtureFromShape(bottomShape);

    // Left wall
    final leftWall = _world.createBody(wallDef);
    final leftShape = EdgeShape()
      ..set(
        Vector2(config.containerLeft, config.baseWaterSurfaceY),
        Vector2(config.containerLeft, config.containerBottomY),
      );
    leftWall.createFixtureFromShape(leftShape);

    // Right wall
    final rightWall = _world.createBody(wallDef);
    final rightShape = EdgeShape()
      ..set(
        Vector2(config.containerRight, config.baseWaterSurfaceY),
        Vector2(config.containerRight, config.containerBottomY),
      );
    rightWall.createFixtureFromShape(rightShape);

    // Water surface (invisible ceiling for fluid simulation)
    // This prevents bodies from escaping upward beyond the water surface.
    final surfaceWall = _world.createBody(wallDef);
    final surfaceShape = EdgeShape()
      ..set(
        Vector2(config.containerLeft, config.baseWaterSurfaceY),
        Vector2(config.containerRight, config.baseWaterSurfaceY),
      );
    surfaceWall.createFixtureFromShape(surfaceShape);
  }

  /// Sync ECS entity state to Forge2D bodies.
  void _syncEntitiesToWorld(EcsResourceWorld world) {
    final states = <MechanicsState>[];

    for (final (id, body, _)
        in world.query2<BuoyantBodyComponent, BuoyancyResultComponent>()) {
      final pos = world.getEntity(id)?.get<PositionComponent>();
      if (pos == null) continue;

      final visual = world.getEntity(id)?.get<VisualComponent>();
      final w = visual?.width ?? 64.0;
      final h = visual?.height ?? 64.0;

      // Determine shape: prefer BodyComponent.shape, fallback to VisualComponent
      // Support: 'box' (default) and 'circle'
      final shape = _inferShape(body, visual);
      final metadata = <String, dynamic>{
        'width': w,
        'height': h,
        'shape': shape,
      };
      // For circle shape, compute radius from visual size
      if (shape == 'circle') {
        final radius = (w + h) / 4.0; // average of half-width and half-height
        metadata['radius'] = radius;
      }

      // Build MechanicsState for Forge2DBodyMapper
      states.add(MechanicsState(
        entityId: id.toString(),
        position: ui.Offset(pos.x, pos.y),
        velocity: ui.Offset(0, 0), // Let physics compute
        acceleration: ui.Offset(0, 0),
        angle: 0.0,
        angularVelocity: 0.0,
        mass: body.mass,
        entityType: MechanicsEntityType.rigidBody,
        isActive: true,
        metadata: metadata,
      ));
    }

    // Sync to Forge2D World
    _mapper.syncInputToWorld(_world, states);
  }

  /// Infer shape type from components.
  ///
  /// Priority order:
  /// 1. [VisualComponent.shape] — explicit shape declaration ('circle', 'rectangle', etc.)
  /// 2. Default: 'box' (Forge2D box shape)
  ///
  /// Maps [VisualComponent.shape] values to Forge2D shape names:
  /// - 'circle' / '圆形' → 'circle'
  /// - 'rectangle' / 'rect' / 'square' → 'box'
  String _inferShape(BuoyantBodyComponent body, VisualComponent? visual) {
    if (visual == null) return 'box'; // No visual info, default to box

    final shape = visual.shape.toLowerCase();
    if (shape.contains('circle') || shape.contains('圆形')) {
      return 'circle';
    }
    // 'rectangle', 'rect', 'square', 'box' all map to 'box'
    return 'box';
  }

  /// Apply buoyancy force to Forge2D bodies.
  ///
  /// Forge2D has no built-in buoyancy, so we manually apply the force
  /// calculated by [BuoyancyEquilibriumSystem] (stored in [BuoyancyResultComponent]).
  ///
  /// Coordinate note: Forge2D uses screen coordinates (Y-down = positive),
  /// so upward buoyancy force is negative Y.
  void _applyBuoyancyForces(EcsResourceWorld world) {
    for (final body in _world.bodies) {
      // Skip walls
      if (body.userData is Map && (body.userData as Map)['isWall'] == true) {
        continue;
      }

      // Find matching ECS entity by entityId
      final rawId = body.userData is Map ? (body.userData as Map)['entityId'] : null;
      if (rawId == null) continue;

      final entityId = int.tryParse(rawId.toString());
      if (entityId == null) continue;

      final entity = world.getEntity(entityId);
      if (entity == null) continue;

      final result = entity.get<BuoyancyResultComponent>();
      if (result == null) continue;

      // Apply buoyancy force (upward = negative Y in Forge2D screen coordinates)
      // F_buoyancy = result.buoyantForce (in Newtons)
      // Note: Forge2D World already applies gravity via _world.gravity,
      // so we only need to add the buoyancy force.
      final buoyancyForce = Vector2(0, -result.buoyantForce);
      body.applyForce(buoyancyForce);
    }
  }

  /// Extract Forge2D simulation results and write back to ECS.
  void _syncWorldToEntities(EcsResourceWorld world, double dt) {
    // Pass previous states and dt to enable accurate velocity/acceleration calculation
    final states = _mapper.extractResultFromWorld(_previousStates ?? [], dt);

    for (final state in states) {
      final entityId = int.tryParse(state.entityId);
      if (entityId == null) continue;

      final entity = world.getEntity(entityId);
      if (entity == null) continue;

      // Update PositionComponent (x/y are final, must replace)
      world.replaceComponent<PositionComponent>(
        entityId,
        PositionComponent(x: state.position.dx, y: state.position.dy),
      );

      // Update BuoyantBodyComponent velocity/acceleration
      final body = entity.get<BuoyantBodyComponent>();
      if (body != null) {
        body.velocity = state.velocity.dy; // Vertical velocity (m/s)
        body.acceleration = state.acceleration.dy; // Vertical acceleration (m/s²)
      }
    }

    // Update previous states for next frame's acceleration calculation
    _previousStates = states;
  }

  /// Reset the physics world (call on experiment reset).
  void reset() {
    // Destroy all non-wall bodies
    final bodiesToDestroy = <Body>[];
    for (final body in _world.bodies) {
      if (body.userData is Map && (body.userData as Map)['isWall'] == true) {
        continue; // Keep walls
      }
      bodiesToDestroy.add(body);
    }
    for (final body in bodiesToDestroy) {
      _world.destroyBody(body);
    }
    _mapper.clear();
    _previousStates = null; // Clear cached states
  }

  // ---- Collision event handlers (called by PhysicsContactListener) ----

  void _handleBeginContact(Contact contact) {
    // Detect body-body collisions (excluding walls)
    final bodyA = contact.bodyA;
    final bodyB = contact.bodyB;
    final isWallA = _isWall(bodyA);
    final isWallB = _isWall(bodyB);

    // Skip wall-wall or wall-body contacts for stacking logic
    // (wall contacts are handled by the physics engine natively)
    if (isWallA && isWallB) return;

    // Body-body contact: record for stacking behavior analysis
    if (!isWallA && !isWallB) {
      // Both are dynamic bodies — potential stacking
      // The contact manifold tells us the contact normal
      // For stacking, we care about vertical alignment (normal ≈ (0,1) or (0,-1))
    }
  }

  void _handlePostSolve(Contact contact, ContactImpulse impulse) {
    // Capture collision impulse data for ECS processing
    final snapshot = ContactEventSnapshot.fromContact(contact, impulse);
    _collisionEvents.add(snapshot);
  }

  bool _isWall(Body body) {
    final data = body.userData;
    return data is Map && data['isWall'] == true;
  }

  /// Process accumulated collision events after [stepDt].
  /// Updates ECS components (e.g., [BuoyancyResultComponent.collisionForces]).
  void _processCollisionEvents(EcsResourceWorld world) {
    for (final event in _collisionEvents) {
      _processCollisionEvent(world, event);
    }
  }

  void _processCollisionEvent(EcsResourceWorld world, ContactEventSnapshot event) {
    // Parse entity IDs
    final idA = event.entityIdA != null ? int.tryParse(event.entityIdA!) : null;
    final idB = event.entityIdB != null ? int.tryParse(event.entityIdB!) : null;

    // Determine if either body is a wall
    final bodyA = _getBodyById(event.entityIdA);
    final bodyB = _getBodyById(event.entityIdB);
    final isWallA = bodyA != null && _isWall(bodyA);
    final isWallB = bodyB != null && _isWall(bodyB);

    if (isWallA && isWallB) {
      // Wall-wall contact: ignore
      return;
    }

    if (isWallA || isWallB) {
      // Body-wall contact
      final bodyId = isWallA ? idB : idA;
      if (bodyId == null) return;

      final entity = world.getEntity(bodyId);
      if (entity == null) return;

      final body = entity.get<BuoyantBodyComponent>();
      if (body == null) return;

      // Determine which wall was hit
      final wallBody = isWallA ? bodyA : bodyB;

      // Check if this is the bottom wall (body-wall contact at bottom)
      // For bottom contact: set velocity to 0 and mark as settled
      if (_isBottomWall(wallBody)) {
        body.velocity = 0.0;
        body.acceleration = 0.0;

        // Update PositionComponent to bottom boundary
        final pos = entity.get<PositionComponent>();
        if (pos != null) {
          final sceneConfig = world.getResource<BuoyancySceneConfig>() ??
              const BuoyancySceneConfig();
          final visual = entity.get<VisualComponent>();
          final bodyHeight = visual?.height ?? 64.0;
          final bottomY = sceneConfig.containerBottomY -
              sceneConfig.bottomPadding -
              bodyHeight;
          world.replaceComponent<PositionComponent>(
            bodyId,
            PositionComponent(x: pos.x, y: bottomY),
          );
        }
      }
      // Side walls (left/right): Forge2D handles naturally via collision response
      // No additional action needed
      return;
    }

    // Body-body contact (both are dynamic bodies — stacking)
    if (idA != null && idB != null) {
      final entityA = world.getEntity(idA);
      final entityB = world.getEntity(idB);
      if (entityA == null || entityB == null) return;

      // Calculate collision force from impulse
      // normalImpulses contains the collision response magnitude
      double totalImpulse = 0.0;
      for (final imp in event.normalImpulses) {
        totalImpulse += imp;
      }

      // Stacking behavior: when two bodies collide vertically,
      // the lower body supports the upper body's weight.
      // Forge2D handles this natively via constraints;
      // we just record the collision for UI display if needed.
      debugPrint(
        '[COLLISION] Body-body: $idA <-> $idB, '
        'impulse: ${totalImpulse.toStringAsFixed(4)}, '
        'points: ${event.pointCount}',
      );
    }
  }

  /// Get Forge2D Body by entity ID string.
  Body? _getBodyById(String? entityId) {
    if (entityId == null) return null;
    for (final body in _world.bodies) {
      final data = body.userData;
      if (data is Map && data['entityId'] == entityId) {
        return body;
      }
    }
    return null;
  }

  /// Check if a wall body is the bottom wall.
  bool _isBottomWall(Body? wallBody) {
    if (wallBody == null) return false;
    // The bottom wall is created at containerBottomY
    // We can check its position or add a tag in userData
    final data = wallBody.userData;
    if (data is Map && data.containsKey('isBottomWall')) {
      return data['isBottomWall'] == true;
    }
    // Fallback: check position (bottom wall fixtures have y ≈ containerBottomY)
    return (wallBody.position.y - 580.0).abs() < 10.0; // containerBottomY default = 580
  }
}
