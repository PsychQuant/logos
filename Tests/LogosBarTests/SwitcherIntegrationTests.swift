import Foundation
import Testing
@testable import LogosBar

@MainActor
@Suite struct SwitcherIntegrationTests {
    // spectra-scenario: account-credential-isolation / Untrusted display text
    // spectra-scenario: account-credential-isolation / Shared login delegates credential handling to cswap
    @Test func sharedLoginUsesOnlyTheSelectedSlotAndVerifiesTheResult() async throws {
        // Log each argument separately, including its boundary. The fake records a
        // changed login only when the client actually asks for the switch.
        let fake = try FakeCswap(script: #"""
            set -eu
            { printf '%s\0' "$@"; printf '\n'; } >> "$0.calls"
            case "$1" in
                list) cat "$0.list" ;;
                auto) echo '{"schemaVersion":1,"event":"switch","dryRun":true,"to":{"number":7,"email":"test@example.org"}}' ;;
                switch)
                    cp "$0.next" "$0.list"
                    echo '{"schemaVersion":1,"switched":true,"reason":"switched","to":{"number":7,"email":"test@example.org"}}'
                    ;;
                *) exit 1 ;;
            esac
            """#)
        let label = "Studio $(printf untrusted); $HOME | *"
        for (active, suffix) in [(2, "list"), (7, "next")] {
            let snapshot = String(decoding: CswapFixtures.list(active: active), as: UTF8.self)
                .replacingOccurrences(of: "Studio", with: label)
            try Data(snapshot.utf8).write(to: fake.executable.appendingPathExtension(suffix))
        }
        func calls() throws -> String {
            try String(contentsOf: fake.executable.appendingPathExtension("calls"), encoding: .utf8)
        }
        func invocation(_ arguments: String...) -> String {
            arguments.joined(separator: "\0") + "\0\n"
        }
        let list = invocation("list", "--json")
        let preview = invocation("auto", "--once", "--dry-run", "--json")
        let change = invocation("switch", "7", "--json")
        let model = SwitcherModel { CswapClient(executable: fake.executable) }

        await model.refresh()
        let original = try #require(model.active?.id)
        #expect(original == CswapIdentity(number: 2, email: "test@example.org", organizationUuid: "lab"))
        #expect(try calls() == list)

        await model.preview()
        #expect(model.suggestion == .result(.suggested(7)))
        #expect(model.active?.id == original)
        model.query = "Studio"
        let target = try #require(model.visibleRows.first?.account)
        #expect(target.organizationName == label)
        #expect(target.id == CswapIdentity(number: 7, email: "test@example.org", organizationUuid: "studio"))
        #expect(try calls() == list + preview)

        await model.switchLogin(to: target.id)
        #expect(model.status == .confirmed)
        #expect(model.active?.id == target.id)
        #expect(model.suggestion == .idle)
        #expect(try calls() == list + preview + list + change + list)
    }
}
