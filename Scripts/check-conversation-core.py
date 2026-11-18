#!/usr/bin/env python3
"""Run Swift Testing against the app's actual layout sources in a temporary package."""
from pathlib import Path
import shutil
import subprocess
import tempfile
import os

root = Path(__file__).resolve().parents[1]
sources = [
    "Models/Message.swift",
    "Features/Conversation/Timeline/TimelinePresentation.swift",
    "Features/Conversation/Timeline/TimelineLayout.swift",
    "Features/Conversation/ConversationScrollState.swift",
]
with tempfile.TemporaryDirectory(prefix="xz-conversation-checks-") as directory:
    package = Path(directory)
    (package / "Sources/ConversationCore").mkdir(parents=True)
    (package / "Tests/ConversationCoreTests").mkdir(parents=True)
    for source in sources:
        shutil.copy2(root / "XZ Chat" / source, package / "Sources/ConversationCore")
    shutil.copy2(root / "Tests/ConversationCoreTests.swift", package / "Tests/ConversationCoreTests")
    (package / "Package.swift").write_text('''// swift-tools-version: 6.2
import PackageDescription
let package = Package(
    name: "ConversationCore",
    platforms: [.macOS(.v26)],
    targets: [
        .target(name: "ConversationCore"),
        .testTarget(name: "ConversationCoreTests", dependencies: ["ConversationCore"])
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
