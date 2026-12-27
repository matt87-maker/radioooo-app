import AVFoundation
import Combine
import MediaPlayer
import Network
import UIKit

/// Plays one live station at a time and keeps it playing: it retries,
/// falls back to backup stream URLs, and reconnects when the network returns.
/// Audio goes through our own engine so the equalizer works on every station.
/// Everything in this class runs on the main thread.
final class RadioPlayer: ObservableObject {
    static let shared = RadioPlayer()

    enum State: Equatable {
        case stopped
        case connecting
        case playing
    }

    @Published private(set) var currentStation: Station?
    @Published private(set) var state: State = .stopped
    /// Song title from the stream, when the station sends it.
    @Published private(set) var trackTitle: String?
    @Published private(set) var networkAvailable = true

    private let streamQueue = DispatchQueue(label: "radio.stream", qos: .userInitiated)
    private let output: AudioOutput
    private var stream: LiveStream?
    private let pathMonitor = NWPathMonitor()

    /// True while the user wants audio. Drives automatic reconnects.
    private var wantsToPlay = false
    private var urlIndex = 0
    private var failedRounds = 0

    private var retryWork: DispatchWorkItem?
    private var stallWork: DispatchWorkItem?

    private static let lastStationKey = "lastStationID"
    /// How long we wait for audio before giving up on a URL.
    private static let connectTimeout: TimeInterval = 12

    private init() {
        output = AudioOutput(queue: streamQueue)
        let lastID = UserDefaults.standard.string(forKey: Self.lastStationKey)
        currentStation = Station.all.first { $0.id == lastID } ?? Station.all.first

        output.onPlayingChanged = { [weak self] playing in
            DispatchQueue.main.async { self?.outputChanged(playing: playing) }
        }
        Equalizer.shared.attach(output.equalizer)

        configureAudioSession()
        observeSystemNotifications()
        startNetworkMonitor()
        configureRemoteCommands()
        updateNowPlayingInfo()
    }

    // MARK: - Public controls

    func play(_ station: Station) {
        if station == currentStation, state != .stopped { return }
        currentStation = station
        UserDefaults.standard.set(station.id, forKey: Self.lastStationKey)
        trackTitle = nil
        wantsToPlay = true
        urlIndex = 0
        failedRounds = 0
        startStream()
    }

    func play() {
        guard currentStation != nil else { return }
        wantsToPlay = true
        urlIndex = 0
        failedRounds = 0
        startStream()
    }

    /// Live radio has nothing to resume, so "pause" tears the stream down.
    /// Pressing play again reconnects at the live point.
    func stop() {
        wantsToPlay = false
        cancelTimers()
        tearDownStream()
        let output = output
        streamQueue.async { output.shutDown() }
        state = .stopped
        updateNowPlayingInfo()
    }

    func togglePlayPause() {
        if state == .stopped { play() } else { stop() }
    }

    func nextStation() { switchStation(by: 1) }
    func previousStation() { switchStation(by: -1) }

    private func switchStation(by offset: Int) {
        let stations = Station.all
        let index = stations.firstIndex { $0 == currentStation } ?? 0
        let next = stations[(index + offset + stations.count) % stations.count]
        currentStation = nil // force a restart even if the same station
        play(next)
    }

    // MARK: - Streaming

    private func startStream() {
        guard wantsToPlay, let station = currentStation else { return }
        cancelTimers()
        tearDownStream()
        activateAudioSession()

        state = .connecting
        updateNowPlayingInfo()

        let url = station.streamURLs[urlIndex % station.streamURLs.count]
        let stream = LiveStream(url: url, queue: streamQueue, output: output)
        stream.onFailure = { [weak self, weak stream] in
            DispatchQueue.main.async {
                guard let self, let stream, stream === self.stream else { return }
                self.streamFailed()
            }
        }
        stream.onTitle = { [weak self, weak stream] title in
            DispatchQueue.main.async {
                guard let self, let stream, stream === self.stream else { return }
                self.trackTitle = title
                self.updateNowPlayingInfo()
            }
        }
        self.stream = stream
        stream.start()
        scheduleStallWatchdog()
    }

    private func outputChanged(playing: Bool) {
        guard wantsToPlay, stream != nil else { return }
        if playing {
            state = .playing
            failedRounds = 0
            stallWork?.cancel()
        } else {
            // Buffer ran dry: we're refilling. If it takes too long, try the next URL.
            state = .connecting
            scheduleStallWatchdog()
        }
        updateNowPlayingInfo()
    }

