//  WallCastPersistence.swift
//  WallCast — local-only saved recovery state.
//  MIT License

import Foundation

protocol WallCastDataStore {
    func data(forKey key: String) -> Data?
    func setData(_ data: Data, forKey key: String)
    func removeData(forKey key: String)
}

struct UserDefaultsWallCastDataStore: WallCastDataStore {
    let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func data(forKey key: String) -> Data? {
        defaults.data(forKey: key)
    }

    func setData(_ data: Data, forKey key: String) {
        defaults.set(data, forKey: key)
    }

    func removeData(forKey key: String) {
        defaults.removeObject(forKey: key)
    }
}

struct SavedPlaylist: Identifiable, Codable, Equatable {
    let id: UUID
    var name: String
    /// Source URL for refreshing. Nil when the playlist was imported from a local file.
    var sourceURL: URL?
    var channels: [M3UPlaylist.Entry]
    var refreshedAt: Date

    init(id: UUID = UUID(), name: String, sourceURL: URL? = nil, channels: [M3UPlaylist.Entry], refreshedAt: Date = Date()) {
        self.id = id
        self.name = name
        self.sourceURL = sourceURL
        self.channels = channels
        self.refreshedAt = refreshedAt
    }
}

struct WallCastSavedState: Codable, Equatable {
    var manualDevices: [DLNADevice] = []
    var preferredRendererID: String?
    /// Up Next queue snapshot (remote + server items; local files included only if a bookmark exists).
    var upNext: UpNext?
    /// Last 10 unique items cast (remote URLs + server items only; local files excluded).
    var recentlyCast: [PlaybackQueueEntry] = []
    /// Last known playback position keyed by stable URL string; used to resume on re-cast.
    var positionMemory: [String: TimeInterval] = [:]
    /// Saved IPTV / M3U playlists; channels stored so they're available offline after first fetch.
    var savedPlaylists: [SavedPlaylist] = []
    /// User-assigned display names keyed by device ID; overrides the renderer's UPnP friendlyName.
    var deviceAliases: [String: String] = [:]
    /// Device IDs pinned to the top of the renderer list.
    var pinnedDeviceIDs: Set<String> = []
    /// Security-scoped bookmark data for local file queue entries, keyed by entry UUID string.
    var localFileBookmarks: [String: Data] = [:]
}

struct WallCastPersistence {
    private let key: String
    private let store: any WallCastDataStore
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    init(key: String = "wallcast.savedState.v1", store: any WallCastDataStore = UserDefaultsWallCastDataStore()) {
        self.key = key
        self.store = store
    }

    func load() -> WallCastSavedState {
        guard let data = store.data(forKey: key),
              let state = try? decoder.decode(WallCastSavedState.self, from: data) else {
            return WallCastSavedState()
        }
        return WallCastSavedState(
            manualDevices: state.manualDevices.filter(\.manuallyAdded),
            preferredRendererID: state.preferredRendererID,
            upNext: state.upNext,
            recentlyCast: state.recentlyCast,
            positionMemory: state.positionMemory,
            savedPlaylists: state.savedPlaylists,
            deviceAliases: state.deviceAliases,
            pinnedDeviceIDs: state.pinnedDeviceIDs,
            localFileBookmarks: state.localFileBookmarks
        )
    }

    func save(_ state: WallCastSavedState) {
        let persistable = WallCastSavedState(
            manualDevices: state.manualDevices.filter(\.manuallyAdded),
            preferredRendererID: state.preferredRendererID,
            upNext: state.upNext,
            recentlyCast: state.recentlyCast,
            positionMemory: state.positionMemory,
            savedPlaylists: state.savedPlaylists,
            deviceAliases: state.deviceAliases,
            pinnedDeviceIDs: state.pinnedDeviceIDs,
            localFileBookmarks: state.localFileBookmarks
        )
        guard let data = try? encoder.encode(persistable) else { return }
        store.setData(data, forKey: key)
    }

    func clear() {
        store.removeData(forKey: key)
    }
}
