//
//  PalpitationDetectorTests.swift
//  Unit tests for the Foundation-only detection logic.
//

import XCTest

final class PalpitationDetectorTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_800_000_000)

    private func r(_ minutes: Double, _ bpm: Double, _ motion: MotionContext = .sedentary) -> HRReading {
        HRReading(date: t0.addingTimeInterval(minutes * 60), bpm: bpm, motion: motion)
    }

    func testNormalRestingRateDoesNotFire() {
        XCTAssertNil(PalpitationDetector.evaluate([r(0, 68), r(5, 72), r(10, 70)]))
    }

    func testHighRateAtRestFires() {
        XCTAssertEqual(PalpitationDetector.evaluate([r(0, 70), r(5, 125)]), .highAtRest(bpm: 125))
    }

    func testHighRateDuringActivityIsIgnored() {
        XCTAssertNil(PalpitationDetector.evaluate([r(0, 70), r(5, 150, .active)]))
    }

    func testUnknownMotionIsEligible() {
        XCTAssertEqual(PalpitationDetector.evaluate([r(0, 120, .unknown)]), .highAtRest(bpm: 120))
    }

    func testSuddenJumpFires() {
        XCTAssertEqual(PalpitationDetector.evaluate([r(0, 62), r(4, 65), r(6, 98)]),
                       .suddenJump(from: 62, to: 98))
    }

    func testJumpOutsideWindowDoesNotFire() {
        // Baseline 62 is 12 minutes earlier, outside the 10-minute window.
        XCTAssertNil(PalpitationDetector.evaluate([r(0, 62), r(12, 95)]))
    }

    func testCustomThresholds() {
        var s = DetectorSettings.default
        s.restingThreshold = 100
        XCTAssertEqual(PalpitationDetector.evaluate([r(0, 102)], settings: s), .highAtRest(bpm: 102))
    }

    func testCooldown() {
        let s = DetectorSettings.default
        XCTAssertTrue(PalpitationDetector.cooldownElapsed(lastAlert: nil, now: t0, settings: s))
        XCTAssertFalse(PalpitationDetector.cooldownElapsed(lastAlert: t0, now: t0.addingTimeInterval(600), settings: s))
        XCTAssertTrue(PalpitationDetector.cooldownElapsed(lastAlert: t0, now: t0.addingTimeInterval(1800), settings: s))
    }

    func testSummary() throws {
        let s = try XCTUnwrap(PalpitationDetector.summarize([80, 90, 100, 0]))
        XCTAssertEqual(s.minBPM, 80)
        XCTAssertEqual(s.maxBPM, 100)
        XCTAssertEqual(s.avgBPM, 90)
        XCTAssertEqual(s.sampleCount, 3)
        XCTAssertEqual(s.successiveVariability, 10, accuracy: 0.001)
    }

    func testSummaryOfEmptyIsNil() {
        XCTAssertNil(PalpitationDetector.summarize([]))
    }
}
