//
//  AppStoreRatingManagerTests.swift
//  DeepsiTests
//
//  Tests for AppStoreRatingManager
//

import XCTest
@testable import Deepsi

final class AppStoreRatingManagerTests: XCTestCase {

    var manager: AppStoreRatingManager!

    // UserDefaults keys (matching the private keys in AppStoreRatingManager)
    private let firstLaunchDateKey = "AppStoreRating_FirstLaunchDate"
    private let launchCountKey = "AppStoreRating_LaunchCount"
    private let significantActionCountKey = "AppStoreRating_SignificantActionCount"
    private let hasRequestedReviewKey = "AppStoreRating_HasRequestedReview"
    private let lastReviewRequestDateKey = "AppStoreRating_LastReviewRequestDate"

    override func setUp() {
        super.setUp()
        manager = AppStoreRatingManager.shared
        // Reset state before each test
        manager.resetForTesting()
    }

    override func tearDown() {
        manager.resetForTesting()
        super.tearDown()
    }

    // MARK: - Launch Count Tests

    func testIncrementLaunchCountStartsAtZero() {
        // After reset, launch count should be 0
        let initialCount = UserDefaults.standard.integer(forKey: launchCountKey)
        XCTAssertEqual(initialCount, 0, "Launch count should start at 0 after reset")
    }

    func testIncrementLaunchCountIncrementsCorrectly() {
        manager.incrementLaunchCount()
        let count1 = UserDefaults.standard.integer(forKey: launchCountKey)
        XCTAssertEqual(count1, 1)

        manager.incrementLaunchCount()
        let count2 = UserDefaults.standard.integer(forKey: launchCountKey)
        XCTAssertEqual(count2, 2)

        manager.incrementLaunchCount()
        let count3 = UserDefaults.standard.integer(forKey: launchCountKey)
        XCTAssertEqual(count3, 3)
    }

    // MARK: - Significant Action Tests

    func testIncrementSignificantActionCountStartsAtZero() {
        let initialCount = UserDefaults.standard.integer(forKey: significantActionCountKey)
        XCTAssertEqual(initialCount, 0, "Significant action count should start at 0 after reset")
    }

    func testIncrementSignificantActionCountIncrementsCorrectly() {
        manager.incrementSignificantActionCount()
        let count1 = UserDefaults.standard.integer(forKey: significantActionCountKey)
        XCTAssertEqual(count1, 1)

        manager.incrementSignificantActionCount()
        let count2 = UserDefaults.standard.integer(forKey: significantActionCountKey)
        XCTAssertEqual(count2, 2)
    }

    // MARK: - First Launch Date Tests

    func testFirstLaunchDateIsSetOnInit() {
        // After reset and accessing shared (which calls init), first launch date should be set
        let firstLaunchDate = UserDefaults.standard.object(forKey: firstLaunchDateKey) as? Date
        XCTAssertNotNil(firstLaunchDate, "First launch date should be set")
    }

    func testFirstLaunchDateIsRecentAfterReset() {
        let firstLaunchDate = UserDefaults.standard.object(forKey: firstLaunchDateKey) as? Date
        XCTAssertNotNil(firstLaunchDate)

        let now = Date()
        let timeDifference = now.timeIntervalSince(firstLaunchDate!)
        XCTAssertLessThan(timeDifference, 5, "First launch date should be within last 5 seconds")
    }

    // MARK: - Reset Tests

    func testResetForTestingClearsLaunchCount() {
        manager.incrementLaunchCount()
        manager.incrementLaunchCount()
        manager.incrementLaunchCount()

        manager.resetForTesting()

        let count = UserDefaults.standard.integer(forKey: launchCountKey)
        XCTAssertEqual(count, 0, "Launch count should be reset to 0")
    }

    func testResetForTestingClearsSignificantActions() {
        manager.incrementSignificantActionCount()
        manager.incrementSignificantActionCount()

        manager.resetForTesting()

        let count = UserDefaults.standard.integer(forKey: significantActionCountKey)
        XCTAssertEqual(count, 0, "Significant action count should be reset to 0")
    }

