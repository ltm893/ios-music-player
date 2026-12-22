//
//  CarPlayPlayableContentAdapter.swift
//  MusicPlayer
//
//  Holds the shared PlayerViewModel reference so CarPlay (CPTemplate) UI can
//  list tracks and start playback. Dashboard / Now Playing still use
//  MPNowPlayingInfoCenter from PlayerViewModel.
//
//  Observes currentTrack and isPlaying via Combine so CPListItem now-playing
//  indicators are updated whenever playback state changes, not just on template
//  construction. A one-tick Task yield ensures sync() fires after CarPlay has
//  fully presented/updated the live template.
//

import Combine
import Foundation

@MainActor
final class CarPlayPlayableContentAdapter {

    static let shared = CarPlayPlayableContentAdapter()

    weak var player: PlayerViewModel?

    private var cancellables = Set<AnyCancellable>()

    private init() {}

    func register(with player: PlayerViewModel) {
        self.player = player
        CarPlaySceneDelegate.rebuildRootList(animated: false)
        observePlaybackState(of: player)
    }

    func reloadFromPlayer() {
        CarPlaySceneDelegate.rebuildRootList(animated: true)
    }

    // MARK: - Playback state observation

    /// Subscribe to the two properties that affect row highlighting:
    /// - currentTrack  (which row gets the indicator)
    /// - isPlaying     (animated vs static indicator, or no indicator)
    ///
    /// We debounce slightly (one run-loop tick via Task) so rapid back-to-back
    /// changes (currentTrack + isPlaying set together in startPlayback) coalesce
    /// into a single sync() call on a live template.
    private func observePlaybackState(of vm: PlayerViewModel) {
        cancellables.removeAll()

        Publishers.CombineLatest(vm.$currentTrack, vm.$isPlaying)
            .dropFirst()                          // skip initial (nil, false) on subscribe
            .receive(on: RunLoop.main)
            .sink { [weak self] _, _ in
                guard self != nil else { return }
                // Yield one run-loop tick so CarPlay can finish presenting the
                // template before we mutate CPListItem properties on it.
                Task { @MainActor in
                    CarPlayNowPlayingItemRegistry.sync()
                }
            }
            .store(in: &cancellables)
    }
}
