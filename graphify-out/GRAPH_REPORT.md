# Graph Report - budgetmane  (2026-10-15)

## Corpus Check
- Corpus is ~242 words - fits in a single context window. You may not need a graph.

## Summary
- 18 nodes · 16 edges · 4 communities (1 shown, 3 thin omitted)
- Extraction: 75% EXTRACTED · 25% INFERRED · 0% AMBIGUOUS · INFERRED: 4 edges (avg confidence: 0.9)
- Token cost: 43,207 input · 0 output

## Community Hubs (Navigation)
- Package Manifest & Docs
- Entrypoint & Tests
- Lint Configuration
- Core Library

## God Nodes (most connected - your core abstractions)
1. `budgetmane package (pubspec)` - 6 edges
2. `budgetmane Command-Line Application` - 2 edges
3. `Project Layout (bin/ entrypoint, lib/ library, test/ unit tests)` - 2 edges
4. `package:lints recommended.yaml` - 2 edges
5. `lints ^6.0.0` - 2 edges
6. `test ^1.25.6` - 2 edges
7. `main` - 1 edges
8. `calculate` - 1 edges
9. `main` - 1 edges
10. `Version 1.0.0 (Initial version)` - 1 edges

## Surprising Connections (you probably didn't know these)
- `Version 1.0.0 (Initial version)` --references--> `budgetmane package (pubspec)`  [INFERRED]
  CHANGELOG.md → pubspec.yaml
- `budgetmane Command-Line Application` --conceptually_related_to--> `budgetmane package (pubspec)`  [INFERRED]
  README.md → pubspec.yaml
- `Project Layout (bin/ entrypoint, lib/ library, test/ unit tests)` --conceptually_related_to--> `test ^1.25.6`  [INFERRED]
  README.md → pubspec.yaml
- `package:lints recommended.yaml` --references--> `lints ^6.0.0`  [INFERRED]
  analysis_options.yaml → pubspec.yaml

## Import Cycles
- None detected.

## Hyperedges (group relationships)
- **budgetmane Dart toolchain configuration** — pubspec_budgetmane, pubspec_dart_sdk, pubspec_lints, pubspec_test, analysis_options_recommended_lints [INFERRED 0.85]

## Communities (4 total, 3 thin omitted)

### Community 0 - "Package Manifest & Docs"
Cohesion: 0.33
Nodes (7): Version 1.0.0 (Initial version), budgetmane package (pubspec), Dart SDK ^3.13.4, path ^1.9.0, test ^1.25.6, budgetmane Command-Line Application, Project Layout (bin/ entrypoint, lib/ library, test/ unit tests)

## Knowledge Gaps
- **7 isolated node(s):** `main`, `calculate`, `main`, `Version 1.0.0 (Initial version)`, `package:lints core.yaml` (+2 more)
  These have ≤1 connection - possible missing edges or undocumented components. (Counts symbols only; 9 node(s) total have ≤1 connection when file, concept and rationale nodes are included.)
- **3 thin communities (<3 nodes) omitted from report** — run `graphify query` to explore isolated nodes.

## Suggested Questions
_Questions this graph is uniquely positioned to answer:_

- **Why does `budgetmane package (pubspec)` connect `Package Manifest & Docs` to `Lint Configuration`?**
  _High betweenness centrality (0.224) - this node is a cross-community bridge._
- **Are the 2 inferred relationships involving `budgetmane package (pubspec)` (e.g. with `Version 1.0.0 (Initial version)` and `budgetmane Command-Line Application`) actually correct?**
  _`budgetmane package (pubspec)` has 2 INFERRED edges - model-reasoned connections that need verification._
- **What connects `main`, `calculate`, `main` to the rest of the system?**
  _7 weakly-connected nodes found - possible documentation gaps or missing edges._
- **Why does `lints ^6.0.0` connect `Lint Configuration` to `Package Manifest & Docs`?**
  _High betweenness centrality (0.103) - this node is a cross-community bridge._