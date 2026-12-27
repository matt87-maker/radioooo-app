import AVKit
import SwiftUI

struct ContentView: View {
    @ObservedObject private var player = RadioPlayer.shared
    @State private var showingEqualizer = false
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.verticalSizeClass) private var verticalSize

    private var tint: Color { Color(player.currentStation?.color ?? .systemRed) }

    private var columns: [GridItem] {
        // One column when the text is very large, so names never get cut off.
        Array(repeating: GridItem(.flexible(), spacing: 14), count: typeSize.isAccessibilitySize ? 1 : 2)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                LinearGradient(colors: [tint.opacity(0.28), tint.opacity(0.04)], startPoint: .top, endPoint: .bottom)
                    .background(Color(.systemBackground))
                    .ignoresSafeArea()
                    .animation(.easeInOut(duration: 0.5), value: player.currentStation)
                Group {
                    if verticalSize == .compact {
                        // Phone on its side: stations and player next to each other.
                        HStack(spacing: 0) {
                            stations
                            ScrollView { playerCard.padding(.vertical, 8) }
                                .frame(maxWidth: 360)
                        }
                    } else {
                        stations.safeAreaInset(edge: .bottom, spacing: 0) { playerCard }
                    }
                }
            }
            .navigationTitle("Radio")
            .navigationBarTitleDisplayMode(verticalSize == .compact ? .inline : .automatic)
            .sheet(isPresented: $showingEqualizer) {
                EqualizerView(tint: tint)
            }
        }
        .tint(tint)
    }

    private var stations: some View {
        ScrollView {
            LazyVGrid(columns: columns, spacing: 14) {
                ForEach(Station.all) { station in
                    let isCurrent = station == player.currentStation && player.state != .stopped
                    StationTile(station: station, isCurrent: isCurrent, state: player.state) {
                        Haptics.tap()
                        if isCurrent {
                            player.stop()
                        } else {
                            player.play(station)
                        }
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
    }

    private var playerCard: some View {
        PlayerCard(player: player, tint: tint) { showingEqualizer = true }
            // Very large text would push the stations off the screen.
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            .frame(maxWidth: 560)
            .padding(.horizontal, 12)
            .padding(.bottom, 8)
    }
}

enum Haptics {
    static func tap() { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
}

// MARK: - Stations

private struct StationTile: View {
    let station: Station
    let isCurrent: Bool
    let state: RadioPlayer.State
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .top) {
                    Text(station.shortLabel)
                        .font(.system(size: 40, weight: .black, design: .rounded))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    Spacer(minLength: 8)
                    Group {
                        if isCurrent && state == .connecting {
                            ProgressView().tint(.white)
                        } else if isCurrent {
                            PlayingBars()
                        }
                    }
                    .frame(width: 26, height: 26)
                    .padding(.top, 10)
                }
                Spacer(minLength: 20)
                Text(station.name)
                    .font(.headline)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                Text(station.subtitle)
                    .font(.subheadline)
                    .opacity(0.85)
            }
            .multilineTextAlignment(.leading)
            .foregroundStyle(.white)
            .padding(16)
            .frame(maxWidth: .infinity, minHeight: 158, alignment: .leading)
            .background(
                LinearGradient(colors: [Color(station.color), Color(station.color.darker())],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
            )
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay {
                if isCurrent {
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .inset(by: 3)
                        .strokeBorder(.white.opacity(0.9), lineWidth: 2.5)
                }
            }
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel(isCurrent ? "Stop \(station.name)" : "Play \(station.name)")
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
    }
}

private struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

/// Small moving bars: "this one is on". Decorative, not a level meter.
private struct PlayingBars: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 20, paused: reduceMotion)) { context in
            let time = context.date.timeIntervalSinceReferenceDate
            HStack(alignment: .bottom, spacing: 3) {
                ForEach(0..<4, id: \.self) { bar in
                    let phase = reduceMotion ? Double(bar) * 1.7 : time * (4 + Double(bar) * 1.3) + Double(bar)
                    Capsule()
                        .frame(width: 4, height: 8 + 14 * abs(sin(phase)))
                }
            }
            .frame(maxHeight: .infinity, alignment: .bottom)
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Player

private struct PlayerCard: View {
    @ObservedObject var player: RadioPlayer
    let tint: Color
    let openSound: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            if let station = player.currentStation {
                HStack(spacing: 14) {
                    Image(uiImage: StationArtwork.image(for: station, size: 168))
                        .resizable()
                        .frame(width: 56, height: 56)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title(for: station))
                            .font(.headline)
                            .lineLimit(2)
                        status(for: station)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .combine)
                    RoutePicker(tint: UIColor.label)
                        .frame(width: 44, height: 44)
                }
            }

            HStack(spacing: 36) {
                transportButton("backward.end.fill", label: "Previous station") { player.previousStation() }
                Button {
                    Haptics.tap()
                    player.togglePlayPause()
                } label: {
                    Image(systemName: player.state == .stopped ? "play.fill" : "stop.fill")
                        .font(.system(size: 28, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 68, height: 68)
                        .background(Circle().fill(tint))
                }
                .buttonStyle(PressableStyle())
                .accessibilityLabel(player.state == .stopped ? "Play" : "Stop")
                transportButton("forward.end.fill", label: "Next station") { player.nextStation() }
            }

            SoundButton(action: openSound)
        }
        .padding(16)
        .background {
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .fill(.regularMaterial)
                .shadow(color: .black.opacity(0.12), radius: 16, y: 6)
        }
    }

    private func title(for station: Station) -> String {
        player.state == .playing ? player.trackTitle ?? station.name : station.name
    }

    @ViewBuilder
    private func status(for station: Station) -> some View {
        switch player.state {
        case .stopped:
            Text("Ready to play")
        case .connecting:
            if player.networkAvailable {
                Text("Connecting…")
            } else {
                Label("Waiting for internet", systemImage: "wifi.slash")
            }
        case .playing:
            HStack(spacing: 6) {
                Text("LIVE")
                    .font(.caption2.weight(.heavy))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(tint))
                Text(player.trackTitle == nil ? station.subtitle : station.name)
            }
        }
    }

    private func transportButton(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.tap()
            action()
        } label: {
            Image(systemName: symbol)
                .font(.title2)
                .foregroundStyle(.primary)
                .frame(width: 56, height: 56)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel(label)
    }
}

/// Shows which sound is on, and opens the equalizer.
private struct SoundButton: View {
    @ObservedObject private var eq = Equalizer.shared
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: "slider.vertical.3")
                Text(eq.isEnabled ? eq.selectedName : "Equalizer off")
                    .fontWeight(.semibold)
                if eq.isEnabled && eq.isAdaptive {
                    Text(eq.output.rawValue)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                CurveShape(curve: eq.activeCurve)
                    .stroke(.tint, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                    .frame(width: 56, height: 22)
                    .accessibilityHidden(true)
                Image(systemName: "chevron.up")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            .font(.subheadline)
            .lineLimit(1)
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(Color.primary.opacity(0.06), in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel("Sound and equalizer")
        .accessibilityValue(eq.isEnabled ? eq.selectedName : "Off")
    }
}

/// The system button for choosing AirPlay and Bluetooth speakers.
private struct RoutePicker: UIViewRepresentable {
    let tint: UIColor

    func makeUIView(context: Context) -> AVRoutePickerView {
        let view = AVRoutePickerView()
        view.tintColor = tint
        view.activeTintColor = tint
        view.prioritizesVideoDevices = false
        return view
    }

    func updateUIView(_ view: AVRoutePickerView, context: Context) {}
}
