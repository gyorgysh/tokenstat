// SPDX-License-Identifier: LicenseRef-tokenstat-source-available
//
// Source-available: source sharing and own builds are permitted.
// Store and commercial distribution of builds is reserved. See LICENSE.
// "tokenstat" is a trademark of pueev OU. See TRADEMARK.md.

import Foundation
import StoreKit

#if !os(macOS)

enum ClientStoreInterval: String {
    case year
    case month
}

/// App Store plans. Same rungs and prices as the website, billed by
/// Apple. The Mac target must not compile this file into a purchase path.
///
/// **The group order in App Store Connect is not the price order, and the
/// difference is deliberate.** Levels decide whether a change is charged today
/// or waits for the renewal, so each yearly plan is stacked with the monthly
/// plan of the tier *above* it rather than with its own:
///
///     1  Legend yearly
///     2  Patron yearly, Legend monthly
///     3  Supporter yearly, Patron monthly
///
/// No two products of one duration share a level, so same-duration moves are
/// the plain tier ladder: a climb is immediate, a drop waits. The offset is
/// what makes every mixed-duration move behave: monthly to yearly is a level
/// climb, so it is immediate, and yearly to monthly is a level drop or a
/// same-level crossgrade, so it always waits.
///
/// Apple's own example pairs each tier's two durations at one level. That
/// reads tidier and is wrong for this ladder: it puts Legend monthly above
/// Patron yearly, which turns "Patron yearly to Legend monthly" into an
/// immediate upgrade, and Apple then refunds almost the whole unused year. A
/// paid annual plan becomes a way out with the money back. The website blocks
/// that same move outright (`changeKind`, `yearly_to_monthly_upgrade`). It also
/// makes monthly to yearly wait, so the annual charge is delayed by up to a
/// month.
///
/// Supporter yearly to Legend monthly is still an immediate upgrade. Apple
/// determines the credit for the unused annual term and the new charge; they
/// are not the same price now that Supporter is $20/year.
///
/// `Tokenstat.storekit` carries the same order for local testing. Nothing in
/// the app hardcodes these numbers, `planChange` reads `groupLevel` from
/// StoreKit, but a reorder in App Store Connect silently changes what every
/// button does, so move all three together.
enum ClientStoreProduct: String, CaseIterable, Identifiable {
    case supporter = "ai.tokenstat.supporter.yearly"
    case patron = "ai.tokenstat.patron.yearly"
    case legend = "ai.tokenstat.legend.yearly"
    case patronMonthly = "ai.tokenstat.patron.monthly"
    case legendMonthly = "ai.tokenstat.legend.monthly"

    var id: String { rawValue }

    var interval: ClientStoreInterval {
        switch self {
        case .supporter, .patron, .legend: return .year
        case .patronMonthly, .legendMonthly: return .month
        }
    }

    var tier: String {
        switch self {
        case .supporter: return "supporter"
        case .patron, .patronMonthly: return "patron"
        case .legend, .legendMonthly: return "legend"
        }
    }

    var title: String {
        switch self {
        case .supporter: return L10n.text("apple.clientstore.supporter.2ce6c010")
        case .patron, .patronMonthly: return L10n.text("apple.clientstore.patron.dbcd07c6")
        case .legend, .legendMonthly: return L10n.text("apple.clientstore.legend.7482e374")
        }
    }

    var summary: String {
        switch self {
        case .supporter: return L10n.text("apple.clientstore.a_year_of_heatmap_across_your_devices_encr.366cc2bf")
        case .patron, .patronMonthly: return L10n.text("apple.clientstore.for_people_running_agents_on_everything_th.071758f2")
        case .legend, .legendMonthly: return L10n.text("apple.clientstore.the_top_plan_view_and_control_your_own_scr.d61084e5")
        }
    }

    /// The tier ladder, as the website ranks it. Not the App Store group
    /// level: those disagree on purpose, and only `planChange` may answer
    /// whether a move is charged now.
    var rank: Int {
        switch self {
        case .supporter: return 1
        case .patron, .patronMonthly: return 2
        case .legend, .legendMonthly: return 3
        }
    }