    /// If no audio arrives in time, treat the URL as broken and move on.
    private func scheduleStallWatchdog() {
        stallWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.wantsToPlay, self.state != .playing else { return }
            self.streamFailed()
        }
        stallWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.connectTimeout, execute: work)
    }

    private func streamFailed() {
        guard wantsToPlay, let station = currentStation else { return }
        cancelTimers()
        tearDownStream()
        state = .connecting
        updateNowPlayingInfo()

        urlIndex += 1
        var delay: TimeInterval = 0.3
        if urlIndex % station.streamURLs.count == 0 {
            // Tried every URL: back off a little (1, 2, 4, 8, max 10 s) and go again.
            failedRounds += 1
            delay = min(pow(2, Double(failedRounds - 1)), 10)
        }
        // No network: wait for the network monitor to bring us back.
        guard networkAvailable else { return }

        let work = DispatchWorkItem { [weak self] in self?.startStream() }
        retryWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func tearDownStream() {
        stream?.stop()
        stream = nil
    }

    private func cancelTimers() {
        retryWork?.cancel()
        stallWork?.cancel()
    }

    // MARK: - Audio session

    private func configureAudioSession() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .default)
        // Run the output at 48 kHz, the native rate of these streams and of most car systems.
        try? session.setPreferredSampleRate(48_000)
    }

    private func activateAudioSession() {
        try? AVAudioSession.sharedInstance().setActive(true)
    }

    private func observeSystemNotifications() {
        let center = NotificationCenter.default
        let session = AVAudioSession.sharedInstance()

        center.addObserver(forName: AVAudioSession.interruptionNotification, object: session, queue: .main) { [weak self] note in
            self?.handleInterruption(note)
        }
        center.addObserver(forName: AVAudioSession.mediaServicesWereResetNotification, object: session, queue: .main) { [weak self] _ in
            guard let self else { return }
            self.configureAudioSession()
            if self.wantsToPlay { self.startStream() }
        }
        center.addObserver(forName: AVAudioSession.routeChangeNotification, object: session, queue: .main) { [weak self] note in
            // Headphones unplugged / Bluetooth disconnected: stop instead of blasting the speaker.
            guard let raw = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
                  AVAudioSession.RouteChangeReason(rawValue: raw) == .oldDeviceUnavailable else { return }
            self?.stop()
        }
        // The audio hardware changed (CarPlay connected, sample rate switch…): the engine
        // stops itself, so reconnect cleanly.
        center.addObserver(forName: .AVAudioEngineConfigurationChange, object: output.engine, queue: .main) { [weak self] _ in
            guard let self, self.wantsToPlay else { return }
            self.startStream()
        }
    }

    private func handleInterruption(_ note: Notification) {
        guard let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
              let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
        switch type {
        case .began:
            // Phone call, Siri, navigation prompt… keep wantsToPlay so we come back.
            cancelTimers()
            tearDownStream()
            state = wantsToPlay ? .connecting : .stopped
        case .ended:
            let optionsRaw = note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
            let shouldResume = AVAudioSession.InterruptionOptions(rawValue: optionsRaw).contains(.shouldResume)
            if wantsToPlay && shouldResume {
                urlIndex = 0
                startStream()
            } else if wantsToPlay {
                wantsToPlay = false
                state = .stopped
            }
        @unknown default:
            break
        }
        updateNowPlayingInfo()
    }

    // MARK: - Network

    private func startNetworkMonitor() {
        pathMonitor.pathUpdateHandler = { [weak self] path in
            DispatchQueue.main.async {
                guard let self else { return }
                let wasAvailable = self.networkAvailable
                let isAvailable = path.status == .satisfied
                if isAvailable != wasAvailable {
                    self.networkAvailable = isAvailable
                    self.updateNowPlayingInfo()
                }
                // Coming back online, or switching Wi-Fi <-> cellular: reconnect right away.
                if self.networkAvailable, self.wantsToPlay,
                   !wasAvailable || self.state != .playing {
                    self.urlIndex = 0
                    self.failedRounds = 0
                    self.startStream()
                }
            }
        }
        pathMonitor.start(queue: .main)
    }

    // MARK: - Lock screen, Control Center, CarPlay, steering-wheel buttons

    private func configureRemoteCommands() {
        let center = MPRemoteCommandCenter.shared()
        center.playCommand.addTarget { [weak self] _ in self?.play(); return .success }
        center.pauseCommand.addTarget { [weak self] _ in self?.stop(); return .success }
        center.stopCommand.addTarget { [weak self] _ in self?.stop(); return .success }
        center.togglePlayPauseCommand.addTarget { [weak self] _ in self?.togglePlayPause(); return .success }
        // Next / previous switch between the stations.
        center.nextTrackCommand.addTarget { [weak self] _ in self?.nextStation(); return .success }
        center.previousTrackCommand.addTarget { [weak self] _ in self?.previousStation(); return .success }

        center.skipForwardCommand.isEnabled = false
        center.skipBackwardCommand.isEnabled = false
        center.seekForwardCommand.isEnabled = false
        center.seekBackwardCommand.isEnabled = false
        center.changePlaybackPositionCommand.isEnabled = false
    }

    private func updateNowPlayingInfo() {
        guard let station = currentStation else {
            MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
            return
        }
        let artwork = StationArtwork.image(for: station, rounded: false)
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: trackTitle ?? station.name,
            MPMediaItemPropertyArtist: trackTitle == nil ? station.subtitle : station.name,
            MPNowPlayingInfoPropertyIsLiveStream: true,
            MPNowPlayingInfoPropertyMediaType: MPNowPlayingInfoMediaType.audio.rawValue,
            MPNowPlayingInfoPropertyPlaybackRate: state == .playing ? 1.0 : 0.0,
            MPMediaItemPropertyArtwork: MPMediaItemArtwork(boundsSize: artwork.size) { _ in artwork },
        ]
        if state == .connecting {
            info[MPMediaItemPropertyArtist] = networkAvailable ? "Connecting…" : "Waiting for internet"
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }
}
