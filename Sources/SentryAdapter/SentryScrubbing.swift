import Foundation
import Sentry

/// Keeps query strings and fragments out of what reaches Sentry. They hold search terms, tokens and signed links,
/// and SDK 9 keeps them in network breadcrumbs, spans and failed-request events whatever `sendDefaultPii` says. The
/// SDK calls these off the main thread.
enum SentryScrubbing {
    static let urlPartKeys = ["http.query", "http.fragment"]

    static func breadcrumb(_ breadcrumb: Breadcrumb) -> Breadcrumb? {
        for key in urlPartKeys { breadcrumb.setData(value: nil, key: key) }
        breadcrumb.message = breadcrumb.message.map(stripQueries)
        return breadcrumb
    }

    static func span(_ span: any Span) -> (any Span)? {
        for key in urlPartKeys { span.removeData(key: key) }
        span.spanDescription = span.spanDescription.map(stripQueries)
        return span
    }

    static func log(_ log: SentryLog) -> SentryLog? {
        log.body = stripQueries(log.body)
        return log
    }

    static func event(_ event: Event) -> Event {
        event.request?.queryString = nil
        event.request?.fragment = nil
        event.request?.url = event.request?.url.map(stripQueries)
        // An NSError carries its failing URL (NSErrorFailingURLKey) into the exception text and the "user info"
        // context.
        event.exceptions?.forEach { exception in exception.value = exception.value.map(stripQueries) }
        if var userInfo = event.context?["user info"] {
            for (key, value) in userInfo {
                if let text = value as? String { userInfo[key] = stripQueries(text) }
            }
            event.context?["user info"] = userInfo
        }
        return event
    }

    /// A query runs to whitespace, a quote, or a comma that ends the URL in NSError text.
    private static let urlQuery = try! NSRegularExpression(pattern: #"(https?://[^\s?#"'<>]+)[?#](?:[^\s"'<>,]|,(?!\s|$))*"#)

    /// Every URL in `text` cut to its scheme, host and path.
    static func stripQueries(_ text: String) -> String {
        urlQuery.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: "$1")
    }
}

/// Limits failed-request events and trace headers to the app's own servers. SDK 9 otherwise reports a 5xx from any
/// host, such as a linked site's favicon while that site is down.
enum SentryFailedRequests {
    /// One pattern per URL's origin, so a lookalike host such as `api.example.com.evil.org` doesn't match.
    static func targets(_ urls: [URL]) -> [NSRegularExpression] {
        urls.compactMap { url in
            guard let scheme = url.scheme, let host = url.host, !host.isEmpty else { return nil }
            let origin = "\(scheme)://\(host)" + (url.port.map { ":\($0)" } ?? "")
            let pattern = "^" + NSRegularExpression.escapedPattern(for: origin) + "(?:[/?#]|$)"
            return try? NSRegularExpression(pattern: pattern, options: .caseInsensitive)
        }
    }
}

/// Drops SDK 9's known false app hang. Its tracker also reports a hang when no frame was drawn while the main thread
/// sat idle in its run loop, as when iOS stops scheduling the app around a suspension; the duration then counts the
/// time the app was frozen. Sentry won't fix this in SDK 9 (sentry-cocoa #9205, #9329). Such an event's main thread
/// holds nothing above `GSEventRunModal` but the run loop waiting in the kernel. A hang with any other code on the
/// main thread is still reported. On device, frames carry their image path but no symbol.
enum SentryAppHangFilter {
    private static let runLoopWait: Set<String> = ["CoreFoundation", "libsystem_kernel.dylib"]

    /// Drops the idle-main-thread hang and scrubs every other event.
    static func beforeSend(_ event: Event) -> Event? {
        isIdleMainThread(event) ? nil : SentryScrubbing.event(event)
    }

    static func isIdleMainThread(_ event: Event) -> Bool {
        guard let exception = event.exceptions?.first,
              exception.mechanism?.type == "AppHang",
              let frames = exception.stacktrace?.frames else { return false }
        // Oldest frame first.
        let images = frames.map { $0.package.map { ($0 as NSString).lastPathComponent } ?? "" }
        guard let runModal = images.lastIndex(of: "GraphicsServices"),
              images.last == "libsystem_kernel.dylib" else { return false }
        return images[(runModal + 1)...].allSatisfy(runLoopWait.contains)
    }
}
