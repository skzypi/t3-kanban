import XCTest
@testable import KanbanCore

final class UpdatePolicyTests: XCTestCase {
    private let home = "/Users/x"

    func testStatusNewer() {
        XCTAssertEqual(UpdatePolicy.status(local: 3, remote: .success(ReleaseInfo(short: "0.4.0", build: 4))),
                       .available(ReleaseInfo(short: "0.4.0", build: 4)))
    }
    func testStatusEqualAndOlderAreUpToDate() {
        XCTAssertEqual(UpdatePolicy.status(local: 4, remote: .success(ReleaseInfo(short: "0.4.0", build: 4))), .upToDate)
        XCTAssertEqual(UpdatePolicy.status(local: 5, remote: .success(ReleaseInfo(short: "0.4.0", build: 4))), .upToDate)
    }
    func testStatusDevBuildSeesNewer() {
        XCTAssertEqual(UpdatePolicy.status(local: nil, remote: .success(ReleaseInfo(short: "0.1.0", build: 1))),
                       .available(ReleaseInfo(short: "0.1.0", build: 1)))
    }
    func testStatusFailure() {
        for error in [UpdateCheckError.badBuild, .badPlist] {
            guard case .checkFailed(let reason) = UpdatePolicy.status(local: 3, remote: .failure(error)) else {
                return XCTFail("expected checkFailed")
            }
            XCTAssertFalse(reason.isEmpty)
        }
        XCTAssertEqual(UpdatePolicy.status(local: 3, remote: .failure(.badPlist)), .checkFailed("zły plik wersji"))
        XCTAssertEqual(UpdatePolicy.status(local: 3, remote: .failure(.badBuild)), .checkFailed("zły numer wersji"))
    }
    func testShouldNotifyOncePerBuild() {
        XCTAssertTrue(UpdatePolicy.shouldNotify(remoteBuild: 4, lastNotified: nil, isDevBuild: false))
        XCTAssertFalse(UpdatePolicy.shouldNotify(remoteBuild: 4, lastNotified: 4, isDevBuild: false))
        XCTAssertTrue(UpdatePolicy.shouldNotify(remoteBuild: 5, lastNotified: 4, isDevBuild: false))
        XCTAssertFalse(UpdatePolicy.shouldNotify(remoteBuild: 4, lastNotified: nil, isDevBuild: true))
    }
    func testInstallKindStandardizesPath() {
        let std = "/Users/x/Library/Application Support/T3 Kanban/app"
        XCTAssertEqual(UpdatePolicy.installKind(repoPath: std, home: home), .standard)
        XCTAssertEqual(UpdatePolicy.installKind(repoPath: std + "/", home: home), .standard)
        XCTAssertEqual(UpdatePolicy.installKind(repoPath: std + "/x/..", home: home), .standard)
        XCTAssertEqual(UpdatePolicy.installKind(repoPath: "/Volumes/CLOUD/Shared/Developer/t3-kanban", home: home), .developer)
        XCTAssertEqual(UpdatePolicy.installKind(repoPath: "/Users/y/Library/Application Support/T3 Kanban/app", home: home), .developer)
    }
    func testLaunchVerdict() {
        XCTAssertNil(UpdatePolicy.launchVerdict(ownBuild: 4, targetBuild: nil, ownShort: "0.4.0"))
        XCTAssertEqual(UpdatePolicy.launchVerdict(ownBuild: 4, targetBuild: 4, ownShort: "0.4.0"), .updated("0.4.0"))
        XCTAssertEqual(UpdatePolicy.launchVerdict(ownBuild: 5, targetBuild: 4, ownShort: "0.5.0"), .updated("0.5.0"))
        XCTAssertEqual(UpdatePolicy.launchVerdict(ownBuild: 3, targetBuild: 4, ownShort: "0.3.0"), .updateFailed)
        XCTAssertEqual(UpdatePolicy.launchVerdict(ownBuild: nil, targetBuild: 4, ownShort: "dev"), .updateFailed)
    }
    func testCopy() {
        let r = ReleaseInfo(short: "0.4.0", build: 4)
        XCTAssertEqual(UpdatePolicy.stateLine(.unknown), "")
        XCTAssertEqual(UpdatePolicy.stateLine(.upToDate), "Aktualna wersja")
        XCTAssertEqual(UpdatePolicy.stateLine(.available(r)), "Nowa wersja 0.4.0 (4)")
        XCTAssertEqual(UpdatePolicy.stateLine(.updating), "Aktualizuję… (ok. 1 min)")
        XCTAssertEqual(UpdatePolicy.stateLine(.updateFailed), "Aktualizacja nie udała się")
        XCTAssertEqual(UpdatePolicy.stateLine(.tooLong), "Aktualizacja trwa za długo")
        XCTAssertEqual(UpdatePolicy.stateLine(.updated("0.4.0")), "Zaktualizowano do 0.4.0")
        XCTAssertEqual(UpdatePolicy.stateLine(.checkFailed("brak sieci")), "Nie udało się sprawdzić: brak sieci")
        XCTAssertEqual(UpdatePolicy.footerMark(.available(r)), "NOWA WERSJA 0.4.0")
        for s in [UpdateStatus.unknown, .upToDate, .updating, .updateFailed, .tooLong, .updated("0.4.0"), .checkFailed("x")] {
            XCTAssertNil(UpdatePolicy.footerMark(s))
        }
        let std = UpdatePolicy.notification(for: r, kind: .standard)
        XCTAssertEqual(std.title, "T3 Kanban 0.4.0 jest dostępny")
        XCTAssertEqual(std.body, "Kliknij ikonę na pasku menu, żeby zaktualizować.")
        let dev = UpdatePolicy.notification(for: r, kind: .developer)
        XCTAssertEqual(dev.title, "T3 Kanban 0.4.0 jest dostępny")
        XCTAssertEqual(dev.body, "Kliknij ikonę na pasku menu, żeby przypomnieć: przebuduj z repo.")
    }
    func testConstants() {
        XCTAssertEqual(UpdatePolicy.firstDelay, 60)
        XCTAssertEqual(UpdatePolicy.interval, 86_400)
        XCTAssertEqual(UpdatePolicy.exitGrace, 30)
        XCTAssertEqual(UpdatePolicy.maxRun, 600)
        XCTAssertEqual(UpdatePolicy.logLimit, 1_048_576)
    }
}
