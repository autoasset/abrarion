# PROJECT KNOWLEDGE BASE

**Generated:** 2026-01-19
**Context:** Swift CLI (SPM), Asset Orchestration, Mission Pattern

## OVERVIEW
`abrarion` is a Swift-based CLI tool for cross-platform asset management (iOS, Android, Flutter, HarmonyOS). It operates on a **Mission-driven architecture** where tasks are defined in YAML/JSON and executed by strict "Makers".
**Stack:** Swift 5.7+, SPM, ArgumentParser, Yams, Stencil (via Stem).

## STRUCTURE
```
.
├── Package.swift           # Dependencies (remote SPM only)
├── Sources/
│   ├── abrarion/           # CLI Entry (@main, Subcommands)
│   └── Features/           # Monolithic target for ALL logic
│       ├── Mission/        # Core Execution Engine
│       ├── XCAssets/       # Deep Domain Models (Apple Assets)
│       ├── *Maker/         # Platform implementations (Android, Flutter, etc)
│       └── Common/         # Shared Utils (Reporting, FileTags)
├── Tests/
│   └── abrarionTests/      # Data-driven XCTest suite
├── scripts/                # Build & Release automation
└── .github/workflows/      # Release CI
```

## WHERE TO LOOK
| Task | Location | Notes |
|------|----------|-------|
| **CLI Config** | `Sources/abrarion/` | `abrarion.swift`, `Default.swift` |
| **Core Engine** | `Sources/Features/Mission/` | `MissionManager`, `MissionTask` |
| **Apple Assets** | `Sources/Features/XCAssets/` | Strict schema modeling |
| **Generators** | `Sources/Features/*Maker/` | Implementation of asset generation |
| **Shared Utils** | `Sources/Features/Common/` | `XCReport`, `XCFileTags` |
| **CI/Release** | `scripts/build.sh` | **Source of Truth** for release logic |

## CONVENTIONS
- **Architecture**: **Plugins ("Makers")** implement `MissionInstance`.
- **Validation**: Fail early. Use `fatalError` for invalid schema enums.
- **Reporting**: Use `XCReport.shared` for domain errors (redundancy, missing files).
- **Versioning**: Manually injected into `Sources/Features/AppInfo.swift` via `sed`.
- **Async**: `async/await` used throughout IO and Mission execution.

## ANTI-PATTERNS (THIS PROJECT)
- **DO NOT** use absolute path dependencies in `Package.swift`; use remote URL dependencies (e.g. `STFilePath` from 1.3.7).
- **DO NOT** split logic into multiple SPM targets (Project uses Monolithic `Features`).
- **DO NOT** rely on `swift test` in CI (Currently only `publish.yml` exists).
- **DO NOT** assume file existence; strict `StemError` on missing inputs.

## COMMANDS
```bash
# Build (Universal)
./scripts/build.sh

# Run (Local)
swift run abrarion --config missions.yaml

# Test
swift test

# Release (bump version + universal build + push/tag/GitHub Release/Homebrew tap)
PATH=/opt/homebrew/bin:$PATH ./scripts/build.sh -v 2.0.4 -p
```

## CRITICAL NOTES
1.  **Dependency**: `Package.swift` uses remote `STFilePath` (1.3.7+) since 2.0.3; do not reintroduce local path dependencies. `Package.resolved` must be committed alongside dependency changes.
2.  **Release Redundancy**: Logic exists in `build.sh`, `Publish.swift`, and `publish.yml`. Prefer `build.sh`; CI (`publish.yml`) has not been triggered by tags in practice, so local `-p` is the working path.
3.  **Config**: Supports `${VAR}` interpolation via `VariablesManager`.
4.  **Release Output Path**: Swift 6 (SwiftPM) writes the universal binary to `.build/out/Products/Release/abrarion`; older toolchains use `.build/apple/Products/Release/abrarion`. `build.sh` and `publish.yml` probe both paths — keep that probe when editing release scripts.
5.  **Release Prerequisites**: `gh` CLI is at `/opt/homebrew/bin/gh` and must be on `PATH` for the publish step; `git push` + tag `X.Y.Z` triggers nothing in Actions (workflow shows 0 runs), so `-p` must complete locally (release + Homebrew tap commit/tag). The publish step runs `git add . && git commit -m "Release version X.Y.Z"` — commit or review working-tree changes before running it.
6.  **Release Verification**: after publishing, confirm the release asset SHA256 matches `Formula/abrarion.rb` in `autoasset/homebrew-abrarion`, the binary is `x86_64 arm64`, and `abrarion --version` prints the new version.
7.  **Tests**: `swift test` has 3 pre-existing environment-dependent failures (`HarmonyOSColorDiffTests.testColorDifference` missing `/path/to/old/color.json`, `IconFontTests.testMaker` directory path, `MissionTests.testExample` assertion crash) unrelated to recent changes; new HarmonyOS maker tests pass.
