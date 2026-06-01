import MapKit
import SwiftUI

struct TrashcarMapView: View {
    @Bindable var viewModel: TrashcarDashboardViewModel
    var showsHeader = true

    var body: some View {
        VStack(spacing: 12) {
            if showsHeader {
                VStack(spacing: 12) {
                    DataStatusView(viewModel: viewModel, compact: true)
                    FilterBarView(viewModel: viewModel)
                }
                .padding(.horizontal)
                .padding(.top)
            }

            ZStack(alignment: .bottom) {
                Map(position: $viewModel.mapPosition) {
                    ForEach(viewModel.filteredVehicles.filter(\.isMappable)) { vehicle in
                        Annotation(vehicle.car, coordinate: vehicle.coordinate, anchor: .bottom) {
                            Button {
                                viewModel.selectVehicle(vehicle)
                            } label: {
                                Image(systemName: "truck.box.fill")
                                    .font(.callout.bold())
                                    .foregroundStyle(.white)
                                    .padding(8)
                                    .background(
                                        viewModel.selectedVehicle?.id == vehicle.id ? Color.orange : Color.teal,
                                        in: Circle()
                                    )
                                    .shadow(radius: 3, y: 2)
                            }
                            .buttonStyle(.plain)
                            .scaleEffect(viewModel.selectedVehicle?.id == vehicle.id ? 1.22 : 1)
                            .animation(.spring(response: 0.3, dampingFraction: 0.7), value: viewModel.selectedVehicle?.id)
                        }
                    }
                }
                .mapControls {
                    MapCompass()
                    MapScaleView()
                    MapPitchToggle()
                }

                VStack(spacing: 10) {
                    HStack {
                        Spacer()
                        Button {
                            viewModel.resetMap()
                        } label: {
                            Label("重設視野", systemImage: "scope")
                                .labelStyle(.iconOnly)
                                .font(.headline)
                                .padding(10)
                                .background(.regularMaterial, in: Circle())
                        }
                        .buttonStyle(.plain)
                        .padding(.trailing, 12)
                    }

                    Spacer()

                    if let selectedVehicle = viewModel.selectedVehicle {
                        VehicleDetailView(vehicle: selectedVehicle)
                            .padding(12)
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
            }
        }
        .animation(.snappy, value: viewModel.filteredCount)
    }
}
