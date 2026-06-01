import MapKit
import SwiftUI

struct NearbyRouteSearchView: View {
    @Bindable var viewModel: TrashcarDashboardViewModel

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    DataStatusView(viewModel: viewModel, compact: true)
                    searchPanel
                    nearbyMap
                    resultSummary
                    candidateList
                }
                .padding()
            }
            .navigationTitle("附近路線")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private var searchPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)

                TextField("輸入地址查附近垃圾車", text: $viewModel.addressQuery)
                    .textInputAutocapitalization(.never)
                    .submitLabel(.search)
                    .onSubmit {
                        Task { await viewModel.searchNearbyRoutes() }
                    }

                if !viewModel.addressQuery.isEmpty {
                    Button {
                        viewModel.clearAddressSearch()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .transition(.scale.combined(with: .opacity))
                }
            }
            .padding(12)
            .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 8))

            HStack(spacing: 10) {
                Button {
                    Task { await viewModel.searchNearbyRoutes() }
                } label: {
                    Label(viewModel.isSearchingAddress ? "查詢中" : "查詢", systemImage: "location.magnifyingglass")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .disabled(viewModel.isSearchingAddress)

                Button {
                    viewModel.expandNearbySearch()
                } label: {
                    Label("擴大", systemImage: "plus.magnifyingglass")
                }
                .buttonStyle(.bordered)
                .disabled(viewModel.searchedCoordinate == nil || viewModel.isSearchingAddress)
            }

            if viewModel.isSearchingAddress {
                HStack(spacing: 8) {
                    ProgressView()
                    Text("正在解析地址")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .transition(.opacity)
            }

            if let error = viewModel.addressSearchError {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote)
                    .foregroundStyle(.orange)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.snappy, value: viewModel.isSearchingAddress)
        .animation(.snappy, value: viewModel.addressSearchError)
    }

    private var nearbyMap: some View {
        Map(position: $viewModel.mapPosition) {
            if let searchedCoordinate = viewModel.searchedCoordinate {
                Annotation("查詢地址", coordinate: searchedCoordinate, anchor: .bottom) {
                    Image(systemName: "house.fill")
                        .font(.headline.bold())
                        .foregroundStyle(.white)
                        .padding(9)
                        .background(Color.blue, in: Circle())
                        .shadow(radius: 3, y: 2)
                }
            }

            ForEach(viewModel.nearbyRouteCandidates) { candidate in
                Annotation(candidate.vehicle.car, coordinate: candidate.vehicle.coordinate, anchor: .bottom) {
                    Button {
                        viewModel.selectNearbyCandidate(candidate)
                    } label: {
                        VStack(spacing: 2) {
                            Text("\(candidate.rank)")
                                .font(.caption2.bold())
                                .foregroundStyle(.white)
                                .frame(width: 18, height: 18)
                                .background(Color.orange, in: Circle())

                            Image(systemName: "truck.box.fill")
                                .font(.callout.bold())
                                .foregroundStyle(.white)
                                .padding(8)
                                .background(
                                    viewModel.selectedVehicle?.id == candidate.vehicle.id ? Color.orange : Color.teal,
                                    in: Circle()
                                )
                        }
                        .shadow(radius: 3, y: 2)
                    }
                    .buttonStyle(.plain)
                    .scaleEffect(viewModel.selectedVehicle?.id == candidate.vehicle.id ? 1.18 : 1)
                    .animation(.spring(response: 0.3, dampingFraction: 0.72), value: viewModel.selectedVehicle?.id)
                }
            }
        }
        .frame(height: 320)
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(alignment: .topTrailing) {
            Button {
                viewModel.resetMap()
            } label: {
                Image(systemName: "scope")
                    .font(.headline)
                    .padding(10)
                    .background(.regularMaterial, in: Circle())
            }
            .buttonStyle(.plain)
            .padding(12)
        }
    }

    private var resultSummary: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("候選路線")
                    .font(.headline)
                Spacer()
                AnimatedNumberText(value: viewModel.nearbyRouteCandidates.count, font: .headline.bold(), suffix: " 條")
            }

            Text(summaryText)
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    private var candidateList: some View {
        VStack(spacing: 12) {
            ForEach(viewModel.nearbyRouteCandidates) { candidate in
                Button {
                    viewModel.selectNearbyCandidate(candidate)
                } label: {
                    NearbyRouteCandidateCard(candidate: candidate, isSelected: viewModel.selectedVehicle?.id == candidate.vehicle.id)
                }
                .buttonStyle(.plain)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.snappy, value: viewModel.nearbyRouteCandidates)
    }

    private var summaryText: String {
        guard let searchedAddress = viewModel.searchedAddress else {
            return "位置僅供參考；目前資料尚無足夠路線時刻表可估算抵達時間。"
        }
        return "\(searchedAddress) 周邊 \(Int(viewModel.nearbySearchRadiusMeters / 1000)) 公里內，依資料新鮮度與直線距離排序。"
    }
}

struct NearbyRouteCandidateCard: View {
    let candidate: NearbyRouteCandidate
    let isSelected: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text(candidate.badgeText)
                    .font(.caption.bold())
                    .foregroundStyle(.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(isSelected ? Color.orange : Color.teal, in: Capsule())

                Text("路線 \(candidate.vehicle.lineID)")
                    .font(.headline)
                    .lineLimit(1)

                Spacer()

                Text(candidate.vehicle.cityName)
                    .font(.caption.bold())
                    .foregroundStyle(.secondary)
            }

            Text(candidate.vehicle.location)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(2)

            VStack(alignment: .leading, spacing: 7) {
                Label(candidate.distanceText, systemImage: "ruler")
                Label(candidate.freshnessText, systemImage: "clock")
                Label("尚無足夠資料估算抵達時間", systemImage: "timer")
                Label(candidate.confidenceText, systemImage: "checkmark.seal")
            }
            .font(.caption)
            .foregroundStyle(.secondary)

            HStack(spacing: 12) {
                Label(candidate.vehicle.car, systemImage: "truck.box.fill")
                Spacer()
                Text(candidate.vehicle.rawTime)
            }
            .font(.caption.bold())
            .foregroundStyle(.primary)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 8))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(isSelected ? Color.orange.opacity(0.75) : Color.teal.opacity(0.22), lineWidth: isSelected ? 2 : 1)
        )
    }
}
