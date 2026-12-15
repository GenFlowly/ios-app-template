import Foundation
import Sentry
import Testing
@testable import SentryAdapter

@Suite("Scrubbing")
struct ScrubbingTests {
    @Test func breadcrumbsLoseTheQueryAndKeepTheRest() throws {
        let breadcrumb = Breadcrumb(level: .info, category: "http")
        breadcrumb.setData(value: "https://api.example.test/api/search", key: "url")
        breadcrumb.setData(value: "q=private%20words&types=chat", key: "http.query")
        breadcrumb.setData(value: "top", key: "http.fragment")
        breadcrumb.message = "GET https://api.example.test/api/search?q=private%20words"
        let scrubbed = try #require(SentryScrubbing.breadcrumb(breadcrumb))
        #expect(scrubbed.data?["url"] as? String == "https://api.example.test/api/search")
        #expect(scrubbed.data?["http.query"] == nil)
        #expect(scrubbed.data?["http.fragment"] == nil)
        #expect(scrubbed.message == "GET https://api.example.test/api/search")
    }

    @Test func aBreadcrumbWithoutDataOrMessageIsKept() throws {
        let breadcrumb = Breadcrumb(level: .info, category: "navigation")
        let scrubbed = try #require(SentryScrubbing.breadcrumb(breadcrumb))
        #expect(scrubbed.message == nil)
        #expect(scrubbed.category == "navigation")
    }

    @Test func failedRequestEventsLoseTheQuery() throws {
        let event = Event(level: .error)
        let request = SentryRequest()
        request.url = "https://api.example.test/api/search"
        request.queryString = "q=private%20words"
        request.fragment = "top"
        event.request = request
        let scrubbed = SentryScrubbing.event(event)
        #expect(scrubbed.request?.url == "https://api.example.test/api/search")
        #expect(scrubbed.request?.queryString == nil)
        #expect(scrubbed.request?.fragment == nil)
    }

    @Test func aRequestURLThatStillHoldsAQueryLosesIt() throws {
        let event = Event(level: .error)
        let request = SentryRequest()
        request.url = "https://api.example.test/api/search?q=private"
        event.request = request
        #expect(SentryScrubbing.event(event).request?.url == "https://api.example.test/api/search")
    }

    @Test func anErrorsFailingURLLosesItsQueryInTheTextAndUserInfo() throws {
        let failing = "https://api.example.test/api/v1/runs/run_1/stream?conversationId=8b98d27e&fromSeq=0"
        let event = Event(level: .error)
        let exception = Exception(value: "Error Domain=NSURLErrorDomain Code=-1005 NSErrorFailingURLKey=\(failing), x=1", type: "NSURLErrorDomain")
        event.exceptions = [exception]
        event.context = ["user info": ["NSErrorFailingURLKey": failing, "NSErrorFailingURLStringKey": failing, "_kCFStreamErrorCodeKey": 53]]
        let scrubbed = SentryScrubbing.event(event)
        let path = "https://api.example.test/api/v1/runs/run_1/stream"
        #expect(scrubbed.exceptions?.first?.value == "Error Domain=NSURLErrorDomain Code=-1005 NSErrorFailingURLKey=\(path), x=1")
        #expect(scrubbed.context?["user info"]?["NSErrorFailingURLKey"] as? String == path)
        #expect(scrubbed.context?["user info"]?["NSErrorFailingURLStringKey"] as? String == path)
        #expect(scrubbed.context?["user info"]?["_kCFStreamErrorCodeKey"] as? Int == 53)
    }

    @Test func anEventWithNothingToScrubIsKept() throws {
        let event = Event(level: .warning)
        #expect(SentryScrubbing.event(event) === event)
    }

    @Test func signedLinksLoseTheirSignature() {
        let signed = "PUT https://bucket.s3.amazonaws.com/a/b.png?X-Amz-Credential=AKIA123&X-Amz-Signature=abc failed"
        #expect(SentryScrubbing.stripQueries(signed) == "PUT https://bucket.s3.amazonaws.com/a/b.png failed")
    }

