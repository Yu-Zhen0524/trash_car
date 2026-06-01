import SwiftUI

struct AnimatedNumberText: View {
    let value: Int
    var font: Font = .title.bold()
    var suffix: String = ""

    @State private var displayedValue = 0

    var body: some View {
        Text("\(displayedValue)\(suffix)")
            .font(font)
            .contentTransition(.numericText(value: Double(displayedValue)))
            .onAppear {
                animate(to: value)
            }
            .onChange(of: value) { _, newValue in
                animate(to: newValue)
            }
    }

    private func animate(to newValue: Int) {
        displayedValue = 0
        withAnimation(.easeOut(duration: 0.9)) {
            displayedValue = newValue
        }
    }
}

struct StatCard: View {
    let title: String
    let value: Int
    let systemImage: String
    let tint: Color
    var suffix: String = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: systemImage)
                    .font(.headline)
                    .foregroundStyle(tint)
                Spacer()
            }

            AnimatedNumberText(value: value, font: .title2.bold(), suffix: suffix)
                .foregroundStyle(.primary)

            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 8))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(tint.opacity(0.25), lineWidth: 1)
        )
    }
}
