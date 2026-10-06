import KernCore
import XCTest

/// Wheel: crossword fill, bonus bank, rejects, shuffle, hints, completion.
/// Words go in through the DEBUG submit field (XCUITest can't draw a path
/// through several wheel nodes); everything after the submit is production code.
final class WheelUITests: KernUITestCase {
    private var puzzle: WheelPuzzle { Oracle.wheel }

    private func openWheel() {
        launch()
        open(.wheel)
    }

    func testSubmittingGridWordFillsCrossword() {
        openWheel()
        let total = puzzle.placements.count
        XCTAssertEqual(text("wheel.wordCount").label, "0 / \(total) words")
        XCTAssertEqual(text("wheel.header.points").label, "0 of \(puzzle.parPoints) par points")
        XCTAssertEqual(element("wheel.progress").value as? String, "0 percent")

        let word = puzzle.placements[0].word
        submit(word)
        wait(text("wheel.wordCount"), label: "label == %@", "1 / \(total) words")
        let points = Scoring.points(forLength: word.count)
        wait(text("wheel.header.points"), label: "label == %@", "\(points) of \(puzzle.parPoints) par points")
        let percent = Int((min(1, Double(points) / Double(puzzle.parPoints)) * 100).rounded())
        XCTAssertEqual(element("wheel.progress").value as? String, "\(percent) percent")

        // The crossword now shows the word's letters as revealed tiles.
        let grid = element("wheel.grid")
        for letter in Set(word.uppercased()) {
            XCTAssertTrue(grid.staticTexts[String(letter)].exists, "letter \(letter) not revealed in the grid")
        }
    }

    func testBonusWordBanksAndSheetListsIt() {
        openWheel()
        let bonusChip = element("wheel.bonus")
        XCTAssertEqual(bonusChip.label, "0 bonus words")

        // Empty bank first.
        bonusChip.tap()
        assertAppears(text("bonus.sheet"))
        XCTAssertEqual(text("bonus.empty").label, "Words beyond the grid bank here.")
        app.swipeDown(velocity: .fast)
        waitGone(text("bonus.sheet"))

        let bonus = puzzle.bonusWords.sorted { ($0.count, $0) < ($1.count, $1) }[0]
        submit(bonus)
        wait(bonusChip, label: "label == %@", "1 bonus word")
        XCTAssertEqual(text("wheel.wordCount").label, "0 / \(puzzle.placements.count) words",
                       "a bonus word must not fill the crossword")

        bonusChip.tap()
        assertAppears(text("bonus.sheet"))
        let chip = button("bonus.word.\(bonus)")
        assertAppears(chip)
        XCTAssertEqual(chip.label, "\(bonus), \(Scoring.points(forLength: bonus.count)) points")
        XCTAssertFalse(text("bonus.empty").exists)

        // Each banked word opens the system dictionary.
        chip.tap()
        assertAppears(element("definition.sheet"))
    }

    func testRejectedAndDuplicateWordsLeaveCountsUnchanged() {
        openWheel()
        let total = puzzle.placements.count
        submit("zzzq")
        let word = puzzle.placements[0].word
        submit(word)
        wait(text("wheel.wordCount"), label: "label == %@", "1 / \(total) words")
        submit(word)
        let points = Scoring.points(forLength: word.count)
        // A reject or a repeat never scores.
        XCTAssertEqual(text("wheel.wordCount").label, "1 / \(total) words")
        XCTAssertEqual(text("wheel.header.points").label, "\(points) of \(puzzle.parPoints) par points")
        XCTAssertEqual(element("wheel.bonus").label, "0 bonus words")
    }

    func testShuffleKeepsLettersAndMovesThem() {
        openWheel()
        let wheel = element("wheel.letters")
        // Accessibility lists the nodes in screen order, so a shuffle shows up
        // as the same letters read in a different order.
        func readOrder() -> [String] { wheel.staticTexts.allElementsBoundByIndex.map(\.label) }
        let before = readOrder()
        XCTAssertEqual(before.sorted(), puzzle.wheelLetters.map { String($0).uppercased() }.sorted())

        button("wheel.shuffle").tap()
        let reordered = NSPredicate { _, _ in readOrder() != before }
        let expectation = XCTNSPredicateExpectation(predicate: reordered, object: nil)
        XCTAssertEqual(XCTWaiter().wait(for: [expectation], timeout: 10), .completed, "shuffle moved nothing")
        XCTAssertEqual(readOrder().sorted(), before.sorted(), "shuffle changed the letters")
    }

    func testHintDecrementsAndRunsOut() {
        openWheel()
        let hint = button("game.hint")
        XCTAssertEqual(hint.label, "Hint, 3 remaining")
        hint.tap()
        wait(hint, label: "label == %@", "Hint, 2 remaining")
        hint.tap()
        hint.tap()
        wait(hint, label: "label == %@", "Hint, 0 remaining")
        XCTAssertFalse(hint.isEnabled, "hint button still live with none left")
    }

    func testCompletingWheelShowsCardAndMarksDailySolved() {
        openWheel()
        submit(contentsOf: puzzle.placements.map(\.word))
        let card = text("complete.card")
        assertAppears(card, timeout: 15)
        XCTAssertEqual(card.label, "Puzzle complete")

        let scoreLabel = text("complete.score").label
        XCTAssertTrue(scoreLabel.hasPrefix("Final score "), "score label '\(scoreLabel)'")
        let score = String(scoreLabel.dropFirst("Final score ".count))
        XCTAssertNotNil(Int(score.filter(\.isNumber)), "score label '\(scoreLabel)'")
        // First solve on a clean install: the high score IS this score, and it's a new best.
        // (The spoken score is number-formatted, "10,979"; the stat row prints raw digits.)
        XCTAssertEqual(text("complete.highScore").label.filter(\.isNumber), score.filter(\.isNumber))
        XCTAssertTrue(text("complete.highScore.newBest").exists)
        XCTAssertNotNil(text("complete.time").label.range(of: Self.timePattern, options: .regularExpression))
        XCTAssertFalse(element("complete.parBadge").exists, "Wheel completes only at par: no badge")
        XCTAssertEqual(text("complete.detail").label, "0 bonus words")
        XCTAssertEqual(button("complete.continue").label, "Keep playing")
        XCTAssertTrue(button("complete.define").label.hasPrefix("Define "))

        button("complete.home").tap()
        let door = button("home.mode.wheel")
        assertAppears(door)
        wait(door, label: "label CONTAINS %@", "Daily solved")
        XCTAssertTrue(element("home.mode.wheel.solvedBadge").exists)
        XCTAssertFalse(button("home.mode.chain").label.contains("Daily solved"))
    }

    private func submit(contentsOf words: [String]) {
        let field = app.textFields["uitest.submit"]
        assertAppears(field)
        field.tap()
        field.typeText(words.joined(separator: " ") + "\n")
    }
}