    var feats: [String] {
        switch self {
        case .supporter:
            return [
                L10n.text("apple.clientstore.everything_in_free.407e92c7"),
                L10n.text("apple.clientstore.4_devices_added_up_into_one_profile.49ff8de9"),
                L10n.text("apple.clientstore.a_year_of_history_on_your_profile_not_30_d.c88cc7eb"),
                L10n.text("apple.clientstore.end_to_end_encrypted_ssh_vault_sync_across.cff83495"),
                L10n.text("apple.clientstore.the_supporter_star_next_to_your_name.86fa5b88"),
            ]
        case .patron, .patronMonthly:
            return [
                L10n.text("apple.clientstore.everything_in_supporter.ac732c35"),
                L10n.text("apple.clientstore.remote_management_your_other_devices_from.5c8c63a3"),
                L10n.text("apple.clientstore.6_devices_added_up_into_one_profile.71834dc6"),
                L10n.text("apple.clientstore.every_day_you_have_ever_synced_with_no_win.f6cd292f"),
                L10n.text("apple.clientstore.profile_updates_every_10_minutes.c3a2c533"),
                L10n.text("apple.clientstore.the_patron_badge_next_to_your_name.628638b8"),
            ]
        case .legend, .legendMonthly:
            return [
                L10n.text("apple.clientstore.everything_in_patron.e6e965d3"),
                L10n.text("apple.clientstore.remote_screen_viewing_and_control.5b1dad2e"),
                L10n.text("apple.clientstore.direct_connection_first_end_to_end_encrypt.5b8aed3e"),
                L10n.text("apple.clientstore.10_devices_added_up_into_one_profile.9d901234"),
                L10n.text("apple.clientstore.profile_updates_every_5_minutes.eae8dc37"),
                L10n.text("apple.clientstore.the_legend_crown_next_to_your_name.26b349fa"),
                L10n.text("apple.clientstore.read_api_your_numbers_as_json_or_csv.c424c30d"),
                L10n.text("apple.clientstore.first_in_line_when_something_new_lands.93cc7a6b"),
            ]
        }
    }

    static func from(tier: String?, interval: ClientStoreInterval = .year) -> ClientStoreProduct? {
        switch (tier?.lowercased(), interval) {
        case ("supporter", _): return .supporter
        case ("patron", .month): return .patronMonthly
        case ("patron", _): return .patron
        case ("legend", .month): return .legendMonthly
        case ("legend", _): return .legend
        default: return nil
        }
    }

    static func interval(from raw: String?) -> ClientStoreInterval {
        raw == "month" ? .month : .year
    }

    static func catalog(interval: ClientStoreInterval) -> [ClientStoreProduct] {
        allCases.filter { $0.interval == interval }
    }
}

enum ClientDeal {
    static let end = Date(timeIntervalSince1970: 1_797_206_340)

    static func isLive(at now: Date = .now) -> Bool { now < end }

    static func percent(offer: Decimal, list: Decimal) -> Int? {
        guard list > 0, offer < list else { return nil }
        let off = NSDecimalNumber(decimal: (list - offer) / list).doubleValue
        return Int((off * 100).rounded())
    }
}

/// What the App Store will do when somebody moves between two plans in the
/// group. The rules are Apple's: a move up a level happens at once and refunds
/// the unused time, a move down waits for the renewal date, and a move within
/// one level depends on whether the duration changes.
enum ClientPlanChange {
    case current
    case immediate
    case atRenewal
}

/// StoreKit 2 purchases for the iOS client.
///
/// After Apple confirms a transaction, the signed JWS is posted to the
/// account host so entitlement matches the website. One live plan per
/// account. A Paddle plan is not bought again here.
@Observable
@MainActor
final class ClientStore {
    var products: [Product] = []
    var introCaptions: [String: String] = [:]
    var dealOffers: [String: Product.SubscriptionOffer] = [:]
    var isLoading = false
    var purchasingProductID: String?
    var isRestoring = false
    var errorMessage: String?
    var showPaywall = false
    var showManageSheet = false
    /// StoreKit's current product in the `tokenstat.plans` group.
    var currentProductID: String?
    var autoRenewProductID: String?
    var willAutoRenew = true
    var expirationDate: Date?
    /// Whether StoreKit has actually answered about renewal. `willAutoRenew`
    /// is false both for "renewal is off" and for "nobody has said", and the
    /// paywall must not present the second as the first.
    private(set) var renewalStatusKnown = false

    @ObservationIgnored var onAccountChange: ((Account) -> Void)?
    /// Current signed-in account, if any. A product-page tap has to attach
    /// this account's `appAccountToken` or the receipt has no owner.
    @ObservationIgnored var currentAccount: (() -> Account?)?

    private var statusGeneration = UUID()

