import SwiftUI

@MainActor
final class OverlayModel: ObservableObject {
    @Published var hintVisible = true
    @Published var progress = 0.0
    @Published var message: String?
    @Published var showsButton = false
    @Published var releasing = false
    var onButton: (Bool) -> Void = { _ in }
}

struct OverlayView: View {
    @ObservedObject var model: OverlayModel
    @State private var pressing = false

    var body: some View {
        ZStack {
            Color.black
            VStack(spacing: 24) {
                if model.releasing {
                    Text("Unlocked. Release the keys.").font(.title2)
                } else {
                    if model.progress > 0 {
                        Circle().trim(from: 0, to: model.progress)
                            .stroke(.white, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                            .frame(width: 72, height: 72)
                    }
                    if let message = model.message { Text(message).font(.title) }
                    if model.hintVisible {
                        VStack(spacing: 8) {
                            Text("Hold ⌘Q for 2 seconds to unlock").font(.title2)
                            Text("or hold both ⌘ keys").foregroundStyle(.secondary)
                        }
                        if model.showsButton {
                            Text("Hold to unlock")
                                .padding(.horizontal, 24).padding(.vertical, 12)
                                .background(.white.opacity(pressing ? 0.35 : 0.15), in: Capsule())
                                .gesture(DragGesture(minimumDistance: 0)
                                    .onChanged { _ in if !pressing { pressing = true; model.onButton(true) } }
                                    .onEnded { _ in pressing = false; model.onButton(false) })
                        }
                    }
                }
            }
            .foregroundStyle(.white)
        }
        .ignoresSafeArea()
        .environment(\.colorScheme, .dark)
    }
}

final class ShieldWindow: NSWindow {
    init(screen: NSScreen, model: OverlayModel) {
        super.init(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
        level = NSWindow.Level(rawValue: Int(CGShieldingWindowLevel()))
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        backgroundColor = .black
        isOpaque = true
        hasShadow = false
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        animationBehavior = .none
        contentView = NSHostingView(rootView: OverlayView(model: model))
        setFrame(screen.frame, display: true)
    }
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
    // Allow covering the menu bar and notch.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}
