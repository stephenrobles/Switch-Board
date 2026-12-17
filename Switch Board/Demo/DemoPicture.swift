import SwiftUI

/// What the demo's cameras "see", drawn so that switching has something to show.
struct DemoPicture: View {
    let source: Int

    @ViewBuilder var body: some View {
        switch source {
        case 1: scene("person.fill", [Color(red: 0.98, green: 0.62, blue: 0.35), Color(red: 0.62, green: 0.22, blue: 0.33)], height: 0.82, alignment: .bottom)
        case 2: scene("person.fill", [Color(red: 0.36, green: 0.75, blue: 0.78), Color(red: 0.12, green: 0.27, blue: 0.5)], height: 0.82, alignment: .bottom)
        case 3: scene("keyboard.fill", [Color(red: 0.62, green: 0.5, blue: 0.4), Color(red: 0.3, green: 0.22, blue: 0.18)], height: 0.5, alignment: .center)
        case 4: scene("chart.bar.xaxis", [Color(red: 0.42, green: 0.4, blue: 0.86), Color(red: 0.2, green: 0.17, blue: 0.5)], height: 0.55, alignment: .center)
        case 1000: bars
        case 2001: Color.blue
        case 3010, 3011: scene("textformat", [Color(white: 0.28), Color(white: 0.16)], height: 0.4, alignment: .center)
        default: Color.black
        }
    }

    private func scene(_ symbol: String, _ colors: [Color], height: CGFloat, alignment: Alignment) -> some View {
        GeometryReader { geometry in
            LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
                .overlay(alignment: alignment) {
                    Image(systemName: symbol)
                        .resizable()
                        .scaledToFit()
                        .foregroundStyle(.white.opacity(0.9))
                        .frame(height: geometry.size.height * height)
                }
        }
    }

    private var bars: some View {
        HStack(spacing: 0) {
            ForEach([Color(white: 0.75), .yellow, .cyan, .green, Color(red: 1, green: 0, blue: 1), .red, .blue], id: \.self) { $0 }
        }
    }
}

/// The demo's program output: mixes during transitions, and shows the picture in picture and fade to black.
struct DemoProgram: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let state = model.state
        let transition = state.transition
        let progress = Double(transition.position) / 10000
        GeometryReader { geometry in
            ZStack {
                DemoPicture(source: state.program)
                if transition.isRunning, transition.selection & 1 != 0 { DemoPicture(source: state.preview).opacity(progress) }
                if let key = state.keyers.first, key.isOnAir || (transition.isRunning && transition.selection & 2 != 0) {
                    DemoPicture(source: key.fill)
                        .frame(width: geometry.size.width * CGFloat(key.sizeX) / 1000, height: geometry.size.height * CGFloat(key.sizeY) / 1000)
                        .offset(x: geometry.size.width * CGFloat(key.positionX) / 32000, y: -geometry.size.height * CGFloat(key.positionY) / 18000)
                        .opacity(transition.isRunning && transition.selection & 2 != 0 ? (key.isOnAir ? 1 - progress : progress) : 1)
                }
                if state.downstreamKeyers.first?.isOnAir == true { lowerThird(geometry.size) }
                Color.black.opacity(state.fadeToBlack.isBlack ? 1 : 0)
                    .animation(.linear(duration: 0.2), value: state.fadeToBlack.isBlack)
            }
        }
        .clipped()
    }

    private func lowerThird(_ size: CGSize) -> some View {
        Text("Live from the demo")
            .font(.system(size: size.height * 0.07, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, size.height * 0.05)
            .padding(.vertical, size.height * 0.025)
            .background(Color.blue)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
            .padding(.leading, size.width * 0.06)
            .padding(.bottom, size.height * 0.18)
    }
}
