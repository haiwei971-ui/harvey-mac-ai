import Foundation

// Test the exact helper logic against synthetic in-memory stores. Never
// instantiate SystemPreferences, SystemCountryCacheStore or DiskBackups.
final class Fixture: Preferences, Backups, RawBackups, CountryCacheStore {
    var preferences = simulated(0, 0).mapValues { $0.mapValues { _ -> Pref? in nil } }
    var snapshots: [String: Snapshot] = [:]
    var blobs: [String: Data] = [:]
    var bytes = Data("fixture-current".utf8)
    var failNext = false
    var locked = false
    func snapshot() throws -> Snapshot { preferences }
    func replace(_ value: Snapshot) throws {
        preferences = value
        if failNext { failNext = false; throw AppError("simulated interrupted write") }
    }
    func load(_ name: String) throws -> Snapshot? { snapshots[name] }
    func save(_ data: Snapshot, as name: String) throws { snapshots[name] = data }
    func remove(_ name: String) throws { snapshots.removeValue(forKey: name) }
    func loadRaw(_ name: String) throws -> Data? { blobs[name] }
    func saveRaw(_ data: Data, as name: String) throws { blobs[name] = data }
    func removeRaw(_ name: String) throws { blobs.removeValue(forKey: name) }
    var present = true
    var ignoreWrite = false
    func exists() -> Bool { present }
    func isLocked() -> Bool { locked }
    func readBytes() throws -> Data { bytes }
    func writeBytes(_ data: Data, lock: Bool) throws { if !ignoreWrite { bytes = data; locked = lock } }
}

@main struct RecoveryCheck {
    static func main() throws {
        let f = Fixture()
        let first = f.preferences
        let location = LocationEngine(f, f)
        let cache = CountryCacheEngine(f, f)
        f.failNext = true
        do { _ = try location.apply(lat: 1, lon: 2); fatalError("accepted interrupted write") } catch {}
        precondition(equivalent(first, f.preferences) && f.snapshots["pending.json"] == nil)
        f.locked = true
        let before = f.bytes
        let status = try HelperCoordinator.runApply(lat: 1, lon: 2, countryDirective: .apply("US"),
                                                     locationEngine: location, countryEngine: cache)
        precondition(status.contains("country_error:") && f.locked && f.bytes == before && f.blobs.isEmpty)
        let original = Data("original-state".utf8)
        f.blobs[CountryCacheEngine.backupName] = original
        f.present = false
        do { _ = try cache.restore(); fatalError("lost backup for missing country file") } catch {}
        precondition(f.blobs[CountryCacheEngine.backupName] == original)
        f.present = true
        f.ignoreWrite = true
        do { _ = try cache.restore(); fatalError("accepted a silent write failure") } catch {}
        precondition(f.blobs[CountryCacheEngine.backupName] == original)
        f.ignoreWrite = false
        print("PASS preserved backup on missing cache and silent write failure")
        f.failNext = true
        let partial = try HelperCoordinator.runRestore(locationEngine: location, countryEngine: cache)
        precondition(partial.contains("location_error:") && !f.locked && f.bytes == original)
        precondition(f.blobs.isEmpty && f.snapshots["original.json"] != nil)
        _ = try HelperCoordinator.runRestore(locationEngine: location, countryEngine: cache)
        precondition(f.snapshots.isEmpty && equivalent(first, f.preferences))
        f.preferences = simulated(1, 2)
        do { _ = try location.apply(lat: 3, lon: 4); fatalError("overwrote another tool") } catch {}
        precondition(equivalent(f.preferences, simulated(1, 2)))
        print("PASS simulated interrupted write, independent restore, retry and foreign settings")
    }
}
