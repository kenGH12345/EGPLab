## 📋 Duplicate Pattern Analysis

> Generated: 2026-05-12
> Strategy: 🏠 IDE-First
> Duplication Rate: **1%**

### 📊 Summary

| Metric | Count |
|--------|-------|
| Total Functions | 140 |
| Exact Duplicate Groups | 1 |
| Exact Duplicate Instances | 3 |
| Similar Function Groups | 1 |
| Similar Function Instances | 4 |
| Duplicate Blocks | 0 |

### 🎯 Action Plan: Refactoring Priorities

> Auto-generated optimization roadmap. Items sorted by ROI (Return on Investment).

#### Quick Overview

| Priority | Count | Est. Lines Saved | Est. Effort |
|----------|-------|------------------|-------------|
| 🔴 P0 (Immediate) | 0 | ~0 | High impact / Low effort |
| 🟡 P1 (Soon) | 0 | ~0 | Medium impact / Medium effort |
| 🟢 P2 (Later) | 2 | ~20 | Lower impact / Higher effort |
| **Total** | **2** | **~20** | - |

#### Detailed Action Items

##### 1. Extract to shared utility: `_asDouble`

| Attribute | Value |
|-----------|-------|
| **Type** | Exact Duplicate |
| **Priority** | P2 |
| **Estimated Effort** | Medium |
| **Impact** | Low (~16 lines saved) |
| **Files Affected** | 3 |
| **Occurrences** | 3 |

**Locations:**
- `lib/domains/buoyancy/ecs/factory/buoyancy_component_constructors.dart`:33 - `_asDouble`
- `lib/domains/lever/ecs/factory/lever_component_constructors.dart`:29 - `_asDouble`
- `lib/domains/optics/ecs/factory/optics_component_constructors.dart`:47 - `_asDouble`

**Suggested Refactoring:**
```javascript
/**
 * _asDouble - Extracted utility function
 * 
 * Extracted from 3 duplicate implementations
 * Locations:
 *   - lib/domains/buoyancy/ecs/factory/buoyancy_component_constructors.dart:33
 *   - lib/domains/lever/ecs/factory/lever_component_constructors.dart:29
 *   - lib/domains/optics/ecs/factory/optics_component_constructors.dart:47
 *
 * @TODO: Add proper JSDoc with parameter descriptions
 * @TODO: Add unit tests for this extracted function
 */
function _asDouble(/* TODO: determine parameters */) {
  // TODO: Extract common logic here
  // Original implementation was ~8 lines
}

// Export for use across modules
module.exports = { _asDouble };
```

**Steps:**
1. Create shared utility function
2. Update all 3 occurrences to use the new implementation
3. Run tests to verify no behavioral changes
4. Remove old duplicate implementations

**Verification:**
- Use IDE's "Find All References" on `_asDouble` to confirm all usages are updated
- Run the test suite: `npm test` or equivalent

##### 2. Consider abstraction: Create base class/strategy for 4 similar functions

| Attribute | Value |
|-----------|-------|
| **Type** | Similar Functions |
| **Priority** | P2 |
| **Estimated Effort** | High |
| **Impact** | Low (~4 lines saved) |
| **Files Affected** | 4 |
| **Occurrences** | 4 |

**Locations:**
- `lib/core/factory/component_constructor_registry.dart`:124 - `_asDouble`
- `lib/domains/buoyancy/ecs/factory/buoyancy_component_constructors.dart`:33 - `_asDouble`
- `lib/domains/lever/ecs/factory/lever_component_constructors.dart`:29 - `_asDouble`
- `lib/domains/optics/ecs/factory/optics_component_constructors.dart`:47 - `_asDouble`

**Steps:**
1. Analyze function similarities and extract common interface
2. Update all 4 occurrences to use the new implementation
3. Run tests to verify no behavioral changes
4. Remove old duplicate implementations

**Verification:**
- Use IDE's "Find All References" on `_asDouble` to confirm all usages are updated
- Run the test suite: `npm test` or equivalent


### 🔴 Exact Duplicates

> These code blocks are identical copies. **Strong refactoring candidates.**

#### Group (3 copies, 8 lines)

- **_asDouble** → `lib/domains/buoyancy/ecs/factory/buoyancy_component_constructors.dart`:33
- **_asDouble** → `lib/domains/lever/ecs/factory/lever_component_constructors.dart`:29
- **_asDouble** → `lib/domains/optics/ecs/factory/optics_component_constructors.dart`:47

> 💡 Extract into a shared utility function (found in 3 locations)

### 🟡 Similar Functions

> These functions have similar structure but may not be exact copies. Review for consolidation.

#### Similarity: 81% (4 functions)

- **_asDouble** → `lib/core/factory/component_constructor_registry.dart`:124 (32 tokens)
- **_asDouble** → `lib/domains/buoyancy/ecs/factory/buoyancy_component_constructors.dart`:33 (20 tokens)
- **_asDouble** → `lib/domains/lever/ecs/factory/lever_component_constructors.dart`:29 (20 tokens)
- **_asDouble** → `lib/domains/optics/ecs/factory/optics_component_constructors.dart`:47 (20 tokens)

### 🏠 IDE-First Strategy Active

> This analysis used IDE tools for enhanced semantic detection.
> Use **codebase_search** to find similar code patterns.
