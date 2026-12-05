// SPDX-License-Identifier: LicenseRef-tokenstat-source-available
// Compile with HeatmapAccessibility.swift.
import AppKit

struct HeatCell: Hashable {
    var date: String
    var value: UInt64
    var locked = false
    var isLocked: Bool { locked }
}
nonisolated(unsafe) private var labelsFormatted = 0

func formatSpend(_ value: UInt64) -> String {
    labelsFormatted += 1
    return "$\(value)"
}

@main struct HeatmapAccessibilityTests {
    @MainActor static func main() {
        let day = HeatCell(date: "2026-01-01", value: 3)
        let locked = HeatCell(date: "2025-01-01", value: 1, locked: true)
        let host = HeatmapAccessibilityHost()
        var selected: HeatCell?
        host.onSelect = { selected = $0 }
        host.update(rows: [[day, nil, locked]])
        precondition(labelsFormatted == 0, "Updating the grid must not format day labels")
        let children = host.accessibilityChildren() ?? []
        precondition(labelsFormatted == 0, "Enumerating children must not format day labels")
        assert(children.count == 1, "Blank and locked days do not expose actions")
        let button = children[0] as! HeatmapAccessibilityDay
        let labelKey = "apple.heatmapaccessibility.0_1_at_api_list_price.1a0524d3"
        let firstLabel = L10n.text(labelKey, "2026-01-01", "$3")
        precondition(button.accessibilityLabel() == firstLabel)
        precondition(button.accessibilityLabel() == firstLabel)
        precondition(labelsFormatted == 1, "Reading a day label must format it only once")
        assert(button.isAccessibilityEnabled())
        assert(button.isAccessibilitySelectorAllowed(#selector(NSAccessibilityProtocol.accessibilityPerformPress)))
        assert(button.accessibilityPerformPress() && selected == day)
        host.update(rows: [[day, nil, locked]])
        assert((host.accessibilityChildren()?.first as AnyObject?) === button, "A geometry-only update must reuse day elements")
        selected = nil
        host.onSelect = { selected = HeatCell(date: "updated action", value: $0.value) }
        assert(button.accessibilityPerformPress() && selected?.date == "updated action", "Reused elements must use the latest action")
        host.onSelect = nil
        assert(!button.isAccessibilityEnabled() && !button.accessibilityPerformPress())
        host.update(rows: [[nil], [HeatCell(date: day.date, value: 5)]])
        let updated = host.accessibilityChildren()?.first as! HeatmapAccessibilityDay
        precondition(updated !== button && updated.row == 1 && updated.column == 0)
        precondition(labelsFormatted == 1, "Updating a day must clear the label without formatting it")
        precondition(updated.accessibilityLabel() == L10n.text(labelKey, "2026-01-01", "$5"))
        precondition(labelsFormatted == 2)
        weak var released: HeatmapAccessibilityHost?
        var retainedChild: HeatmapAccessibilityDay?
        autoreleasepool {
            let temporary = HeatmapAccessibilityHost()
            temporary.update(rows: [[day]])
            retainedChild = temporary.accessibilityChildren()?.first as? HeatmapAccessibilityDay
            released = temporary
        }
        assert(released == nil && retainedChild?.owner == nil, "Virtual children must not retain their view")
        print("Heatmap accessibility actions, stable elements, lazy labels, locked days and lifetime passed")
    }
}