    @Test func fragmentsAndQuotedURLsAreCutToo() {
        #expect(SentryScrubbing.stripQueries("open \"https://example.test/a#token=1\" now") == "open \"https://example.test/a\" now")
        #expect(SentryScrubbing.stripQueries("https://example.test/a?x=1,y=2, then") == "https://example.test/a, then")
        #expect(SentryScrubbing.stripQueries("no links here") == "no links here")
    }

    @Test func logLinesLoseTheQuery() throws {
        let log = SentryLog(level: .info, body: "fetched https://api.example.test/inbox?cursor=abc in 20 ms")
        #expect(try #require(SentryScrubbing.log(log)).body == "fetched https://api.example.test/inbox in 20 ms")
    }
}

@Suite("Failed-request targets")
struct FailedRequestTargetTests {
    private static let targets = SentryFailedRequests.targets([
        URL(string: "https://api.example.test")!,
        URL(string: "http://localhost:8080")!,
        URL(string: "https://abc123.execute-api.us-east-1.amazonaws.com/support")!,
    ])

    private static func reported(_ url: String) -> Bool {
        targets.contains { $0.firstMatch(in: url, range: NSRange(url.startIndex..., in: url)) != nil }
    }

    @Test func theAppsServersFailuresAreReported() {
        #expect(Self.reported("https://api.example.test/api/v1/onboard"))
        #expect(Self.reported("https://API.example.test/api/v1/onboard"))
        #expect(Self.reported("https://api.example.test"))
        #expect(Self.reported("https://api.example.test?x=1"))
        #expect(Self.reported("http://localhost:8080/api/v1/runs/run_1/stream"))
        #expect(Self.reported("https://abc123.execute-api.us-east-1.amazonaws.com/support"))
    }

    @Test func otherSitesFailuresAreNot() {
        #expect(!Self.reported("https://other.test/favicon.ico"))
        #expect(!Self.reported("https://api.example.test.evil.test/favicon.ico"))
        #expect(!Self.reported("https://evil.test/?next=https://api.example.test/"))
        #expect(!Self.reported("http://localhost:80801/api"))
        #expect(!Self.reported("http://localhost/api"))
        #expect(!Self.reported("http://api.example.test/api/v1/onboard"))
    }

    @Test func aURLWithoutAHostIsSkipped() {
        #expect(SentryFailedRequests.targets([URL(string: "file:///tmp/x")!, URL(string: "api.example.test")!]).isEmpty)
        #expect(SentryFailedRequests.targets([]).isEmpty)
    }
}

@Suite("App hang filter")
struct AppHangFilterTests {
    private static let app = "/private/var/containers/Bundle/Application/B3BEE6B3/Example.app/Example"
    private static let swiftUI = "/System/Library/Frameworks/SwiftUI.framework/SwiftUI"
    private static let uiKit = "/System/Library/PrivateFrameworks/UIKitCore.framework/UIKitCore"
    private static let graphicsServices = "/System/Library/PrivateFrameworks/GraphicsServices.framework/GraphicsServices"
    private static let coreFoundation = "/System/Library/Frameworks/CoreFoundation.framework/CoreFoundation"
    private static let kernel = "/usr/lib/system/libsystem_kernel.dylib"

    /// Oldest first, from `start` to `GSEventRunModal`.
    private static let mainRunLoop = ["/usr/lib/dyld", app, app, swiftUI, swiftUI, swiftUI, uiKit, graphicsServices]

    /// The main thread of an iPhone app hang report that waited for input the whole time.
    private static let waitingForInput = mainRunLoop + [coreFoundation, coreFoundation, coreFoundation, kernel, kernel, kernel, kernel]

