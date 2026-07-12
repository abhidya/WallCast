# No third-party dependencies

WallCast implements the small UPnP/DLNA subset it needs (SSDP, SOAP, DIDL-Lite, a range-capable HTTP server) directly on Foundation/Network/SwiftUI rather than adopting a DLNA library. Every Swift DLNA library surveyed is semi-abandoned, and zero dependencies means trivial security audits, no supply-chain risk, and easy App Store review. Architecture reviews should not suggest pulling in a networking or DLNA package to "simplify" the protocol clients.

Status: **superseded by ADR-0007** — vetted third-party dependencies are now allowed (kept here for the original no-deps reasoning, which still cautions against abandoned libraries).
