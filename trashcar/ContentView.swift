import SwiftUI

struct ContentView: View {
    @Environment(\.scenePhase) private var scenePhase
    @State private var viewModel = TrashcarDashboardViewModel()

    var body: some View {
        TabView {
            DashboardView(viewModel: viewModel)
                .tabItem {
                    Label("總覽", systemImage: "speedometer")
                }

            NearbyRouteSearchView(viewModel: viewModel)
                .tabItem {
                    Label("附近", systemImage: "location.magnifyingglass")
                }

            TrashcarMapView(viewModel: viewModel)
                .tabItem {
                    Label("地圖", systemImage: "map")
                }

            VehicleListView(viewModel: viewModel)
                .tabItem {
                    Label("列表", systemImage: "list.bullet.rectangle")
                }

            StatisticsView(viewModel: viewModel)
                .tabItem {
                    Label("統計", systemImage: "chart.bar.xaxis")
                }
        }
        .tint(.teal)
        .task {
            viewModel.startDataUpdates()
        }
        .onChange(of: scenePhase) { _, newPhase in
            switch newPhase {
            case .active:
                viewModel.startDataUpdates()
                viewModel.refreshVehiclesManually()
            case .background:
                viewModel.stopDataUpdates()
            default:
                break
            }
        }
    }
}

#Preview {
    ContentView()
}
