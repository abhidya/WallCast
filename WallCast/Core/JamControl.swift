//  JamControl.swift
//  WallCast
//  MIT License
//
//  "Jam" lets other people on the same Wi-Fi add to your Up Next, Spotify-jam
//  style, by hitting the embedded HTTP server. It is opt-in and gated by a
//  short session code shown on the host — without the code (or with jam off) the
//  endpoint refuses. This is the pure decision layer: one function turns a
//  request path + the expected code into the full Outcome (and therefore the
//  HTTP status). LocalFileServer only maps Outcome -> status; it owns no policy.
//  LAN-only by design; there is no cloud relay (that would break "no servers").

import Foundation

enum JamControl {
    /// The complete verdict for a jam request. Each case maps to exactly one HTTP
    /// status at the transport, so all of the gating lives here, not in the socket.
    enum Outcome: Equatable {
        case forbidden        // jam is off (no code) -> 403
        case unauthorized     // wrong/missing code -> 401
        case rejected         // code is right but the link is not castable -> 422
        case enqueue(URL)     // code right, link good -> 200, enqueue this
    }

    /// Evaluate a jam enqueue request. Expected shape:
    /// `/jam/enqueue?code=<code>&url=<percent-encoded http(s) link>`.
    static func evaluate(path: String, code expectedCode: String) -> Outcome {
        guard !expectedCode.isEmpty else { return .forbidden }
        guard let components = URLComponents(string: path),
              components.path == "/jam/enqueue" else {
            return .unauthorized
        }
        let items = components.queryItems ?? []
        guard items.first(where: { $0.name == "code" })?.value == expectedCode else {
            return .unauthorized
        }
        guard let urlValue = items.first(where: { $0.name == "url" })?.value,
              let url = RemoteMediaURL.parse(urlValue) else {
            return .rejected
        }
        return .enqueue(url)
    }

    /// A fresh 4-digit session code to display on the host.
    static func newCode() -> String {
        String(format: "%04d", Int.random(in: 0...9999))
    }
}

/// Tracks per-IP wrong-code attempt counts within a sliding window.
/// After `maxAttempts` failures the IP is locked for `windowSeconds`.
/// Owned by LocalFileServer; pure value type so tests run without a server.
struct JamRateLimiter {
    var maxAttempts: Int = 5
    var windowSeconds: TimeInterval = 60

    private struct Record {
        var count: Int
        var windowStart: Date
    }
    private var records: [String: Record] = [:]

    mutating func isLocked(_ ip: String, at now: Date = Date()) -> Bool {
        guard let r = records[ip] else { return false }
        if now.timeIntervalSince(r.windowStart) >= windowSeconds {
            records.removeValue(forKey: ip)
            return false
        }
        return r.count >= maxAttempts
    }

    mutating func recordFailure(_ ip: String, at now: Date = Date()) {
        if let r = records[ip], now.timeIntervalSince(r.windowStart) < windowSeconds {
            records[ip] = Record(count: r.count + 1, windowStart: r.windowStart)
        } else {
            records[ip] = Record(count: 1, windowStart: now)
        }
    }

    mutating func reset(_ ip: String) {
        records.removeValue(forKey: ip)
    }
}
