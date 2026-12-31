import SwiftUI
import AppKit

struct Backdrop:NSViewRepresentable {
    let material:NSVisualEffectView.Material
    func makeNSView(context:Context)->NSVisualEffectView {
        let effect=NSVisualEffectView()
        effect.material=material
        effect.blendingMode = .behindWindow
        effect.state = .followsWindowActiveState
        return effect
    }
    func updateNSView(_ v:NSVisualEffectView,context:Context){v.material=material}
}

extension View {
    @ViewBuilder func chrome(radius:CGFloat=16)->some View {
        if #available(macOS 26.0,*) {
            self.glassEffect(.regular,in:RoundedRectangle(cornerRadius:radius,style:.continuous))
        } else {
            self.background(.regularMaterial,in:RoundedRectangle(cornerRadius:radius,style:.continuous))
        }
    }
    func archiveBackground()->some View {
        self.background {Paper().ignoresSafeArea()}
    }
}
