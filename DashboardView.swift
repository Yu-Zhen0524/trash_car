import SwiftUI

struct DashboardView: View {
    var viewModel: TrashcarDashboardViewModel

    private let columns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12)
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("新北市垃圾車定位")
                            .font(.largeTitle.bold())
                        Text("最新回報：\(viewModel.latestReportText)")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }

                    DataStatusView(viewModel: viewModel)

                    LazyVGrid(columns: columns, spacing: 12) {
                        StatCard(title: "目前回報車輛", value: viewModel.totalVehicleCount, systemImage: "truck.box.fill", tint: .teal)
                        StatCard(title: "涵蓋行政區", value: viewModel.districtCount, systemImage: "building.2.fill", tint: .indigo)
                        StatCard(title: "清運路線數", value: viewModel.routeCount, systemImage: "point.topleft.down.curvedto.point.bottomright.up", tint: .orange)
                        StatCard(title: "可顯示於地圖", value: viewModel.mappableVehicleCount, systemImage: "map.fill", tint: .green)
                    }

                    FilterBarView(viewModel: viewModel)

                    TrashcarMapView(viewModel: viewModel, showsHeader: false)
                        .frame(height: 320)
                        .clipShape(RoundedRectangle(cornerRadius: 8))

                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("目前篩選")
                                .font(.headline)
                            Spacer()
                            AnimatedNumberText(value: viewModel.filteredCount, font: .headline.bold(), suffix: " 台")
                        }

                        ForEach(viewModel.filteredVehicles.prefix(5)) { vehicle in
                            Button {
                                viewModel.selectVehicle(vehicle)
                            } label: {
                                VehicleRowView(vehicle: vehicle)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            Divider()
                        }
                    }
                }
                .padding()
            }
            .navigationTitle("總覽")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}
