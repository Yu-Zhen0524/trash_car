import SwiftUI

struct VehicleDetailView: View {
    let vehicle: TrashVehicle

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text(vehicle.car)
                    .font(.title3.bold())
                Spacer()
                Text(vehicle.cityName)
                    .font(.caption.bold())
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Color.teal.opacity(0.16), in: Capsule())
                    .foregroundStyle(.teal)
            }

            Label(vehicle.location, systemImage: "mappin.and.ellipse")
            Label("路線 \(vehicle.lineID)", systemImage: "point.topleft.down.curvedto.point.bottomright.up")
            Label(vehicle.rawTime, systemImage: "clock")
        }
        .font(.subheadline)
        .labelStyle(.titleAndIcon)
        .padding(16)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
    }
}

struct VehicleRowView: View {
    let vehicle: TrashVehicle

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(vehicle.car)
                    .font(.headline)
                Spacer()
                Text(vehicle.cityName)
                    .font(.caption.bold())
                    .foregroundStyle(.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.indigo, in: Capsule())
            }

            Text(vehicle.location)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(2)

            HStack(spacing: 14) {
                Label(vehicle.lineID, systemImage: "number")
                Label(vehicle.rawTime, systemImage: "clock")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(.vertical, 6)
    }
}
