import SwiftUI
import UIKit

/// 한 손가락 끌기와 두 손가락 확대를 끊김 없이 함께 받는다.
/// 손가락 수가 도중에 바뀌어도 처음부터 움직인 총량을 넘기므로 그림이 튀지 않는다.
struct TouchPad: UIViewRepresentable {
    struct Move { var x = 0.0, y = 0.0, scale = 1.0, pinched = false }

    /// 확대하는 동안 끌기를 함께 받을지
    let movesWhilePinching: Bool
    let onStart: (CGPoint) -> Void
    let onMove: (Move) -> Void
    let onEnd: () -> Void
    let onTap: () -> Void

    func makeUIView(context: Context) -> UIView {
        let v = UIView(), c = context.coordinator
        v.backgroundColor = .clear
        v.isMultipleTouchEnabled = true
        let pan = UIPanGestureRecognizer(target: c, action: #selector(Coordinator.pan))
        let pinch = UIPinchGestureRecognizer(target: c, action: #selector(Coordinator.pinch))
        let tap = UITapGestureRecognizer(target: c, action: #selector(Coordinator.tap))
        for g in [pan, pinch, tap] { g.delegate = c; v.addGestureRecognizer(g) }
        return v
    }
    func updateUIView(_ v: UIView, context: Context) { context.coordinator.pad = self }
    func makeCoordinator() -> Coordinator { Coordinator(self) }

    @MainActor final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var pad: TouchPad
        private var active: Set<ObjectIdentifier> = []
        private var pinching = false
        private var move = Move()

        init(_ pad: TouchPad) { self.pad = pad }

        func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { g.view === other.view }

        private func begin(_ g: UIGestureRecognizer, at p: CGPoint) {
            if active.isEmpty { move = Move(); pad.onStart(p) }
            active.insert(ObjectIdentifier(g))
        }
        private func finish(_ g: UIGestureRecognizer) {
            guard active.remove(ObjectIdentifier(g)) != nil else { return }
            if active.isEmpty { pad.onEnd() }
        }

        @objc func pan(_ g: UIPanGestureRecognizer) {
            let t = g.translation(in: g.view)
            g.setTranslation(.zero, in: g.view)
            switch g.state {
            case .began:
                let p = g.location(in: g.view)
                begin(g, at: CGPoint(x: p.x - t.x, y: p.y - t.y))
            case .changed:
                if pinching && !pad.movesWhilePinching { return }
                move.x += t.x
                move.y += t.y
                pad.onMove(move)
            default: finish(g)
            }
        }

        @objc func pinch(_ g: UIPinchGestureRecognizer) {
            switch g.state {
            case .began:
                begin(g, at: g.location(in: g.view))
                pinching = true
                move.pinched = true
            case .changed:
                move.scale *= g.scale
                g.scale = 1
                pad.onMove(move)
            default:
                pinching = false
                finish(g)
            }
        }

        @objc func tap(_ g: UITapGestureRecognizer) { pad.onTap() }
    }
}
