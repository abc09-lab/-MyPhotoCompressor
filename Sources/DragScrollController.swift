import SwiftUI
import Combine

class DragScrollController: ObservableObject {
    @Published var autoScrollDirection: Int = 0
    var lastDragLocation: CGPoint?
    var dragStartID: String?
    var dragIsSelecting: Bool = true
    var dragInitialSelected: Set<String> = []
    private var timer: Timer?

    func handleDrag(val: DragGesture.Value, frames: [String: CGRect], items: [MediaItem], selectedIDs: inout Set<String>, gridHeight: CGFloat, proxy: ScrollViewProxy) {
        if dragStartID == nil {
            if let hit = frames.first(where: { $0.value.contains(val.startLocation) })?.key {
                dragStartID = hit
                dragIsSelecting = !selectedIDs.contains(hit)
                dragInitialSelected = selectedIDs
            }
        }
        lastDragLocation = val.location
        if val.location.y < 70 { autoScrollDirection = -1 }
        else if val.location.y > gridHeight - 70 { autoScrollDirection = 1 }
        else { autoScrollDirection = 0 }

        updateSelection(at: val.location, frames: frames, items: items, selectedIDs: &selectedIDs)
    }

    func updateSelection(at point: CGPoint, frames: [String: CGRect], items: [MediaItem], selectedIDs: inout Set<String>) {
        guard let startID = dragStartID,
              let startIdx = items.firstIndex(where: { $0.id == startID }),
              let curID = frames.first(where: { $0.value.contains(point) })?.key,
              let curIdx = items.firstIndex(where: { $0.id == curID }) else { return }

        var nextSet = dragInitialSelected
        for idx in min(startIdx, curIdx)...max(startIdx, curIdx) {
            let id = items[idx].id
            if dragIsSelecting { nextSet.insert(id) } else { nextSet.remove(id) }
        }
        selectedIDs = nextSet
    }

    func startTimer(onTick: @escaping (Int) -> Void) {
        stopTimer()
        timer = Timer.scheduledTimer(withTimeInterval: 0.12, repeats: true) { [weak self] _ in
            guard let self = self, self.autoScrollDirection != 0 else { return }
            onTick(self.autoScrollDirection)
        }
    }

    func stopTimer() {
        timer?.invalidate(); timer = nil
        autoScrollDirection = 0; dragStartID = nil; lastDragLocation = nil
    }
}
