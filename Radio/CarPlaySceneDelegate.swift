import CarPlay
import Combine
import UIKit

/// The CarPlay screen: a Stations tab and a Sound (EQ preset) tab, then the system Now Playing screen.
final class CarPlaySceneDelegate: UIResponder, CPTemplateApplicationSceneDelegate {
    private var interfaceController: CPInterfaceController?
    private var stationItems: [String: CPListItem] = [:]
    private var presetItems: [String: CPListItem] = [:]
    private var cancellables = Set<AnyCancellable>()

    func templateApplicationScene(
        _ templateApplicationScene: CPTemplateApplicationScene,
        didConnect interfaceController: CPInterfaceController
    ) {
        self.interfaceController = interfaceController
        let tabs = CPTabBarTemplate(templates: [makeStationsTab(), makeSoundTab()])
        interfaceController.setRootTemplate(tabs, animated: false, completion: nil)

        // Next / previous on the Now Playing screen switch stations.
        let nowPlaying = CPNowPlayingTemplate.shared
        nowPlaying.isUpNextButtonEnabled = false
        nowPlaying.isAlbumArtistButtonEnabled = false

        let player = RadioPlayer.shared
        Publishers.CombineLatest(player.$currentStation, player.$state)
            .receive(on: RunLoop.main)
            .sink { [weak self] station, state in
                guard let self else { return }
                for (id, item) in self.stationItems {
                    item.isPlaying = id == station?.id && state != .stopped
                    item.playingIndicatorLocation = .trailing
                }
            }
            .store(in: &cancellables)

        let eq = Equalizer.shared
        Publishers.CombineLatest3(eq.$selectedID, eq.$isEnabled, eq.$output)
            .receive(on: RunLoop.main)
            .sink { [weak self] selected, enabled, output in
                guard let self else { return }
                for (id, item) in self.presetItems {
                    let preset = EQPreset.find(id)
                    let isSelected = id == "off" ? !enabled : (enabled && id == selected)
                    var detail = preset?.kind == .adaptive ? "Tuned for: \(output.rawValue)" : (preset?.detail ?? "")
                    if id == "off" { detail = "No processing" }
                    if id == Equalizer.customID { detail = "Your own curve, made in the app" }
                    item.setDetailText(isSelected ? "✓ \(detail)" : detail)
                }
            }
            .store(in: &cancellables)
    }

    func templateApplicationScene(
        _ templateApplicationScene: CPTemplateApplicationScene,
        didDisconnectInterfaceController interfaceController: CPInterfaceController
    ) {
        self.interfaceController = nil
        stationItems.removeAll()
        presetItems.removeAll()
        cancellables.removeAll()
    }

    private func makeStationsTab() -> CPListTemplate {
        let player = RadioPlayer.shared
        let items = Station.all.map { station -> CPListItem in
            let item = CPListItem(
                text: station.name,
                detailText: station.subtitle,
                image: StationArtwork.image(for: station, size: 120)
            )
            item.handler = { [weak self] _, completion in
                player.play(station)
                self?.showNowPlaying()
                completion()
            }
            stationItems[station.id] = item
            return item
        }
        let list = CPListTemplate(title: "Stations", sections: [CPListSection(items: items)])
        list.tabImage = UIImage(systemName: "radio")
        return list
    }

    private func makeSoundTab() -> CPListTemplate {
        let eq = Equalizer.shared

        func item(id: String, name: String, symbol: String, action: @escaping () -> Void) -> CPListItem {
            let item = CPListItem(text: name, detailText: nil, image: UIImage(systemName: symbol))
            item.handler = { _, completion in
                action()
                completion()
            }
            presetItems[id] = item
            return item
        }

        let adaptive = EQPreset.adaptive.map { preset in
            item(id: preset.id, name: preset.name, symbol: preset.symbol) {
                eq.isEnabled = true
                eq.select(preset)
            }
        }
        let pro = EQPreset.pro.map { preset in
            item(id: preset.id, name: preset.name, symbol: preset.symbol) {
                eq.isEnabled = true
                eq.select(preset)
            }
        }
        let custom = item(id: Equalizer.customID, name: "Custom", symbol: "hand.draw") {
            eq.isEnabled = true
            eq.selectCustom()
        }
        let off = item(id: "off", name: "EQ Off", symbol: "speaker.slash") {
            eq.isEnabled = false
        }

        let list = CPListTemplate(title: "Sound", sections: [
            CPListSection(items: adaptive, header: "Adaptive", sectionIndexTitle: nil),
            // Before the long list: some cars only show the first rows.
            CPListSection(items: [custom, off]),
            CPListSection(items: pro, header: "Presets", sectionIndexTitle: nil),
        ])
        list.tabImage = UIImage(systemName: "slider.vertical.3")
        return list
    }

    private func showNowPlaying() {
        guard let interfaceController else { return }
        let nowPlaying = CPNowPlayingTemplate.shared
        if interfaceController.topTemplate === nowPlaying { return }
        interfaceController.pushTemplate(nowPlaying, animated: true, completion: nil)
    }
}
