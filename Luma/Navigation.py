"""Connect Luma's iPhone app and tab hierarchy to the existing Mixer stores and routes."""
from pathlib import Path


def apply(root: Path) -> None:
    marker = "// Luma: iPhone navigation\n"
    changes = {}

    def patch(name, *operations):
        path = root / "Koda" / name
        source = path.read_text()
        if marker in source:
            return
        for operation in operations:
            old, new = operation(source) if callable(operation) else operation
            if source.count(old) != 1:
                raise ValueError(f"{name}: expected a single occurrence of {old[:80]!r}")
            source = source.replace(old, new, 1)
        changes[path] = source.rstrip() + "\n" + marker

    def dock(source):
        """Replace both the pinned shell and the previous split music/video shell."""
        if "videoSearchPath: $videoSearchPath" in source:
            return source
        start = source.index("        return ", source.index("        @Bindable var model = model"))
        modes = source.index("        // Each mode opens on its own Home.", start)
        bar = source.index("        .tabBarMinimizeBehavior(.onScrollDown)", modes)
        cover = source.index("        .fullScreenCover(isPresented: $showsNowPlaying)", bar)
        old_accessory = source.index("#if os(iOS)\n/// The mini player as the tab bar", cover)
        return source[:start] + """        return MainTabView(
            homePath: $homePath, discoverPath: $discoverPath, radioPath: $radioPath,
            libraryPath: $libraryPath, searchPath: $searchPath, videosPath: $videosPath,
            subscriptionsPath: $subscriptionsPath, watchedPath: $watchedPath,
            videoSearchPath: $videoSearchPath, showsNowPlaying: $showsNowPlaying,
            showsVideoBar: showsVideoBar, playerTransition: playerTransition
        )
        .id(model.roster.activeID)
""" + source[modes:bar] + """        .scrollEdgeEffectStyle(.soft, for: .all)
""" + source[cover:old_accessory].rstrip() + "\n" + marker

    # Shared AppIntents indexing and environment injection stay available to both platforms.
    patch("App/KodaApp.swift",
          ("@main\nstruct KodaApp: App {", "#if os(macOS)\n@main\nstruct KodaApp: App {"),
          ("/// Changes when what Siri and Spotlight are told about does.\nprivate struct IntentsIndexKey: Equatable {",
           "#endif\n\n/// Changes when what Siri and Spotlight are told about does.\nstruct IntentsIndexKey: Equatable {"))
    patch("App/AppModel.swift",
          ("    case home, radio, library, search\n", "    case home, discover, radio, library, search\n"),
          ("case .home, .radio, .library, .search: .music", "case .home, .discover, .radio, .library, .search: .music"))
    patch("App/RootView.swift",
          ("    @State private var homePath: [Route] = []",
           "    @State private var homePath: [Route] = []\n    @State private var discoverPath: [Route] = []"),
          ("            case .home: homePath = []",
           "            case .home: homePath = []\n            case .discover: discoverPath = []"),
          ("            homePath = []\n            radioPath = []",
           "            homePath = []\n            discoverPath = []\n            radioPath = []"),
          ("            case .home: homePath.append(route)",
           "            case .home: homePath.append(route)\n            case .discover: discoverPath.append(route)"))
    # MacRootView is also compiled on iOS; its shared AppTab switch must remain exhaustive.
    patch("Mac/MacRootView.swift",
          ("            case .home:\n                musicExpanded = true",
           "            case .home, .discover:\n                musicExpanded = true"))
    patch("App/MacShell.swift",
          ('            Button("Radio") { model.go(to: .radio) }',
           '''            #if os(iOS)
            Button("Discover") { model.go(to: .discover) }
                .keyboardShortcut("d", modifiers: [.command, .option])
            #endif
            Button("Radio") { model.go(to: .radio) }'''))
    # Run on already prepared Xcode trees too, without repeating the route patches.
    shell = root / "Koda/App/RootView.swift"
    changes[shell] = dock(changes[shell] if shell in changes else shell.read_text())
    for path, source in changes.items():
        path.write_text(source)
