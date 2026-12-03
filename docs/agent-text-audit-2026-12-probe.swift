// The driver appends these tests to the historical TabCommandTests in its probe worktree.
extension TabCommandTests {
    func testAuditPopup() async throws {
        let url = URL(string: "https://example.com")!
        let parent = Tab(urlString: url.absoluteString, title: "Parent", engineID: .webKit)
        try await withTestAppEngines(SessionSnapshot(windows: [WindowRecord(selectedTabID: parent.id, tabs: [parent])])) { app, _, automatic in
            XCTAssertTrue(app.preferences.setDefaultEngine(automatic.id))
            let window = try XCTUnwrap(app.windows.first)
            window.select(parent.id)
            let opener = try XCTUnwrap(window.selectedPage)
            for foreground in [false, true] {
                let child = TestPage(tabID: UUID(), contextID: opener.contextID)
                XCTAssertTrue(opener.events.onCreatePage?(child, foreground) == true)
                child.events.onChange?(child.tabID, url.absoluteString, "Child")
                let tab = try XCTUnwrap(window.record.tabs.first { $0.id == child.tabID })
                XCTAssertEqual(tab.engineID, .webKit)
                XCTAssertEqual(window.engineChoice(for: tab), .webKit)
                XCTAssertTrue(window.engineChoices(for: tab).contains { $0.id == .webKit })
                XCTAssertNil(tab.engineOverride)
                XCTAssertNil(app.preferences.engineRule(for: url))
                XCTAssertEqual(app.preferences.defaultEngine, automatic.id)
            }
        }
    }

    func testAuditAutomaticAndExplicit() async throws {
        let url = URL(string: "https://sub.example.com/")!
        try await withTestAppEngines(SessionSnapshot(windows: [WindowRecord()])) { app, _, automatic in
            XCTAssertTrue(app.preferences.setDefaultEngine(automatic.id))
            let window = try XCTUnwrap(app.windows.first)
            var tab = Tab(urlString: url.absoluteString, title: "Page", engineID: automatic.id)
            XCTAssertNil(window.engineChoice(for: tab))
            tab.engineID = .webKit
            XCTAssertEqual(window.engineChoice(for: tab), .webKit)
            XCTAssertTrue(app.preferences.setEngineRule(for: URL(string: "https://example.com/")!, engineID: automatic.id))
            XCTAssertEqual(window.engineChoice(for: tab), automatic.id)
            tab.engineOverride = .webKit
            XCTAssertEqual(window.engineChoice(for: tab), .webKit)
        }
    }

    func testAuditPrivateAndFast() async throws {
        let url = URL(string: "https://example.com/")!
        try await withTestAppEngines(SessionSnapshot(windows: [WindowRecord()])) { app, _, automatic in
            XCTAssertTrue(app.preferences.setEngineRule(for: url, engineID: automatic.id))
            let window = app.newWindow(isPrivate: true, url: url)
            var tab = Tab(urlString: url.absoluteString, title: "Page", engineID: automatic.id)
            XCTAssertNil(window.engineChoice(for: tab))
            tab.engineID = .webKit
            XCTAssertEqual(window.engineChoice(for: tab), .webKit)
            tab.engineOverride = .webKit
            XCTAssertEqual(window.engineChoice(for: tab), .webKit)
            XCTAssertEqual(app.preferences.engineRule(for: url), automatic.id)
        }
        try await withTestApp(SessionSnapshot(windows: [WindowRecord()])) { app, _ in
            XCTAssertTrue(app.preferences.setDefaultEngine(.chromium))
            let window = try XCTUnwrap(app.windows.first)
            var tab = Tab(urlString: url.absoluteString, title: "Page", engineID: .webKit)
            XCTAssertNil(window.engineChoice(for: tab))
            tab.engineOverride = .chromium
            XCTAssertEqual(window.engineChoice(for: tab), .chromium)
            XCTAssertTrue(window.engineChoices(for: tab).contains { $0.id == .chromium })
            XCTAssertEqual(app.preferences.defaultEngine, .chromium)
        }
    }
}