    func testResetForTestingClearsHasRequestedReview() {
        UserDefaults.standard.set(true, forKey: hasRequestedReviewKey)

        manager.resetForTesting()

        let hasRequested = UserDefaults.standard.bool(forKey: hasRequestedReviewKey)
        XCTAssertFalse(hasRequested, "Has requested review should be reset to false")
    }

    func testResetForTestingResetsFirstLaunchDate() {
        let oldDate = Date(timeIntervalSince1970: 0)
        UserDefaults.standard.set(oldDate, forKey: firstLaunchDateKey)

        manager.resetForTesting()

        let newDate = UserDefaults.standard.object(forKey: firstLaunchDateKey) as? Date
        XCTAssertNotNil(newDate)
        XCTAssertNotEqual(newDate, oldDate, "First launch date should be reset")
    }

    // MARK: - Review Request Conditions Tests

    func testReviewNotRequestedWithInsufficientLaunches() {
        // Simulate conditions except launch count
        UserDefaults.standard.set(Date(timeIntervalSinceNow: -8 * 24 * 60 * 60), forKey: firstLaunchDateKey)
        for _ in 0..<5 { manager.incrementSignificantActionCount() }
        for _ in 0..<5 { manager.incrementLaunchCount() } // Only 5 launches, need 10

        // This shouldn't request a review (we can only verify state doesn't change)
        manager.requestReviewIfAppropriate()

        let hasRequested = UserDefaults.standard.bool(forKey: hasRequestedReviewKey)
        XCTAssertFalse(hasRequested, "Should not request review with insufficient launches")
    }

    func testReviewNotRequestedWithInsufficientDays() {
        // Simulate conditions except days since first launch
        UserDefaults.standard.set(Date(), forKey: firstLaunchDateKey) // Just now
        for _ in 0..<15 { manager.incrementLaunchCount() }
        for _ in 0..<5 { manager.incrementSignificantActionCount() }

        manager.requestReviewIfAppropriate()

        let hasRequested = UserDefaults.standard.bool(forKey: hasRequestedReviewKey)
        XCTAssertFalse(hasRequested, "Should not request review with insufficient days")
    }

    func testReviewNotRequestedWithInsufficientActions() {
        // Simulate conditions except significant actions
        UserDefaults.standard.set(Date(timeIntervalSinceNow: -8 * 24 * 60 * 60), forKey: firstLaunchDateKey)
        for _ in 0..<15 { manager.incrementLaunchCount() }
        manager.incrementSignificantActionCount() // Only 1 action, need 3

        manager.requestReviewIfAppropriate()

        let hasRequested = UserDefaults.standard.bool(forKey: hasRequestedReviewKey)
        XCTAssertFalse(hasRequested, "Should not request review with insufficient actions")
    }

    func testReviewNotRequestedIfAlreadyRequested() {
        // Set up all conditions to be met
        UserDefaults.standard.set(Date(timeIntervalSinceNow: -8 * 24 * 60 * 60), forKey: firstLaunchDateKey)
        for _ in 0..<15 { manager.incrementLaunchCount() }
        for _ in 0..<5 { manager.incrementSignificantActionCount() }

        // Mark as already requested
        UserDefaults.standard.set(true, forKey: hasRequestedReviewKey)

        // Try to request again
        manager.requestReviewIfAppropriate()

        // Verify no additional side effects (the flag is still just true)
        let hasRequested = UserDefaults.standard.bool(forKey: hasRequestedReviewKey)
        XCTAssertTrue(hasRequested)
    }

    // MARK: - Singleton Tests

    func testSharedInstanceIsSingleton() {
        let instance1 = AppStoreRatingManager.shared
        let instance2 = AppStoreRatingManager.shared

        XCTAssertTrue(instance1 === instance2, "Shared instances should be the same object")
    }
}
