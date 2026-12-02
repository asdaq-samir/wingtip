import Foundation

/// The servers' answers from recordings, for the UI tests alone: with the
/// app launched with `-uitest-recorded <dir>` (WingtipUITests' launch
/// helper, its Recorded folder), every request the app makes is answered
/// from `<dir>/index.json` and never reaches a network, so a UI test runs
/// in the same seconds on CI and on the Mac whether or not a server is up
/// (the web's recorded planner answers, apps/web/e2e/recorded, are the
/// model). A pilot's app is never launched with the argument, so `book` is
/// nil and nothing here is installed. Recorded by scripts/dev/record-ios.py
/// from the live stack.
///
/// A planner or gateway call (`/api/…`) with no recording is answered 599
/// with the path in its detail; a chart tile is answered with the one
/// recorded tile (a `prefix` entry), and another site (`quiet`) 404, as
/// with no signal. Every
/// request with no recording is written to `-uitest-recorded-misses
/// <file>` as a line of JSON (Miss), which the test reads after and fails
/// on unless it is quiet, naming its path, and record-ios.py records from.
/// With `-uitest-recorded-from <base>` (record-ios.py's `--discover`) a
/// miss is asked of that server instead, so one run walks a whole flow and
/// lists every call it makes.
public nonisolated final class RecordedAnswers: URLProtocol {
    /// One recorded answer, matched by its method, its path as the gateway
    /// serves it (`/api/planner/…`), and each query member it names.
    public struct Answer: Codable, Sendable, Equatable {
        public var method: String
        public var path: String
        /// Members the request's query must hold, with these values; the
        /// rest of its query (a time, a position, the map's box) is not
        /// compared, so an iPad's box finds the iPhone's recording.
        public var query: [String: String]?
        public var status: Int
        /// The generated model the body is typed against
        /// (RecordedAnswersTests decodes it with that type).
        public var type: String?
        /// The body's file beside the index, JSON or a stream of lines.
        public var body: String?
        public var contentType: String?
        /// The path is a prefix: every request under it takes this answer.
        /// The chart's tiles alone (one real sectional tile for every
        /// address), so the chart is drawn over Apple's map, its labels
        /// under it, the same on every run, as a pilot sees it, where a
        /// 404 left Apple's live map and its labels showing.
        public var prefix: Bool?
    }

    /// A request, as the misses file keeps it: one with no recording, or
    /// (`answered`) one answered, for the run's log.
    public struct Miss: Codable, Sendable, Equatable {
        public var method: String
        public var path: String
        public var query: String?
        /// A POST's body, as sent.
        public var body: String?
        /// Not a call to record (a chart tile, another site):
        /// answered 404, and no test fails on it.
        public var quiet: Bool?
        /// Answered from a recording, with this status: the run's log of
        /// asks, which fails nothing.
        public var answered: Int?
    }

    /// A request answered 404 when unrecorded, failing nothing: anything
    /// but the servers' calls, and the chart's tiles, which the map goes
    /// without as it does with no signal (thousands of them, where a plate's
    /// picture or a field's diagram is one, recorded like any answer).
    public static func quiet(_ path: String) -> Bool {
        !path.hasPrefix("/api/") || path.contains("/chart-tile/")
    }

    /// The recordings the app was launched with, or nil (every pilot's run).
    public static let book: Book? = {
        let defaults = UserDefaults.standard
        guard let dir = defaults.string(forKey: "uitest-recorded"), !dir.isEmpty else { return nil }
        return Book(dir: URL(fileURLWithPath: dir), misses: defaults.string(forKey: "uitest-recorded-misses").map { URL(fileURLWithPath: $0) },
                    from: defaults.string(forKey: "uitest-recorded-from").flatMap(URL.init(string:)))
    }()

    /// The index and where the bodies and the misses go.
    public struct Book: Sendable {
        public let dir: URL
        public let answers: [Answer]
        public let misses: URL?
        /// The server a miss is asked of while discovering, or nil.
        public let from: URL?

        public init(dir: URL, misses: URL?, from: URL? = nil) {
            let index = (try? Data(contentsOf: dir.appendingPathComponent("index.json"))) ?? Data("[]".utf8)
            self.init(dir: dir, answers: (try? JSONDecoder().decode([Answer].self, from: index)) ?? [], misses: misses, from: from)
        }

        public init(dir: URL, answers: [Answer], misses: URL? = nil, from: URL? = nil) {
            self.dir = dir
            self.answers = answers
            self.misses = misses
            self.from = from
        }

        /// The first recording the request matches.
        public func answer(method: String, url: URL) -> Answer? {
            let parts = URLComponents(url: url, resolvingAgainstBaseURL: false)
            let asked = Dictionary((parts?.queryItems ?? []).map { ($0.name, $0.value ?? "") }, uniquingKeysWith: { first, _ in first })
            return answers.first { answer in
                answer.method == method && (answer.prefix == true ? url.path.hasPrefix(answer.path) : answer.path == url.path)
                    && (answer.query ?? [:]).allSatisfy { asked[$0.key] == $0.value }
            }
        }

        /// A call with no recording, kept for the test to fail on.
        func missed(_ miss: Miss) {
            guard let misses, var data = try? JSONEncoder().encode(miss) else { return }
            data.append(Data("\n".utf8))
            if let handle = try? FileHandle(forWritingTo: misses) {
                handle.seekToEndOfFile()
                handle.write(data)
                try? handle.close()
            } else {
                try? data.write(to: misses)
            }
        }
    }

    /// Put in place before any server is asked (WingtipApp's init): the
    /// shared session's; Gateway.configuration adds it to every session
    /// the servers' clients make.
    public static func installIfAsked() {
        guard book != nil else { return }
        _ = URLProtocol.registerClass(RecordedAnswers.self)
    }

    override public class func canInit(with request: URLRequest) -> Bool { book != nil }

    override public class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override public func startLoading() {
        guard let book = Self.book, let url = request.url else { return }
        let method = request.httpMethod ?? "GET"
        if let answer = book.answer(method: method, url: url) {
            let body = answer.body.flatMap { try? Data(contentsOf: book.dir.appendingPathComponent($0)) } ?? Data()
            // Its log of asks, as the browser specs keep one.
            book.missed(Miss(method: method, path: url.path, query: url.query, answered: answer.status))
            reply(url, status: answer.status, type: answer.contentType ?? "application/json", body: body)
            return
        }
        let sent = request.httpBody ?? request.httpBodyStream.map(Self.read)
        let quiet = Self.quiet(url.path)
        book.missed(Miss(method: method, path: url.path, query: url.query, body: sent.map { String(decoding: $0, as: UTF8.self) },
                         quiet: quiet ? true : nil))
        guard !quiet else { return reply(url, status: 404, type: "text/plain", body: Data()) }
        if let from = book.from { return discover(from: from, method: method, url: url, body: sent) }
        let detail = (try? JSONEncoder().encode(["detail": "no recording for \(method) \(url.path)"])) ?? Data()
        reply(url, status: 599, type: "application/json", body: detail)
    }

    override public func stopLoading() {}

    private func reply(_ url: URL, status: Int, type: String, body: Data) {
        let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1",
                                       headerFields: ["Content-Type": type, "Cache-Control": "no-store"])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: body)
        client?.urlProtocolDidFinishLoading(self)
    }

    /// A miss asked of the live stack, signed out, its CSRF token fetched
    /// first, so the flow goes on to its next call.
    private func discover(from: URL, method: String, url: URL, body: Data?) {
        var parts = URLComponents(url: from, resolvingAgainstBaseURL: false)!
        parts.path = url.path
        parts.percentEncodedQuery = url.query
        var ask = URLRequest(url: parts.url!, timeoutInterval: 300)
        ask.httpMethod = method
        ask.httpBody = body
        ask.setValue(request.value(forHTTPHeaderField: "Content-Type"), forHTTPHeaderField: "Content-Type")
        let session = Self.discovery, unsigned = ask
        // URLProtocol is not Sendable; its client is called back from the
        // session's queue, as URLSession calls a protocol's own loads.
        nonisolated(unsafe) let loading = self
        let send: @Sendable (String?) -> Void = { token in
            var signed = unsigned
            signed.setValue(token, forHTTPHeaderField: "X-XSRF-TOKEN")
            session.dataTask(with: signed) { data, response, _ in
                let http = response as? HTTPURLResponse
                loading.reply(url, status: http?.statusCode ?? 599, type: http?.value(forHTTPHeaderField: "Content-Type") ?? "application/json",
                           body: data ?? Data())
            }.resume()
        }
        guard method != "GET", let me = URL(string: "/api/me", relativeTo: from) else { return send(nil) }
        session.dataTask(with: me) { _, _, _ in
            send(session.configuration.httpCookieStorage?.cookies(for: from)?.first { $0.name == "XSRF-TOKEN" }?.value)
        }.resume()
    }

    private static let discovery = URLSession(configuration: .ephemeral)

    private static func read(_ stream: InputStream) -> Data {
        var data = Data()
        stream.open()
        defer { stream.close() }
        var buffer = [UInt8](repeating: 0, count: 1 << 14)
        while stream.hasBytesAvailable {
            let count = stream.read(&buffer, maxLength: buffer.count)
            if count <= 0 { break }
            data.append(buffer, count: count)
        }
        return data
    }
}
