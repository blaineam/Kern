import KernCore
import XCTest
import StoreKitTest

/// The day every UI test plays. The app generates its daily boards for this
/// day under `-UITestDay`, and `Oracle` computes the very same boards here
/// with the same engine, so tests know the words without reading the screen.
/// 2027-03-10 was picked because its Chain board has straight-line words a
/// single XCUITest drag can trace ("two" on the anti-diagonal).
enum Pinned {
    static let dayArgument = "2027-03-10"
    static var date: Date {
        Calendar.current.date(from: DateComponents(year: 2027, month: 3, day: 10, hour: 12))!
    }
}

/// The pinned day's boards, computed with KernCore exactly as the app does.
enum Oracle {
    static let dictionary: WordDictionary = {
        do { return try WordDictionary() } catch { fatalError("KernCore dictionary failed to load: \(error)") }
    }()
    static let wheel: WheelPuzzle = Daily.board(mode: .wheel, day: Pinned.date, dictionary: dictionary).wheel!
    static let search: SearchPuzzle = Daily.board(mode: .search, day: Pinned.date, dictionary: dictionary).search!
    static let chain: ChainPuzzle = Daily.board(mode: .chain, day: Pinned.date, dictionary: dictionary).chain!

    /// Chain words in a stable order: shortest first, then alphabetical.
    static var chainWords: [String] {
        chain.allWords.sorted { ($0.count, $0) < ($1.count, $1) }
    }

    /// A Chain word whose tile path is one straight line, with its path.
    static var straightChainWord: (word: String, path: [Int])? {
        let size = chain.size
        for word in chainWords {
            guard let path = chain.path(for: word), path.count >= 3 else { continue }
            let dr = path[1] / size - path[0] / size
            let dc = path[1] % size - path[0] % size
            let straight = zip(path, path.dropFirst()).allSatisfy {
                $1 / size - $0 / size == dr && $1 % size - $0 % size == dc
            }
            if straight { return (word, path) }
        }
        return nil
    }

    /// Search placements in a stable order: alphabetical (the chip order).
    static var searchPlacements: [SearchPuzzle.Placement] {
        search.placements.sorted { $0.word < $1.word }
    }
}

/// Shared launch + wait helpers. Each test gets a fresh launch with wiped,
/// seeded state (`-UITestMode`), so tests never depend on one another.
@MainActor
class KernUITestCase: XCTestCase {

    /// The scheme's StoreKit configuration applies to Run only, so each UI test opens the local store itself.
    private var store: SKTestSession?

    private func openStore() {
        do {
            let session = try SKTestSession(configurationFileNamed: "Kern")
            session.resetToDefaultState()
            session.disableDialogs = true
            session.clearTransactions()
            store = session
        } catch { XCTFail("the local store did not open: \(error)") }
    }
    var app: XCUIApplication!

    var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    override func setUpWithError() throws {
        openStore()
        continueAfterFailure = false
    }

    override func tearDownWithError() throws {
        if isPad { XCUIDevice.shared.orientation = .portrait }
        app?.terminate()
        app = nil
    }

    /// Launches Kern in UI-test mode on the pinned day, ocean world, English.
    @discardableResult
    func launch(
        keepState: Bool = false,
        tutorialsSeen: Bool = true,
        extra: [String] = []
    ) -> XCUIApplication {
        let app = XCUIApplication()
        var args = [
            "-UITestMode",
            "-UITestDay", Pinned.dayArgument,
            "-KernWorld", "ocean",
            "-AppleLanguages", "(en)",
            "-AppleLocale", "en_US",
        ]
        if keepState { args.append("-UITestKeepState") }
        if tutorialsSeen { args.append("-UITestTutorialsSeen") }
        app.launchArguments = args + extra
        app.launch()
        self.app = app
        assertAppears(element("home.mode.wheel"), timeout: 20)
        return app
    }