    private func owns(_ owner: WorkReference.Scope) -> Bool {
        !Task.isCancelled && owner == WorkSessionContext.shared.scope
    }

    private var updatesTask: Task<Void, Never>?
    private var intentsTask: Task<Void, Never>?
    private var pendingIntent: PurchaseIntent?

    var isBusy: Bool { isLoading || purchasingProductID != nil || isRestoring }

    func product(for item: ClientStoreProduct) -> Product? {
        products.first { $0.id == item.rawValue }
    }

    /// Group level and duration decide this, and both come from the store, so
    /// a button here cannot promise something App Store Connect will not do.
    func planChange(from current: Product, to next: Product) -> ClientPlanChange {
        guard current.id != next.id else { return .current }
        guard let from = current.subscription, let to = next.subscription else {
            return .immediate
        }
        if to.groupLevel != from.groupLevel {
            return to.groupLevel < from.groupLevel ? .immediate : .atRenewal
        }
        return to.subscriptionPeriod == from.subscriptionPeriod ? .immediate : .atRenewal
    }

    func planChange(from current: ClientStoreProduct?, to item: ClientStoreProduct) -> ClientPlanChange {
        guard let current else { return .immediate }
        guard current != item else { return .current }
        guard let from = product(for: current), let to = product(for: item) else {
            return item.rank > current.rank && item.interval == current.interval
                ? .immediate
                : .atRenewal
        }
        return planChange(from: from, to: to)
    }

    func start() {
        guard updatesTask == nil else { return }
        updatesTask = Task { [weak self] in
            for await result in Transaction.updates {
                // Quietly: nobody asked for this one. StoreKit redelivers
                // unfinished transactions at launch, and a phone that is
                // offline or not signed in yet cannot activate them. Writing
                // the failure here put a message on the paywall that the
                // person then met later, about something they had not done.
                // The transaction stays unfinished and comes back.
                await self?.handle(result, quietly: true)
            }
        }
        // App Store Connect will not turn Streamlined Purchasing off until
        // the latest approved binary listens on `PurchaseIntent.intents`.
        intentsTask = Task { [weak self] in
            for await intent in PurchaseIntent.intents {
                await self?.handle(intent)
            }
        }
        Task { await loadProducts() }
    }

    func stop() {
        updatesTask?.cancel()
        updatesTask = nil
        intentsTask?.cancel()
        intentsTask = nil
    }

    func loadProducts() async {
        isLoading = true
        defer { isLoading = false }
        do {
            let ids = ClientStoreProduct.allCases.map(\.rawValue)
            products = try await Product.products(for: ids)
                .sorted { $0.price < $1.price }
            errorMessage = nil
            await refreshSubscriptionStatus()
            await refreshIntroCaptions()
        } catch {
            errorMessage = L10n.text("apple.clientstore.could_not_load_app_store_plans.d42d421d")
        }
    }

    func refreshIntroCaptions() async {
        var captions: [String: String] = [:]
        var deals: [String: Product.SubscriptionOffer] = [:]
        for product in products {
            guard let subscription = product.subscription,
                  let offer = subscription.introductoryOffer,
                  await subscription.isEligibleForIntroOffer else { continue }
            if ClientStoreProduct(rawValue: product.id)?.interval == .year,
               offer.paymentMode != .freeTrial, offer.periodCount == 1,
               offer.period == subscription.subscriptionPeriod, offer.price < product.price {
                deals[product.id] = offer
            }
            let span = Self.spanText(offer.period, count: offer.periodCount)
            switch offer.paymentMode {
            case .freeTrial:
                captions[product.id] = L10n.text("apple.clientstore.intro_offer", L10n.text("apple.clientpaywallview.free.f411a1fb"), span, product.displayPrice)
            case .payAsYouGo where offer.periodCount > 1:
                captions[product.id] = L10n.text("apple.clientstore.intro_offer_each", offer.displayPrice, Self.perUnitText(offer.period.unit), span, product.displayPrice)
            default:
                captions[product.id] = L10n.text("apple.clientstore.intro_offer", offer.displayPrice, span, product.displayPrice)
            }
        }
        introCaptions = captions
        dealOffers = deals
    }

    func dealOffer(for product: Product, at now: Date = .now) -> Product.SubscriptionOffer? {
        guard ClientDeal.isLive(at: now) else { return nil }
        return dealOffers[product.id]
    }

    func dealPercent(at now: Date = .now) -> Int? {
        products.compactMap { product in
            dealOffer(for: product, at: now).flatMap { ClientDeal.percent(offer: $0.price, list: product.price) }
        }.max()
    }

