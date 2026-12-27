import Testing
import Foundation
@testable import Logos

@Suite("AutoHandleEngine", .serialized)
@MainActor
struct AutoHandleEngineTests {

    @Test("fires matching rule and returns response bytes")
    func firesMatchingRule() {
        let engine = AutoHandleEngine(rules: [
            AutoHandleRule(id: "x", name: "x", pattern: "trigger", response: "ok\n", cooldown: 0.001)
        ])
        let response = engine.processChunk("Hello trigger world")
        #expect(response == Array("ok\n".utf8))
    }

    @Test("no fire on non-matching input")
    func noFireOnMiss() {
        let engine = AutoHandleEngine(rules: [
            AutoHandleRule(id: "x", name: "x", pattern: "trigger", response: "ok\n", cooldown: 0.001)
        ])
        let response = engine.processChunk("Hello world")
        #expect(response == nil)
    }

    @Test("respects cooldown")
    func respectsCooldown() async throws {
        let engine = AutoHandleEngine(rules: [
            AutoHandleRule(id: "x", name: "x", pattern: "trigger", response: "ok\n", cooldown: 1.0)
        ])
        _ = engine.processChunk("trigger 1")
        // Immediately second match — should NOT fire (cooldown active)
        let response = engine.processChunk("trigger 2")
        #expect(response == nil)
    }

    @Test("disables rule after runaway")
    func runawayDisable() {
        let engine = AutoHandleEngine(rules: [
            AutoHandleRule(id: "x", name: "x", pattern: "trigger", response: "ok\n", cooldown: 0.001)
        ])
        // Fire 3+ times within 30s — should auto-disable
        for _ in 0..<5 {
            _ = engine.processChunk("trigger")
            Thread.sleep(forTimeInterval: 0.002)  // exceed cooldown but stay within 30s window
        }
        #expect(engine.disabledRuleIDs.contains("x"))
    }

    @Test("status reflects rule states")
    func statusReflection() {
        // persistence: nil so test doesn't load real on-disk state (would
        // make this test order-dependent if H ever wrote to autohandle.json)
        let engine = AutoHandleEngine(rules: AutoHandleRule.defaultRuleset, persistence: nil)
        #expect(engine.currentStatus == .armed)
        engine.disableRule(id: "rate-limit")
        #expect(engine.currentStatus == .partial)
        for rule in AutoHandleRule.defaultRuleset {
            engine.disableRule(id: rule.id)
        }
        #expect(engine.currentStatus == .disabled)
    }

    // spectra-scenario: agent-sessions / Auto-handle in several sessions / four sessions and one
    @Test("sessions do not count against each other")
    func sessionsAreApart() {
        var now = Date()
        let engine = AutoHandleEngine(rules: [
            AutoHandleRule(id: "x", name: "x", pattern: "trigger", response: "ok\n", cooldown: 1)
        ], persistence: nil, now: { now })
        let sessions = (0..<4).map { _ in UUID() }
        for session in sessions {
            #expect(engine.processChunk("trigger", in: session) != nil)
        }
        #expect(engine.processChunk("trigger", in: sessions[0]) == nil)
        #expect(engine.disabledRuleIDs.isEmpty)

        now += 60
        for count in 1...3 {
            #expect(engine.disabledRuleIDs.isEmpty)
            #expect(engine.processChunk("trigger", in: sessions[0]) != nil, "\(count)")
            now += 2
        }
        #expect(engine.disabledRuleIDs == ["x"])
        #expect(engine.processChunk("trigger", in: sessions[1]) == nil)
    }

    @Test("a rule keeps its cooldown when one with a shorter cooldown answers")
    func cooldownsAreApart() {
        var now = Date()
        let engine = AutoHandleEngine(rules: [
            AutoHandleRule(id: "long", name: "", pattern: "wait", response: "ok\n", cooldown: 120),
            AutoHandleRule(id: "short", name: "", pattern: "go", response: "ok\n", cooldown: 1)
        ], persistence: nil, now: { now })
        #expect(engine.processChunk("wait") != nil)
        now += 31
        #expect(engine.processChunk("go") != nil)
        #expect(engine.processChunk("wait") == nil)
        now += 90
        #expect(engine.processChunk("wait") != nil)
    }
}
