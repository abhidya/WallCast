//  NowPlayingManager.swift
//  WallCast — wires system media keys and Control Center now-playing info.
//  MIT License

import Foundation
import MediaPlayer

/// Registers MPRemoteCommandCenter handlers and keeps MPNowPlayingInfoCenter in sync.
/// Owned by CastController; CastController calls update() whenever playback changes.
@MainActor
final class NowPlayingManager {
    private weak var controller: CastController?

    init(controller: CastController) {
        self.controller = controller
        setupRemoteCommands()
    }

    private func setupRemoteCommands() {
        let center = MPRemoteCommandCenter.shared()

        center.playCommand.isEnabled = true
        center.playCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.controller?.play() }
            return .success
        }

        center.pauseCommand.isEnabled = true
        center.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.controller?.pause() }
            return .success
        }

        center.togglePlayPauseCommand.isEnabled = true
        center.togglePlayPauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in
                guard let ctrl = self?.controller else { return }
                if ctrl.playback.isPlaying { ctrl.pause() } else { ctrl.play() }
            }
            return .success
        }

        center.nextTrackCommand.isEnabled = true
        center.nextTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.controller?.skipToNext() }
            return .success
        }

        center.previousTrackCommand.isEnabled = true
        center.previousTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.controller?.skipToPrevious() }
            return .success
        }

        center.stopCommand.isEnabled = true
        center.stopCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.controller?.stop() }
            return .success
        }

        center.changePlaybackPositionCommand.isEnabled = true
        center.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let posEvent = event as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            Task { @MainActor in self?.controller?.seek(to: posEvent.positionTime) }
            return .success
        }

        center.skipForwardCommand.isEnabled = true
        center.skipForwardCommand.preferredIntervals = [30]
        center.skipForwardCommand.addTarget { [weak self] event in
            guard let skipEvent = event as? MPSkipIntervalCommandEvent else { return .commandFailed }
            Task { @MainActor in
                guard let ctrl = self?.controller else { return }
                ctrl.seek(to: ctrl.playback.position + skipEvent.interval)
            }
            return .success
        }

        center.skipBackwardCommand.isEnabled = true
        center.skipBackwardCommand.preferredIntervals = [10]
        center.skipBackwardCommand.addTarget { [weak self] event in
            guard let skipEvent = event as? MPSkipIntervalCommandEvent else { return .commandFailed }
            Task { @MainActor in
                guard let ctrl = self?.controller else { return }
                ctrl.seek(to: max(0, ctrl.playback.position - skipEvent.interval))
            }
            return .success
        }
    }

    func update(title: String, isPlaying: Bool, position: TimeInterval, duration: TimeInterval) {
        let infoCenter = MPNowPlayingInfoCenter.default()
        if title.isEmpty {
            infoCenter.nowPlayingInfo = nil
            infoCenter.playbackState = .unknown
        } else {
            var info: [String: Any] = [
                MPMediaItemPropertyTitle: title,
                MPNowPlayingInfoPropertyElapsedPlaybackTime: position,
                MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0,
            ]
            if duration > 0 { info[MPMediaItemPropertyPlaybackDuration] = duration }
            infoCenter.nowPlayingInfo = info
            infoCenter.playbackState = isPlaying ? .playing : .paused
        }
    }
}
