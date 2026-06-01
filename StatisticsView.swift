import Charts
import SwiftUI

struct StatisticsView: View {
    var viewModel: TrashcarDashboardViewModel

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                        StatCard(title: "目前回報車輛", value: viewModel.totalVehicleCount, systemImage: "truck.box.fill", tint: .teal)
                        StatCard(title: "涵蓋行政區", value: viewModel.districtCount, systemImage: "building.2.fill", tint: .indigo)
                        StatCard(title: "清運路線數", value: viewModel.routeCount, systemImage: "point.topleft.down.curvedto.point.bottomright.up", tint: .orange)
                        StatCard(title: "可定位車輛", value: viewModel.mappableVehicleCount, systemImage: "location.fill", tint: .green)
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("回報時間")
                            .font(.headline)
                        LabeledContent("最新回報", value: viewModel.latestReportText)
                        LabeledContent("最早回報", value: viewModel.earliestReportText)
                    }
                    .padding(14)
                    .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 8))

                    FreshnessChartView(buckets: viewModel.freshnessBuckets)
                    ReportTimelineChartView(buckets: viewModel.reportTimeBuckets)
                    DistrictDistributionChartView(summaries: viewModel.districtSummaries)
                }
                .padding()
            }
            .navigationTitle("統計")
        }
    }
}

private struct FreshnessChartView: View {
    let buckets: [FreshnessBucket]

    @State private var animationProgress = 0.0

    var body: some View {
        ChartSection(title: "資料新鮮度分布") {
            Chart(buckets) { bucket in
                BarMark(
                    x: .value("區間", bucket.title),
                    y: .value("車輛數", Double(bucket.count) * animationProgress)
                )
                .foregroundStyle(bucket.level.chartColor)
                .annotation(position: .top) {
                    Text("\(bucket.count)")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
            }
            .chartYAxis {
                AxisMarks(position: .leading)
            }
            .chartYScale(domain: 0...maxBucketCount)
            .frame(height: 220)
            .onAppear(perform: animateIn)
            .onChange(of: buckets) { _, _ in
                animateIn()
            }
        }
    }

    private var maxBucketCount: Double {
        Double(max((buckets.map(\.count).max() ?? 1) + 2, 2))
    }

    private func animateIn() {
        animationProgress = 0
        withAnimation(.easeOut(duration: 0.9)) {
            animationProgress = 1
        }
    }
}

private struct ReportTimelineChartView: View {
    let buckets: [ReportTimeBucket]

    @State private var animationProgress = 0.0

    var body: some View {
        ChartSection(title: "回報時間軸分布") {
            Chart(buckets) { bucket in
                BarMark(
                    x: .value("時間", bucket.start),
                    y: .value("車輛數", Double(bucket.count) * animationProgress)
                )
                .foregroundStyle(.teal.gradient)
            }
            .chartXAxis {
                AxisMarks(values: .automatic(desiredCount: 5)) {
                    AxisGridLine()
                    AxisTick()
                    AxisValueLabel(format: .dateTime.hour().minute())
                }
            }
            .chartYAxis {
                AxisMarks(position: .leading)
            }
            .chartYScale(domain: 0...maxBucketCount)
            .frame(height: 220)
            .onAppear(perform: animateIn)
            .onChange(of: buckets) { _, _ in
                animateIn()
            }
        }
    }

    private var maxBucketCount: Double {
        Double(max((buckets.map(\.count).max() ?? 1) + 2, 2))
    }

    private func animateIn() {
        animationProgress = 0
        withAnimation(.easeOut(duration: 0.9)) {
            animationProgress = 1
        }
    }
}

private struct DistrictDistributionChartView: View {
    let summaries: [DistrictSummary]

    @State private var animationProgress = 0.0

    var body: some View {
        ChartSection(title: "行政區車輛分布") {
            Chart(summaries) { summary in
                BarMark(
                    x: .value("車輛數", Double(summary.count) * animationProgress),
                    y: .value("行政區", summary.cityName)
                )
                .foregroundStyle(.indigo.gradient)
                .annotation(position: .trailing) {
                    Text("\(summary.count)")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
            }
            .chartXAxis {
                AxisMarks(position: .bottom)
            }
            .chartYAxis {
                AxisMarks(position: .leading)
            }
            .chartXScale(domain: 0...maxDistrictCount)
            .frame(height: max(280, CGFloat(summaries.count) * 28))
            .onAppear(perform: animateIn)
            .onChange(of: summaries) { _, _ in
                animateIn()
            }
        }
    }

    private var maxDistrictCount: Double {
        Double(max((summaries.map(\.count).max() ?? 1) + 4, 4))
    }

    private func animateIn() {
        animationProgress = 0
        withAnimation(.easeOut(duration: 0.95)) {
            animationProgress = 1
        }
    }
}

private struct ChartSection<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.headline)
            content
        }
        .padding(14)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 8))
    }
}

private extension FreshnessLevel {
    var chartColor: Color {
        switch self {
        case .current:
            return .green
        case .watch:
            return .teal
        case .stale:
            return .orange
        case .old:
            return .red
        }
    }
}