    func dealWanted(by account: Account) -> Bool {
        guard !account.isWebManagedPlan else { return false }
        if let current = currentProduct(from: account) { return current.interval == .month }
        return !account.isPaidTier
    }

    private static func perUnitText(_ unit: Product.SubscriptionPeriod.Unit) -> String {
        switch unit {
        case .day: L10n.text("apple.clientstore.per_day")
        case .week: L10n.text("apple.clientstore.per_week")
        case .year: L10n.text("apple.clientstore.per_year")
        default: L10n.text("apple.clientstore.per_month")
        }
    }

    private static func spanText(_ period: Product.SubscriptionPeriod, count: Int) -> String {
        let total = period.value * max(count, 1)
        var parts = DateComponents()
        let unit: NSCalendar.Unit
        switch period.unit {
        case .day: parts.day = total; unit = .day
        case .week: parts.weekOfMonth = total; unit = .weekOfMonth
        case .month: parts.month = total; unit = .month
        case .year: parts.year = total; unit = .year
        @unknown default: parts.day = total; unit = .day
        }
        let formatter = DateComponentsFormatter()
        formatter.unitsStyle = .full
        formatter.allowedUnits = [unit]
        return formatter.string(from: parts) ?? "\(total)"
    }

    /// A tap from the App Store product page. Completes now if someone is
    /// signed in, otherwise waits for `finishPendingIntent`.
    func handle(_ intent: PurchaseIntent) async {
        guard ClientStoreProduct(rawValue: intent.product.id) != nil else { return }
        pendingIntent = intent
        if let account = currentAccount?() {
            await finishPendingIntent(with: account)
        }
    }

