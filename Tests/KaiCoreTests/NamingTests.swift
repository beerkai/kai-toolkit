import XCTest
@testable import KaiCore

final class NamingTests: XCTestCase {
    private func date(_ y: Int, _ m: Int, _ d: Int) -> Date {
        Calendar.current.date(from: DateComponents(year: y, month: m, day: d, hour: 12))!
    }

    func testTokenRenderer() {
        let d = date(2026, 12, 1)
        XCTAssertEqual(TokenRenderer.render("{date:yyyyMMdd}_{Client}_{project}", values: ["client": "Kai", "project": "Reklam"], date: d),
                       "20261201_Kai_Reklam")
        XCTAssertEqual(TokenRenderer.render("C{counter:3}", values: [:], counter: 7), "C007")
        XCTAssertEqual(TokenRenderer.render("{unknown}-{counter}", values: [:]), "{unknown}-{counter}")
        XCTAssertEqual(TokenRenderer.tokens(in: "{a}_{date:yy}_{counter:2}"), ["a", "date", "counter"])
    }

    func testSanitizer() {
        XCTAssertEqual(FileNameSanitizer.sanitize("Çiğ Köfte: Reklam"), "Cig_Kofte-_Reklam")
        XCTAssertEqual(FileNameSanitizer.sanitize("Şişli İş", ascii: false), "Şişli_İş")
        XCTAssertEqual(FileNameSanitizer.sanitize("  ..gizli  "), "gizli")
        XCTAssertEqual(FileNameSanitizer.asciiFold("ğüşıöçĞÜŞİÖÇ"), "gusiocGUSIOC")
    }

    func testFileNameParts() {
        XCTAssertTrue(FileNameParts.split("klip.final.mov") == ("klip.final", "mov"))
        XCTAssertTrue(FileNameParts.split(".gizli") == (".gizli", ""))
        XCTAssertTrue(FileNameParts.split("README") == ("README", ""))
    }

    func testProjectPlan() throws {
        let plan = try ProjectPlanner.plan(template: .kaiStandard,
                                           values: ["client": "Dr. Şenol", "project": "Bal Reklamı"],
                                           date: date(2026, 12, 1))
        XCTAssertEqual(plan.rootName, "20261201_Dr._Senol_Bal_Reklami")
        XCTAssertEqual(plan.folders.first, "01_FOOTAGE")
        XCTAssertTrue(plan.folders.contains("01_FOOTAGE/A_CAM"))
        XCTAssertTrue(plan.folders.contains("05_EXPORT/FINAL"))
        // Ebeveyn çocuktan önce
        let parent = try XCTUnwrap(plan.folders.firstIndex(of: "05_EXPORT"))
        let child = try XCTUnwrap(plan.folders.firstIndex(of: "05_EXPORT/FINAL"))
        XCTAssertLessThan(parent, child)
    }

    func testProjectPlanDuplicateFolder() {
        let t = ProjectTemplate(id: "t", name: "t", rootPattern: "x", folders: [FolderNode("A"), FolderNode("a")])
        XCTAssertThrowsError(try ProjectPlanner.plan(template: t, values: [:], date: Date()))
    }

    func testRenamePlan() {
        let inputs = ["A001C002.MOV", "A001C003.MOV", "notes.txt"].map { RenameInput(originalName: $0, date: date(2026, 12, 1)) }
        let items = RenamePlanner.plan(inputs, options: RenameOptions(pattern: "{project}_S{scene}_{counter:3}",
                                                                      values: ["project": "Bal", "scene": "04"],
                                                                      lowercaseExtension: true))
        XCTAssertEqual(items.map(\.newName), ["Bal_S04_001.mov", "Bal_S04_002.mov", "Bal_S04_003.txt"])
        XCTAssertFalse(RenamePlanner.hasConflicts(items))
    }

    func testRenameConflicts() {
        let inputs = ["a.mov", "b.mov"].map { RenameInput(originalName: $0) }
        let dup = RenamePlanner.plan(inputs, options: RenameOptions(pattern: "same"))
        XCTAssertEqual(dup.map(\.conflict), [.duplicateInPlan, .duplicateInPlan])

        let onDisk = RenamePlanner.plan([RenameInput(originalName: "a.mov")],
                                        options: RenameOptions(pattern: "taken"), otherNamesInFolder: ["Taken.mov"])
        XCTAssertEqual(onDisk.first?.conflict, .existsOnDisk)

        let empty = RenamePlanner.plan([RenameInput(originalName: "a.mov")],
                                       options: RenameOptions(pattern: "{project}", values: ["project": ""]))
        XCTAssertEqual(empty.first?.conflict, .emptyName)
    }

    /// a→b, b→a takası iki aşamada güvenle yapılabilmeli.
    func testTwoPhaseSwap() {
        let items = [RenameItem(originalName: "a", newName: "b", conflict: nil),
                     RenameItem(originalName: "b", newName: "a", conflict: nil),
                     RenameItem(originalName: "c", newName: "c", conflict: nil)]
        let steps = RenamePlanner.twoPhaseSteps(items, tempPrefix: "~")
        XCTAssertEqual(steps.map { "\($0.from)>\($0.to)" }, ["a>~0", "b>~1", "~0>b", "~1>a"])
    }
}
