/// An event's `instant`: `since1970` is wall-clock seconds since 1970 (E111).
struct StreamInstant: Decodable, Hashable, Sendable {
    var since1970: Double?
}
