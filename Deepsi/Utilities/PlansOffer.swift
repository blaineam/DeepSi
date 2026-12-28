//
//  PlansOffer.swift
//  Deepsi
//
//  Shows DeepSi Pro and the look packs on their own, rarely, to someone who keeps taking depth photos and has bought nothing. The rule is
//  the one the owner's other apps use (SuiteOffer.swift, a copy): five captures on three different days, three offers
//  in all, weeks apart, a quiet week around a review request, and never when the App Store cannot say whether this
//  person paid. The only moment it may appear is when the gallery is closed, never while a photo or video is taken.
//

import Foundation

@MainActor
enum PlansOffer {
    static let center = makeCenter()

    private static func makeCenter() -> SuiteOfferCenter {
        let center = SuiteOfferCenter(
            policy: SuiteOfferPolicy(appID: "com.blainemiller.Deepsi", rules: .utility),
            productIDs: Unlock.allCases.map(\.productID),
            ownership: {
                await ProStore.shared.refresh()
                return await .check(alreadyPaid: !ProStore.shared.owned.isEmpty)
            })
        center.isEnabled = !ScreenshotMode.isActive
        #if DEBUG
        if UITestMode.isActive { center.isEnabled = false }
        #endif
        return center
    }

    /// A capture reached the library. It counts for the offer and for the review request, which keep out of each other's way.
    static func captured() {
        center.finishedSomething()
        AppStoreRatingManager.shared.incrementSignificantActionCount()
        if center.mayAskForReview { AppStoreRatingManager.shared.requestReviewIfAppropriate() }
    }
}
