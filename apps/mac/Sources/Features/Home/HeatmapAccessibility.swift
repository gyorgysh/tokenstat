// SPDX-License-Identifier: LicenseRef-tokenstat-source-available

#if os(macOS)
import AppKit
import SwiftUI
/// Native virtual elements keep calendar navigation available without adding a
/// SwiftUI Button subtree for every day to each window layout pass.
struct HeatmapAccessibilityView: NSViewRepresentable {
    var rows: [[HeatCell?]]
    var cell: CGFloat
    var gap: CGFloat
    var onSelect: ((HeatCell) -> Void)?

    func makeNSView(context: Context) -> HeatmapAccessibilityHost { HeatmapAccessibilityHost() }
    func updateNSView(_ view: HeatmapAccessibilityHost, context: Context) {
        view.cell = cell
        view.gap = gap
        view.onSelect = onSelect
        view.update(rows: rows)
    }
}

final class HeatmapAccessibilityHost: NSView {
    var cell: CGFloat = 0
    var gap: CGFloat = 0
    var onSelect: ((HeatCell) -> Void)?
    private var rows: [[HeatCell?]] = []
    private var days: [HeatmapAccessibilityDay]?
    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override func isAccessibilityElement() -> Bool { true }
    override func accessibilityRole() -> NSAccessibility.Role? { .group }
    override func accessibilityLabel() -> String? { L10n.text("apple.heatmapaccessibility.daily_activity.561d7c9e") }
    override func accessibilityChildren() -> [Any]? {
        if let days { return days }
        let children = rows.enumerated().flatMap { row, cells in
            cells.enumerated().compactMap { column, day -> HeatmapAccessibilityDay? in
                guard let day, !day.isLocked else { return nil }
                return HeatmapAccessibilityDay(day: day, row: row, column: column, owner: self)
            }
        }
        days = children
        return children
    }

    func update(rows: [[HeatCell?]]) {
        guard self.rows != rows else { return }
        self.rows = rows
        days = nil
        NSAccessibility.post(element: self, notification: .layoutChanged)
    }
}

final class HeatmapAccessibilityDay: NSAccessibilityElement, NSAccessibilityButton {
    let day: HeatCell
    let row: Int
    let column: Int
    weak var owner: HeatmapAccessibilityHost?
    private lazy var dayLabel = L10n.text("apple.heatmapaccessibility.0_1_at_api_list_price.1a0524d3", "\(day.date)", "\(formatSpend(day.value))")
    init(day: HeatCell, row: Int, column: Int, owner: HeatmapAccessibilityHost) {
        self.day = day; self.row = row; self.column = column; self.owner = owner
        super.init()
        setAccessibilityRole(.button)
        setAccessibilityEnabled(true)
        setAccessibilityHelp(L10n.text("apple.heatmapaccessibility.pins_this_day_in_the_inspector.f1c6b2a5"))
    }
    override func accessibilityParent() -> Any? { owner }
    override func accessibilityIdentifier() -> String { "activity-day-" + day.date }
    override func accessibilityLabel() -> String? { dayLabel }
    override func isAccessibilityElement() -> Bool { true }
    override func isAccessibilityEnabled() -> Bool { owner?.onSelect != nil }
    override func accessibilityFrame() -> NSRect {
        guard let owner, let window = owner.window else { return .zero }
        let cell = CGRect(x: CGFloat(column) * (owner.cell + owner.gap),
                          y: CGFloat(row) * (owner.cell + owner.gap), width: owner.cell, height: owner.cell)
        return window.convertToScreen(owner.convert(cell, to: nil))
    }
    override func accessibilityPerformPress() -> Bool {
        guard let action = owner?.onSelect else { return false }
        action(day)
        return true
    }
}
#endif