    /// Any element by accessibility identifier.
    func element(_ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    func button(_ id: String) -> XCUIElement {
        app.buttons.matching(identifier: id).firstMatch
    }

    func text(_ id: String) -> XCUIElement {
        app.staticTexts.matching(identifier: id).firstMatch
    }

    /// Waits until `element`'s label satisfies `format` (an NSPredicate on `label`).
    func wait(
        _ element: XCUIElement, label format: String, _ args: CVarArg...,
        timeout: TimeInterval = 10, file: StaticString = #filePath, line: UInt = #line
    ) {
        let predicate = NSPredicate(format: format, argumentArray: args)
        // Fast path: XCTWaiter's first poll is a full second away.
        if element.exists, predicate.evaluate(with: element) { return }
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: element)
        let result = XCTWaiter().wait(for: [expectation], timeout: timeout)
        XCTAssertEqual(
            result, .completed,
            "label of \(element) never matched \(predicate) — last: '\(element.exists ? element.label : "<missing>")'",
            file: file, line: line)
    }

    func waitGone(
        _ element: XCUIElement, timeout: TimeInterval = 10,
        file: StaticString = #filePath, line: UInt = #line
    ) {
        if !element.exists { return }
        let expectation = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == false"), object: element)
        XCTAssertEqual(XCTWaiter().wait(for: [expectation], timeout: timeout), .completed,
                       "\(element) is still on screen", file: file, line: line)
    }

    func assertAppears(
        _ element: XCUIElement, timeout: TimeInterval = 10,
        file: StaticString = #filePath, line: UInt = #line
    ) {
        if element.exists { return }
        XCTAssertTrue(element.waitForExistence(timeout: timeout),
                      "\(element) never appeared", file: file, line: line)
    }

    // MARK: - Navigation

    /// Opens a mode from the home menu and waits for its board.
    func open(_ mode: GameMode) {
        let modeButton = button("home.mode.\(mode.rawValue)")
        assertAppears(modeButton)
        modeButton.tap()
        assertAppears(boardMarker(mode), timeout: 20)
    }

    /// The element whose presence means a mode's board finished generating.
    func boardMarker(_ mode: GameMode) -> XCUIElement {
        switch mode {
        case .wheel: text("wheel.wordCount")
        case .search: text("search.foundCount")
        case .chain: text("chain.foundCount")
        }
    }

    /// Back to the home menu through the navigation bar.
    func goHome() {
        let back = app.navigationBars.buttons.element(boundBy: 0)
        assertAppears(back)
        back.tap()
        assertAppears(button("home.mode.wheel"))
    }

    /// Types words into the DEBUG submit field (Wheel and Chain), which runs
    /// them through the view's own submit path one at a time.
    func submit(_ words: String...) {
        let field = app.textFields["uitest.submit"]
        assertAppears(field)
        field.tap()
        field.typeText(words.joined(separator: " ") + "\n")
    }

    /// A point inside `element`, in its own coordinate space (points from its top-left).
    func point(in element: XCUIElement, x: CGFloat, y: CGFloat) -> XCUICoordinate {
        element.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: x, dy: y))
    }

    /// Waits until `element` reads the same frame on two consecutive polls,
    /// e.g. after a rotation, so a tap isn't aimed at where it used to be.
    func waitUntilSettled(_ element: XCUIElement, timeout: TimeInterval = 10) {
        var last = CGRect.null
        let settled = NSPredicate { _, _ in
            let now = element.frame
            defer { last = now }
            return now == last && !now.isEmpty
        }
        let expectation = XCTNSPredicateExpectation(predicate: settled, object: nil)
        XCTAssertEqual(XCTWaiter().wait(for: [expectation], timeout: timeout), .completed,
                       "\(element) never stopped moving")
    }

    /// Labels of every static text under `element`, in tree order, read from one
    /// snapshot (querying 64 grid letters one by one costs ~25 s).
    func textLabels(under element: XCUIElement) -> [String] {
        guard let root = try? element.snapshot() else { return [] }
        var labels: [String] = []
        func walk(_ node: XCUIElementSnapshot) {
            for child in node.children {
                if child.elementType == .staticText { labels.append(child.label) }
                walk(child)
            }
        }
        walk(root)
        return labels
    }

    /// A real finger drag: press, drag, hold, release.
    func drag(from start: XCUICoordinate, to end: XCUICoordinate) {
        start.press(forDuration: 0.15, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.15)
    }

    static let timePattern = "^[0-9]+:[0-9]{2}$"
}