    static func appHang(_ images: [String], type: String = "App Hang Fully Blocked", mechanism: String = "AppHang") -> Event {
        let exception = Exception(value: "App hanging between 155.4 and 156.2 seconds.", type: type)
        exception.mechanism = Mechanism(type: mechanism)
        exception.stacktrace = SentryStacktrace(frames: images.map { image in
            let frame = Frame()
            frame.package = image
            return frame
        }, registers: [:])
        let event = Event(level: .error)
        event.exceptions = [exception]
        return event
    }

    static var idleHang: Event { appHang(waitingForInput) }
    static var realHang: Event { appHang(mainRunLoop + [coreFoundation, app, kernel]) }

    @Test func aHangWhileTheRunLoopWaitsForInputIsDropped() {
        #expect(SentryAppHangFilter.isIdleMainThread(Self.appHang(Self.waitingForInput)))
        #expect(SentryAppHangFilter.isIdleMainThread(Self.appHang(Self.waitingForInput, type: "App Hang Non Fully Blocked")))
        #expect(SentryAppHangFilter.isIdleMainThread(Self.appHang(Self.waitingForInput, type: "Fatal App Hang Fully Blocked")))
    }

    @Test func simulatorImagePathsMatchToo() {
        let runtime = "/Library/Developer/CoreSimulator/Volumes/iOS_23F77/Library/Developer/CoreSimulator/Profiles/Runtimes/iOS 26.5.simruntime/Contents/Resources/RuntimeRoot"
        let images = Self.waitingForInput.map { $0.hasPrefix("/System") || $0.hasPrefix("/usr") ? runtime + $0 : $0 }
        #expect(SentryAppHangFilter.isIdleMainThread(Self.appHang(images)))
    }

    @Test func aHangInAppCodeIsKept() {
        let swiftData = "/System/Library/Frameworks/SwiftData.framework/SwiftData"
        let images = Self.mainRunLoop + [Self.coreFoundation, Self.coreFoundation, Self.uiKit, Self.swiftUI, Self.app, swiftData, Self.kernel]
        #expect(!SentryAppHangFilter.isIdleMainThread(Self.appHang(images)))
    }

    @Test func aHangInSystemCodeAboveTheRunLoopIsKept() {
        let quartzCore = "/System/Library/Frameworks/QuartzCore.framework/QuartzCore"
        let images = Self.mainRunLoop + [Self.coreFoundation, Self.coreFoundation, quartzCore, Self.kernel]
        #expect(!SentryAppHangFilter.isIdleMainThread(Self.appHang(images)))
    }

    @Test func aNestedRunLoopInAppCodeIsKept() {
        let images = Self.mainRunLoop + [Self.coreFoundation, Self.app, Self.coreFoundation, Self.coreFoundation, Self.kernel]
        #expect(!SentryAppHangFilter.isIdleMainThread(Self.appHang(images)))
    }

    @Test func beforeSendDropsOnlyTheIdleHangAndStillScrubs() throws {
        #expect(SentryAppHangFilter.beforeSend(Self.idleHang) == nil)
        let real = Self.realHang
        #expect(SentryAppHangFilter.beforeSend(real) === real)
        let failedRequest = Event(level: .error)
        let request = SentryRequest()
        request.queryString = "q=private%20words"
        failedRequest.request = request
        #expect(try #require(SentryAppHangFilter.beforeSend(failedRequest)).request?.queryString == nil)
    }

    @Test func otherEventsAreKept() {
        #expect(!SentryAppHangFilter.isIdleMainThread(Self.appHang(Self.waitingForInput, type: "EXC_BAD_ACCESS", mechanism: "mach")))
        #expect(!SentryAppHangFilter.isIdleMainThread(Self.appHang([])))
        #expect(!SentryAppHangFilter.isIdleMainThread(Self.appHang(Array(Self.waitingForInput.dropLast(4)))))
        #expect(!SentryAppHangFilter.isIdleMainThread(Event(level: .error)))
    }
}