    func finishPendingIntent(with account: Account) async {
        guard let intent = pendingIntent, purchasingProductID == nil else { return }
        var offer: Product.SubscriptionOffer?
        if #available(iOS 18.0, *) {
            offer = intent.offer
        }
        await purchase(intent.product, account: account, offer: offer)
    }

    func purchase(
        _ product: Product,
        account: Account,
        offer: Product.SubscriptionOffer? = nil
    ) async {
        guard purchasingProductID == nil, !isRestoring,
              let owner = account.pinnedWorkScope, owns(owner),
              currentAccount?()?.pinnedWorkScope == owner else { return }
        guard let raw = account.billing?.appAccountToken,
              let token = UUID(uuidString: raw) else {
            errorMessage = L10n.text("apple.clientstore.could_not_start_this_purchase_sign_out_and.48100444")
            return
        }
        purchasingProductID = product.id
        errorMessage = nil
        defer { purchasingProductID = nil }
        // The intent has been acted on the moment StoreKit is asked, whatever
        // comes back. Clearing it only on success and cancel left it standing
        // through "waiting for approval" and through a thrown purchase, and
        // every later account refresh calls `finishPendingIntent` again: a
        // child waiting on Ask to Buy would get the purchase sheet put back in
        // front of them on a loop.
        //
        // Deliberately below the guards above. A purchase that never reached
        // StoreKit because the account had no token yet is worth retrying once
        // there is one, and that is the case this does not cover.
        defer { if pendingIntent?.id == product.id { pendingIntent = nil } }
        do {
            var options: Set<Product.PurchaseOption> = [.appAccountToken(token)]
            if #available(iOS 18.0, *), let offer, offer.type == .winBack {
                options.insert(.winBackOffer(offer))
            }
            let result = try await product.purchase(options: options)
            guard owns(owner) else { return }
            switch result {
            case .success(let verification):
                try await activate(verification, owner: owner)
                guard owns(owner) else { return }
                await reportRenewal()
                await refreshIntroCaptions()
            case .userCancelled:
                break
            case .pending:
                errorMessage = L10n.text("apple.clientstore.this_purchase_is_waiting_for_approval.57a609e2")
            @unknown default:
                errorMessage = L10n.text("apple.clientstore.the_purchase_did_not_finish.e5a00501")
            }
        } catch {
            guard owns(owner) else { return }
            errorMessage = error.localizedDescription
        }
    }

    func restore() async {
        guard !isRestoring, purchasingProductID == nil,
              let owner = WorkSessionContext.shared.scope, owns(owner) else { return }
        isRestoring = true
        errorMessage = nil
        defer { isRestoring = false }
        do {
            try await AppStore.sync()
            guard owns(owner) else { return }
            var foundPurchase = false
            for await result in Transaction.currentEntitlements {
                guard owns(owner) else { return }
                foundPurchase = true
                _ = await handle(result)
            }
            guard owns(owner) else { return }
            if !foundPurchase {
                errorMessage = L10n.text("apple.clientstore.no_app_store_purchase_found_for_this_apple.e744dcad")
            }
            await reportRenewal()
        } catch {
            guard owns(owner) else { return }
            errorMessage = error.localizedDescription
        }
    }

    @discardableResult
    func handle(_ result: VerificationResult<Transaction>, quietly: Bool = false) async -> Bool {
        guard let owner = WorkSessionContext.shared.scope, owns(owner) else { return false }
        do {
            try await activate(result, owner: owner)
            return true
        } catch {
            if !quietly, owns(owner) { errorMessage = error.localizedDescription }
            return false
        }
    }

    private func activate(_ result: VerificationResult<Transaction>, owner: WorkReference.Scope) async throws {
        guard owns(owner) else { throw CancellationError() }
        let transaction = try checkVerified(result)
        let account = try await Bridge.appleActivate(signedTransaction: result.jwsRepresentation)
        guard owns(owner) else { throw CancellationError() }
        onAccountChange?(account)
        await transaction.finish()
        guard owns(owner) else { return }
        await refreshSubscriptionStatus()
    }

    /// What StoreKit will do at the next renewal. A downgrade often has no
    /// new transaction until then, so this is the only way the website sees
    /// the queued drop immediately.
    func reportRenewal() async {
        guard let owner = WorkSessionContext.shared.scope, owns(owner) else { return }
        await refreshSubscriptionStatus()
        for product in products {
            guard let statuses = try? await product.subscription?.status else { continue }
            for status in statuses {
                guard owns(owner) else { return }
                if let account = try? await Bridge.appleRenewal(
                    signedRenewalInfo: status.renewalInfo.jwsRepresentation
                ) {
                    guard owns(owner) else { return }
                    onAccountChange?(account)
                    return
                }
            }
        }
    }

    func refreshSubscriptionStatus() async {
        let request = UUID()
        statusGeneration = request
        let owner = WorkSessionContext.shared.scope
        var liveProductID: String?
        var liveAutoRenewID: String?
        var liveWillRenew = false
        var liveRenewalKnown = false
        var liveExpiration: Date?
        var foundLive = false
        for product in products {
            guard let statuses = try? await product.subscription?.status, !statuses.isEmpty else {
                continue
            }
            for status in statuses {
                switch status.state {
                case .subscribed, .inGracePeriod, .inBillingRetryPeriod:
                    foundLive = true
                    if let info = try? checkVerified(status.renewalInfo) {
                        liveAutoRenewID = info.autoRenewPreference
                        liveWillRenew = info.willAutoRenew
                        liveRenewalKnown = true
                    }
                    if let transaction = try? checkVerified(status.transaction) {
                        liveProductID = transaction.productID
                        liveExpiration = transaction.expirationDate
                    }
                default:
                    break
                }
            }
            if foundLive { break }
        }
        guard !Task.isCancelled, statusGeneration == request, owner == WorkSessionContext.shared.scope else { return }
        if foundLive {
            currentProductID = liveProductID
            autoRenewProductID = liveAutoRenewID
            willAutoRenew = liveWillRenew
            expirationDate = liveExpiration
            renewalStatusKnown = liveRenewalKnown
        } else {
            currentProductID = nil
            autoRenewProductID = nil
            willAutoRenew = false
            expirationDate = nil
            renewalStatusKnown = false
        }
    }

    func currentProduct(from account: Account) -> ClientStoreProduct? {
        // A paid tier is not an App Store product. Founder / family access and
        // a website subscription must not open Apple's manage sheet.
        guard account.isAppleBilled else { return nil }
        if let id = currentProductID {
            return ClientStoreProduct(rawValue: id)
        }
        return ClientStoreProduct.from(
            tier: account.tier,
            interval: ClientStoreProduct.interval(from: account.billing?.interval)
        )
    }

    func queuedProduct() -> ClientStoreProduct? {
        guard let id = autoRenewProductID, id != currentProductID else { return nil }
        return ClientStoreProduct(rawValue: id)
    }

    private func checkVerified<T>(_ result: VerificationResult<T>) throws -> T {
        switch result {
        case .verified(let value):
            return value
        case .unverified(_, let error):
            throw error
        }
    }
}

#endif
