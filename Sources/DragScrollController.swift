import SwiftUI
import Combine

class DragScrollController: ObservableObject {
    @Published var autoScrollDirection: Int = 0 // -1: 向上捲, 1: 向下捲, 0: 停止
    var lastDragLocation: CGPoint?
    var dragStartID: String?
    var dragIsSelecting: Bool = true
    var dragInitialSelected: Set<String> = []
    private var timer: Timer?

    func startTimer(onTick: @escaping (Int) -> Void) {
        stopTimer()
        timer = Timer.scheduledTimer(withTimeInterval: 0.12, repeats: true) { [weak self] _ in
            guard let self = self, self.autoScrollDirection != 0 else { return }
            onTick(self.autoScrollDirection)
        }
    }

    func stopTimer() {
        timer?.invalidate()
        timer = nil
        autoScrollDirection = 0
        dragStartID = nil
        lastDragLocation = nil
    }
}
