import SwiftUI
import Combine

class DragScrollController: ObservableObject {
    @Published var autoScrollDirection: Int = 0
    var lastDragLocation: CGPoint?
    var dragStartID: String?
    var dragIsSelecting: Bool = true
    var dragInitialSelected: Set<String> = []
    
    /// 取代舊Timer，使用協程Task，可取消防止洩漏
    private var autoScrollTask: Task<Void, Never>?
    
    func handleDrag(val: DragGesture.Value,
                    frames: [String: CGRect],
                    items: [MediaItem],
                    selectedIDs: inout Set<String>,
                    gridHeight: CGFloat,
                    proxy: ScrollViewProxy) {
        if dragStartID == nil {
            if let hit = frames.first(where: { $0.value.contains(val.startLocation) })?.key {
                dragStartID = hit
                dragIsSelecting = !selectedIDs.contains(hit)
                dragInitialSelected = selectedIDs
            }
        }
        lastDragLocation = val.location
        
        if val.location.y < 70 {
            autoScrollDirection = -1
        } else if val.location.y > gridHeight - 70 {
            autoScrollDirection = 1
        } else {
            autoScrollDirection = 0
        }
        
        updateSelection(at: val.location, frames: frames, items: items, selectedIDs: &selectedIDs)
    }
    
    func updateSelection(at point: CGPoint,
                         frames: [String: CGRect],
                         items: [MediaItem],
                         selectedIDs: inout Set<String>) {
        guard let startID = dragStartID,
              let startIdx = items.firstIndex(where: { $0.id == startID }),
              let curID = frames.first(where: { $0.value.contains(point) })?.key,
              let curIdx = items.firstIndex(where: { $0.id == curID }) else { return }
        
        var nextSet = dragInitialSelected
        for idx in min(startIdx, curIdx)...max(startIdx, curIdx) {
            let id = items[idx].id
            if dragIsSelecting {
                nextSet.insert(id)
            } else {
                nextSet.remove(id)
            }
        }
        selectedIDs = nextSet
    }
    
    /// 改用協程Task.sleep，取代Timer.scheduledTimer
    func startTimer(onTick: @escaping (Int) -> Void) {
        stopTimer()
        
        autoScrollTask = Task { [weak self] in
            guard let self = self else { return }
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 120_000_000) // 0.12s 週期，等同舊timer間隔
                guard !Task.isCancelled else { break }
                await MainActor.run {
                    guard self.autoScrollDirection != 0 else { return }
                    onTick(self.autoScrollDirection)
                }
            }
        }
    }
    
    /// 停止：取消協程Task，重置狀態，徹底釋放
    func stopTimer() {
        autoScrollTask?.cancel()
        autoScrollTask = nil
        
        autoScrollDirection = 0
        dragStartID = nil
        lastDragLocation = nil
    }
    
    deinit {
        /// 物件銷毀時保證Task被cancel，防止頁面關閉還在跑
        autoScrollTask?.cancel()
    }
}