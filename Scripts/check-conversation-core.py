#!/usr/bin/env python3
"""Run Swift Testing against the app's actual layout sources in a temporary package."""
from pathlib import Path
import shutil
import subprocess
import tempfile
import os
import sys

root = Path(__file__).resolve().parents[1]
sources = [
    "Models/Message.swift",
    "Features/Conversation/Timeline/TimelinePresentation.swift",
    "Features/Conversation/Timeline/TimelineTransition.swift",
    "Features/Conversation/Timeline/TimelineMeasurement.swift",
    "Features/Conversation/ConversationScrollState.swift",
    "Networking/ZulipAuthentication.swift",
    "Networking/AccountKeychain.swift",
    "Networking/ZulipClient.swift",
    "Features/Channels/ConnectionStore.swift",
    "Models/Channel.swift",
    "Models/Topic.swift",
    "Support/Mock/MockData.swift",
    "Support/Mock/MockStore.swift",
]
with tempfile.TemporaryDirectory(prefix="xz-conversation-checks-") as directory:
    package = Path(directory)
    (package / "Sources/ConversationCore").mkdir(parents=True)
    (package / "Tests/ConversationCoreTests").mkdir(parents=True)
    for source in sources:
        shutil.copy2(root / "XZ Chat" / source, package / "Sources/ConversationCore")
    # Compile the actual default-server declaration without the SwiftUI app entry point.
    app_source = (root / "XZ Chat/App/XZ_ChatApp.swift").read_text()
    configuration = app_source.split("// MARK: - Default server\n", 1)[1]
    (package / "Sources/ConversationCore/ZulipConfig.swift").write_text("import Foundation\n" + configuration)
    shutil.copy2(root / "Tests/ConversationCoreTests.swift", package / "Tests/ConversationCoreTests")
    if "--timeline-only" not in sys.argv:
        shutil.copy2(root / "Tests/AuthenticationTests.swift", package / "Tests/ConversationCoreTests")
    (package / "Package.swift").write_text('''// swift-tools-version: 6.2
import PackageDescription
let package = Package(
    name: "ConversationCore",
    platforms: [.macOS(.v26)],
    targets: [
        .target(name: "ConversationCore", swiftSettings: [.defaultIsolation(MainActor.self)]),
        .testTarget(name: "ConversationCoreTests", dependencies: ["ConversationCore"], swiftSettings: [.defaultIsolation(MainActor.self)])
    ]
)
''')
    environment = os.environ.copy()
    if "DEVELOPER_DIR" not in environment and Path("/Applications/Xcode.app/Contents/Developer").exists():
        environment["DEVELOPER_DIR"] = "/Applications/Xcode.app/Contents/Developer"
    environment["CLANG_MODULE_CACHE_PATH"] = str(package / "ModuleCache")
    environment["SWIFTPM_MODULECACHE_OVERRIDE"] = str(package / "ModuleCache")
    subprocess.run(["xcrun", "swift", "test", "--disable-sandbox", "--cache-path", str(package / "Cache"),
                    "--package-path", str(package)], check=True, env=environment)
