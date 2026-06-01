import SwiftUI

struct DataStatusView: View {
    var viewModel: TrashcarDashboardViewModel
    var compact = false

    var body: some View {
        HStack(spacing: 12) {
            CountdownRingView(
                progress: viewModel.countdownProgress,
                text: viewModel.countdownText,
                isLoading: viewModel.isRefreshingData,
                tint: tint
            )

            VStack(alignment: .leading, spacing: 4) {
                Label(viewModel.refreshState.title, systemImage: viewModel.refreshState.systemImage)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(tint)

                Text(detailText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(compact ? 1 : 2)
            }

            Spacer(minLength: 8)

            Button {
                viewModel.refreshVehiclesManually()
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.headline)
                    .frame(width: 34, height: 34)
                    .background(tint.opacity(0.14), in: Circle())
            }
            .buttonStyle(.plain)
            .disabled(viewModel.isRefreshingData)
            .rotationEffect(.degrees(viewModel.isRefreshingData ? 360 : 0))
            .animation(
                viewModel.isRefreshingData ? .linear(duration: 0.9).repeatForever(autoreverses: false) : .default,
                value: viewModel.isRefreshingData
            )
        }
        .padding(12)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 8))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(tint.opacity(0.22), lineWidth: 1)
        )
        .animation(.snappy, value: viewModel.refreshState)
        .animation(.snappy, value: viewModel.countdownRemainingSeconds)
    }

    private var detailText: String {
        let reportText = "最新回報：\(viewModel.latestReportText)"
        if compact {
            return "\(viewModel.dataStatusMessage) · \(reportText)"
        }
        return "\(viewModel.dataStatusMessage)\n\(reportText)"
    }

    private var tint: Color {
        switch viewModel.refreshState {
        case .loading:
            return .teal
        case .live, .unchanged:
            return .green
        case .cacheFallback:
            return .orange
        case .offline, .invalidData:
            return .red
        }
    }
}

private struct CountdownRingView: View {
    let progress: Double
    let text: String
    let isLoading: Bool
    let tint: Color

    var body: some View {
        ZStack {
            Circle()
                .stroke(tint.opacity(0.18), lineWidth: 5)
            Circle()
                .trim(from: 0, to: isLoading ? 0.72 : progress)
                .stroke(tint, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .rotationEffect(.degrees(isLoading ? 360 : 0))
                .animation(
                    isLoading ? .linear(duration: 1).repeatForever(autoreverses: false) : .easeInOut(duration: 0.25),
                    value: isLoading
                )

            Text(text)
                .font(.caption2.weight(.bold))
                .foregroundStyle(tint)
                .minimumScaleFactor(0.62)
                .lineLimit(1)
                .padding(5)
        }
        .frame(width: 46, height: 46)
        .accessibilityLabel(isLoading ? "更新中" : "下次更新倒數 \(text) 秒")
    }
}
