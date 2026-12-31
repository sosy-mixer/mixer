"""Exercise the integration in isolation against a pristine or prepared iKoda tree."""
import hashlib
from pathlib import Path
import plistlib
import shutil
import subprocess
import sys
import tempfile

repo = Path(__file__).resolve().parents[1]
source = Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else repo / "Source"


def snapshot(base):
    return {p.relative_to(base): hashlib.sha256(p.read_bytes()).digest()
            for p in base.rglob("*") if p.is_file()}


def check():
    with tempfile.TemporaryDirectory(prefix="Mixer iOS ") as tmp:
        stage = Path(tmp)
        root = stage / "Source"
        shutil.copytree(source, root, ignore=shutil.ignore_patterns(".git", "DerivedData", ".build", "build"))
        shutil.copytree(repo / "iOS", stage / "iOS")
        shutil.copytree(repo / "Loop", stage / "Loop")
        shutil.copytree(repo / "Luma", stage / "Luma")
        shutil.copytree(repo / "Features", stage / "Features")
        cmd = [sys.executable, str(repo / "integrate.py")]
        subprocess.run(cmd, cwd=stage, check=True)
        first = snapshot(root)
        subprocess.run(cmd, cwd=stage, check=True)
        assert snapshot(root) == first, "Patch changed a previously integrated file"

        project = (root / "Koda.xcodeproj/project.pbxproj").read_text()
        assert project.count("PRODUCT_BUNDLE_IDENTIFIER = io.sosy.acestep;") == 2
        assert "SWIFT_OBJC_BRIDGING_HEADER" not in project
        assert "PBXFileSystemSynchronizedRootGroup" in project
        info = plistlib.loads((root / "Koda-Info.plist").read_bytes())
        assert info["CADisableMinimumFrameDurationOnPhone"] and info["UIFileSharingEnabled"]
        assert "audio" in info["UIBackgroundModes"]
        assert info["NSLocalNetworkUsageDescription"].strip()
        assert info["NSAppTransportSecurity"] == {"NSAllowsLocalNetworking": True}
        shared = plistlib.loads((root / "Koda-iOS.entitlements").read_bytes())
        assert "group.io.sosy.acestep" in shared["com.apple.security.application-groups"]

        screens = root / "Koda/Screens"
        settings = (screens / "SettingsView.swift").read_text()
        assert settings.count("MixerBackupSettingsView()") == 1
        picker = (root / "Luma/App/MixerBackupPicker.swift").read_text()
        options = (root / "Luma/App/MixerOptions.swift").read_text()
        assert "forOpeningContentTypes: [.data, .item], asCopy: true" in picker
        assert "onDismiss: loadCopy" in picker and "documentPickerWasCancelled" in picker
        assert "mixerBackupImporter(isPresented: $reading" in options and ".fileImporter(" not in options
        assert 'Button("Replace Library", role: .destructive)' in picker
        assert picker.count("try library.restore(from: data)") == 1
        assert (root / "KodaCore/Sources/KodaCore/Library/MixerLibraryImport.swift").read_bytes() == (stage / "Features/MixerLibraryImport.swift").read_bytes()
        for name in ("Home", "Library", "Radio", "Search"):
            code = (screens / (name + "View.swift")).read_text()
            assert code.count('MixerAIButton(section: "' + name + '")') == 1
        for path in (stage / "iOS").glob("*.swift"):
            assert (screens / path.name).read_bytes() == path.read_bytes()
        view = (root / "Koda/App/RootView.swift").read_text()
        assert view.count(".mixerResetTabPaths") == 1
        tabs = (root / "Luma/App/MainTabView.swift").read_text()
        bar = (root / "Luma/App/MixerTabBar.swift").read_text()
        assert "MiniPlayerAccessory" not in view and "TabView(selection:" not in view
        assert view.count("MainTabView(") == 1
        for tab in ("home", "discover", "radio", "library", "search", "videos", "subscriptions", "watched", "videoSearch"):
            assert f"{tab}Path: $" + tab + "Path" in view
            assert f"case .{tab}: $" + tab + "Path" in tabs
            assert f"id: .{tab}," in bar
        assert '.matchedTransitionSource(id: "player", in: playerTransition)' in tabs
        assert '.zoom(sourceID: "player", in: playerTransition)' in view
        assert "safeAreaInset(edge: .bottom" in tabs and "!model.isSelectingSongs" in tabs
        assert "accessibilityHidden(!active)" in tabs and "allowsHitTesting(active)" in tabs
        assert "spring(response: 0.35, dampingFraction: 0.8)" in tabs
        assert 'matchedGeometryEffect(id: "tabPill"' in bar and ".glassEffect(.clear," in bar
        assert bar.count("UIImpactFeedbackGenerator(style: .soft).impactOccurred()") == 1
        assert (root / "Luma/Notices/PosterLab-LICENSE.txt").is_file()
        now_playing = (root / "Koda/Player/NowPlayingView.swift").read_text()
        assert "MixerPlainPlayer()" in now_playing
        assert "MixingCovers(artwork: player.current?.artwork" in now_playing
        assert "animated: nil, isPlaying: false" in now_playing
        assert "private var showsMotionArt: Bool { false }" in now_playing
        assert "MixerCoverLook(" not in now_playing
        artwork = (root / "Koda/Images/ArtworkView.swift").read_text()
        assert "ArtworkRequest(url: url, pixels: pixels)" in artwork
        fetch = artwork.index("let loaded = await ImagePipeline.shared.image(")
        check = artwork.index("guard !Task.isCancelled else { return }", fetch)
        assert fetch < check < artwork.index("image = loaded", fetch)
        player = (root / "KodaCore/Sources/KodaCore/Playback/Player.swift").read_text()
        for token in ("func setMixerGraphicEQ", "func setMixerMastering", "var mixerSpectrum", "func setMixerMorphEQ"):
            assert player.count(token) == 1, token
        assert 'song.id.hasPrefix("mixer-")' in player
        assert "mixerVisualPCM" not in player
        assert now_playing.count("BestPartLoopControl()") == 1
        assert now_playing.count('Menu("Best Part Loop"') == 1
        assert player.count("func startBestPartLoop()") == 1
        assert player.count("guard bestPart == nil else { return }") >= 4
        assert "item.forwardPlaybackEndTime = loopOriginalEnd" in player
        assert "self.loopSeek == ticket" in player
        assert "self.loopRequest == request" in player
        finish = player[player.index("private func itemEnded("):]
        assert finish.index("if restartBestPart(item)") < finish.index("queue.advance(")
        playback = root / "KodaCore/Sources/KodaCore/Playback"
        assert (playback / "BestPart.swift").read_bytes() == (stage / "Loop/BestPart.swift").read_bytes()
        analyzer = (playback / "AutoMix/AutoMixAnalyzer.swift").read_text()
        assert analyzer.count("func bestPart(for stream:") == 1
        assert "from start: TimeInterval = 0" in analyzer
        dsp = (root / "KodaCore/Sources/KodaCore/Playback/AutoMix/TransitionDSP.swift").read_text()
        assert "visualSnapshot" not in dsp and "var spectrum = SIMD3" in dsp
        luma = (root / "Luma.xcodeproj/project.pbxproj").read_text()
        assert "path = Luma.app;" in luma and luma.count("path = Luma;") == 1
        assert 'DBA4A7502F9BBFCB008BC5A9 /* Luma */' in luma
        assert '1FA79FA3307FF22C0099A7C2' not in luma
        assert 'FoliaPlayer in Resources' in luma
        assert 'MainTabView(' in view and 'case .discover: discoverPath.append(route)' in view
        assert 'FullPlayerView(panel: $panel' in now_playing
        app = (root / "Luma/App/LumaApp.swift").read_text()
        assert '@main' in app and 'SignIn' not in app
        assert 'music = YouTubeMusic()' in (root / "Koda/App/AppModel.swift").read_text()
        assert 'SignIn' not in (root / 'Luma/App/MainTabView.swift').read_text()
        screen = (root / "Luma/Lyrics/FoliaLyrics.swift").read_text()
        for name in 'diorama pendolo lumiere hanabi'.split():
            assert '"' + name + '"' in screen
        assert 'SyncedLyrics.lead - offset' in screen
        assert 'Text("Scrolling · Native")' not in screen
        assert 'PlayerBackdrop()' in (root / "Luma/Native/FullPlayerView.swift").read_text()
        assert 'case youLyPlus, betterLyrics, lrclib' in (root / "KodaCore/Sources/KodaCore/Lyrics/LyricsClient.swift").read_text()
        assert 'case .netease:' not in (root / "KodaCore/Sources/KodaCore/Lyrics/LyricsClient.swift").read_text()
        assert 'Lyrics.index(of: time, in: lines)' in screen
        assert 'FoliaLyrics(lines: lines' in (root / "Koda/Player/KaraokeLyrics.swift").read_text()
        print("Luma player, 4 animations, route integration and local profile checks passed.")
        print("iKoda integration, chat buttons, navigation, player, EQ and repeated patch checks passed.")


if __name__ == "__main__":
    check()
