## 📊 Duplicate Pattern Diagrams

> Generated: 2026-05-12
> View in VS Code, GitHub, or any Mermaid-compatible viewer

### 🔗 Duplicate Network

```mermaid
graph TD
  g0["_asDouble<br/>8 lines"]:::duplicate
  n1["_asDouble"]:::copy
  g0 -.-> n1
  n2["_asDouble"]:::copy
  g0 -.-> n2

  classDef duplicate fill:#ef9a9a,stroke:#c62828,stroke-width:2px
  classDef copy fill:#ffcdd2,stroke:#c62828
```

### 🔧 Refactoring Suggestion

```mermaid
flowchart LR
  A[Detect Duplicates] --> B{Exact Match?}
  B -->|Yes| C[Extract to Utility]
  B -->|No| D{Similar Structure?}
  D -->|Yes| E[Consider Abstraction]
  D -->|No| F[Keep Separate]
  C --> G[✅ Reduced Duplication]
  E --> G
```
