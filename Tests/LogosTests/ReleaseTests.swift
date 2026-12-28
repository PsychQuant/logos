import Foundation
import Testing

/// What a download of Logos contains and has to pass (#175).
@Suite("Release", .serialized)
struct ReleaseTests {
    // spectra-scenario: app-release / The places that state the version / the version of this release
    @Test("every place states the newest version of the changelog")
    func oneVersion() throws {
        let changelog = try Self.text("CHANGELOG.md")
        let newest = try #require(changelog.firstMatch(of: /(?m)^## \[([0-9]+\.[0-9]+\.[0-9]+)\]/)).output.1
        let app = try Self.info("Info.plist"), host = try Self.info("TrackB-Info.plist")
        let project = try Self.text("project.yml")
        #expect(app.version == newest)
        #expect(host == app)
        #expect(project.matches(of: /MARKETING_VERSION: *"?([0-9.]+)/).map(\.output.1) == [newest])
        #expect(project.matches(of: /CURRENT_PROJECT_VERSION: *"?([0-9.]+)/).map { String($0.output.1) } == [app.build])
    }

    @Test("a new package needs its licence in assemble-app.sh and check-release.sh")
    func licences() throws {
        let packages = try Self.text("Package.swift").matches(of: /\.package\(url: ".*\/(.+?)\.git"/).map { String($0.output.1) }
        #expect(packages.sorted() == ["Highlightr", "SwiftTerm", "Yams"])
    }

    // spectra-scenario: app-release / An app that is not complete / one thing wrong at a time
    @Test("an app that lacks something is refused, with the reason", arguments: [
        (#"rm "$R/SwiftTerm_SwiftTerm.bundle/default.metallib""#, "default.metallib"),
        (#"mkdir "$R/SwiftTerm_SwiftTerm.bundle/old"; mv "$R"/SwiftTerm_SwiftTerm.bundle/*.metallib "$R/SwiftTerm_SwiftTerm.bundle/old""#,
         "default.metallib"),
        (#"rm "$R/Highlightr_Highlightr.bundle/highlight.min.js""#, "highlight.min.js"),
        (#"rm "$R/Highlightr_Highlightr.bundle/xcode.min.css""#, "xcode.min.css"),
        (#"mkdir "$R/Highlightr_Highlightr.bundle/new"; cd "$R/Highlightr_Highlightr.bundle"; mv xcode.min.css new; mv new xcode.min.css"#,
         "xcode.min.css"),
        (#"mkdir "$R/New_New.bundle"; echo new > "$R/New_New.bundle/new""#, "New_New.bundle"),
        (#"rm -R "$R/Licenses""#, "licence"),
        (#"rm "$R/Licenses/highlight.js.txt""#, "highlight.js"),
        (#"rm "$R/AppIcon.icns""#, "icon"),
        (#"lipo -thin arm64 "$PROGRAM" -output one && mv one "$PROGRAM""#, "x86_64"),
        (#"lipo -thin x86_64 "$PROGRAM" -output one && mv one "$PROGRAM""#, "arm64"),
        (#"""
        xcrun clang -arch x86_64 -mmacosx-version-min=26.0 -o newer main.c
        lipo "$PROGRAM" -replace x86_64 newer -output both && mv both "$PROGRAM"
        """#, "x86_64 needs macOS 26.0"),
        (#"install_name_tool -add_rpath /Applications/Xcode.app/lib "$PROGRAM""#, "/Applications/Xcode.app/lib"),
        (#"install_name_tool -add_rpath @loader_path/../../../lib "$PROGRAM""#, "@loader_path/../../../lib"),
        (#"install_name_tool -add_rpath "/usr/lib/swift beta" "$PROGRAM""#, "/usr/lib/swift beta"),
        (#"""
        echo 'int extra(void) { return 0; }' > extra.c; echo 'int extra(void); int main(void) { return extra(); }' > main.c
        both='-arch arm64 -arch x86_64 -mmacosx-version-min=15.0'
        xcrun clang $both -dynamiclib -install_name @rpath/libextra.dylib -o libextra.dylib extra.c
        xcrun clang $both -o "$PROGRAM" main.c libextra.dylib
        """#, "@rpath/libextra.dylib"),
        (#"echo not a program > "$PROGRAM""#, "cannot be read"),
        (#"echo /Users/someone/logos > "$R/note.txt""#, "note.txt"),
        (#"plutil -replace LSMinimumSystemVersion -string 26.0 "$APP/Contents/Info.plist""#, "macOS 15")
    ])
    func incomplete(change: String, reason: String) throws {
        let app = try SampleApp()
        let before = try app.check()
        #expect(before.status == 0, "\(before.output)")
        try app.run(change)
        try app.sign()
        let result = try app.check()
        #expect(result.status != 0)
        #expect(result.output.contains(reason), "\(result.output)")
    }

    // spectra-scenario: app-release / Something a build leaves behind / the list of files of the shaders
    @Test("what a build leaves beside the resources does not get into the app")
    func leftovers() throws {
        let app = try SampleApp(before: "echo /Users/someone/logos > built/SwiftTerm_SwiftTerm.bundle/Shaders.dat")
        let result = try app.check()
        #expect(result.status == 0, "\(result.output)")
        try app.run(#"test -z "$(find "$APP" -name Shaders.dat)""#)
    }

    // spectra-scenario: app-release / A signature that is not right / changed, soft and curious
    @Test("a signature that is not right is refused", arguments: [
        #"echo more >> "$R/Licenses/Yams.txt""#,
        #"codesign --force --sign - --entitlements "$ENTITLEMENTS" "$APP""#,
        #"""
        plutil -convert xml1 -o less.plist "$ENTITLEMENTS"
        plutil -remove 'com\.apple\.security\.device\.audio-input' less.plist
        codesign --force --options runtime --sign - --entitlements less.plist "$APP"
        """#,
        "plutil -remove NSMicrophoneUsageDescription \"$APP/Contents/Info.plist\"; eval \"$SIGN\"",
        "plutil -replace NSMicrophoneUsageDescription -string 'Logos wants to use the microphone.' \"$APP/Contents/Info.plist\"; eval \"$SIGN\"",
        // The text of the other permission.
        #"""
        text="$(plutil -extract NSAppleEventsUsageDescription raw "$APP/Contents/Info.plist")"
        plutil -replace NSMicrophoneUsageDescription -string "$text" "$APP/Contents/Info.plist"; eval "$SIGN"
        """#,
        #"""
        text="$(plutil -extract NSAppleEventsUsageDescription raw "$APP/Contents/Info.plist")"
        plutil -replace NSMicrophoneUsageDescription -string "$text Logos wants to use the microphone." "$APP/Contents/Info.plist"
        eval "$SIGN"
        """#,
        #"""
        plutil -convert xml1 -o more.plist "$ENTITLEMENTS"
        plutil -insert 'com\.apple\.security\.get-task-allow' -bool YES more.plist
        codesign --force --options runtime --sign - --entitlements more.plist "$APP"
        """#,
        // Right for Apple silicon only.
        #"""
        lipo "$PROGRAM" -thin arm64 -output right
        codesign --force --sign - --entitlements "$ENTITLEMENTS" "$APP"
        lipo "$PROGRAM" -replace arm64 right -output both && mv both "$PROGRAM"
        """#
    ])
    func signature(change: String) throws {
        let app = try SampleApp()
        #expect(try app.check().status == 0)
        try app.run(change)
        #expect(try app.check().status != 0)
    }

    // spectra-scenario: app-release / A stand-in signature / only for CI
    @Test("a stand-in signature is not for the public")
    func standIn() throws {
        let app = try SampleApp()
        #expect(try app.check().status == 0)
        let result = try app.check("--public")
        #expect(result.status != 0)
        #expect(result.output.contains("Developer ID"), "\(result.output)")
    }

    private static let root = URL(filePath: #filePath).deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()

    private static func text(_ name: String) throws -> String {
        try String(contentsOf: root.appending(path: name), encoding: .utf8)
    }

    private struct Version: Equatable { let version, build: String }

    private static func info(_ name: String) throws -> Version {
        let data = try Data(contentsOf: root.appending(path: name))
        let plist = try #require(try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
        return Version(
            version: try #require(plist["CFBundleShortVersionString"] as? String),
            build: try #require(plist["CFBundleVersion"] as? String))
    }

    /// A Logos.app put together as for a release, around a program that does nothing.
    private final class SampleApp {
        private let folder: URL
        private var app: URL { folder.appending(path: "Logos.app") }

        /// `before` runs when the build is done and the app is not put together yet.
        init(before: String = ":") throws {
            folder = FileManager.default.temporaryDirectory.appending(path: "logos release \(UUID().uuidString)")
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try run("""
                mkdir -p built/SwiftTerm_SwiftTerm.bundle built/Highlightr_Highlightr.bundle
                echo a > built/SwiftTerm_SwiftTerm.bundle/default.metallib
                for name in highlight.min.js pojoaque.min.css xcode.min.css; do echo b > built/Highlightr_Highlightr.bundle/$name; done
                for package in SwiftTerm Highlightr Yams; do mkdir -p packages/$package; echo MIT > packages/$package/LICENSE; done
                mkdir -p packages/Highlightr/src/assets/highlighter; echo BSD > packages/Highlightr/src/assets/highlighter/LICENSE
                echo 'int main(void) { return 0; }' > main.c
                xcrun clang -arch arm64 -arch x86_64 -mmacosx-version-min=15.0 -Wl,-headerpad_max_install_names -o built/Logos main.c
                \(before)
                "$ROOT/Tools/assemble-app.sh" built "$APP" packages
                """)
            try sign()
        }

        deinit { try? FileManager.default.removeItem(at: folder) }

        func sign() throws {
            try run("eval \"$SIGN\"")
        }

        func run(_ script: String) throws {
            let result = try shell(["-ec", script])
            try #require(result.status == 0, "\(result.output)")
        }

        func check(_ arguments: String...) throws -> (status: Int32, output: String) {
            try shell([root.appending(path: "Tools/check-release.sh").path] + arguments + [app.path])
        }

        private func shell(_ arguments: [String]) throws -> (status: Int32, output: String) {
            let process = Process(), pipe = Pipe()
            process.executableURL = URL(filePath: "/bin/bash")
            process.arguments = arguments
            process.currentDirectoryURL = folder
            process.environment = ProcessInfo.processInfo.environment.merging([
                "ROOT": root.path, "APP": app.path, "R": app.appending(path: "Contents/Resources").path,
                "SIGN": "codesign --force --options runtime --sign - --entitlements \"$ENTITLEMENTS\" \"$APP\"",
                "PROGRAM": app.appending(path: "Contents/MacOS/Logos").path,
                "ENTITLEMENTS": root.appending(path: "Resources/Logos.entitlements").path
            ]) { $1 }
            process.standardOutput = pipe
            process.standardError = pipe
            try process.run()
            let output = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
            process.waitUntilExit()
            return (process.terminationStatus, output)
        }
    }
}
