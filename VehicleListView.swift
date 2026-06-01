import SwiftUI

struct VehicleListView: View {
    @Bindable var viewModel: TrashcarDashboardViewModel

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                FilterBarView(viewModel: viewModel)
                    .padding(.horizontal)
                    .padding(.top)

                Picker("排序", selection: $viewModel.sortOption) {
                    ForEach(VehicleSortOption.allCases) { option in
                        Text(option.rawValue).tag(option)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)

                HStack {
                    Text("符合條件")
                        .foregroundStyle(.secondary)
                    Spacer()
                    AnimatedNumberText(value: viewModel.filteredCount, font: .headline.bold(), suffix: " 台")
                }
                .padding(.horizontal)

                List(viewModel.filteredVehicles) { vehicle in
                    Button {
                        viewModel.selectVehicle(vehicle)
                    } label: {
                        VehicleRowView(vehicle: vehicle)
                    }
                    .buttonStyle(.plain)
                    .listRowBackground(
                        viewModel.selectedVehicle?.id == vehicle.id ? Color.teal.opacity(0.12) : Color.clear
                    )
                }
                .listStyle(.plain)
            }
            .navigationTitle("車輛列表")
            .toolbar {
                Button {
                    viewModel.resetFilters()
                } label: {
                    Image(systemName: "arrow.counterclockwise")
                }
            }
        }
    }
}
