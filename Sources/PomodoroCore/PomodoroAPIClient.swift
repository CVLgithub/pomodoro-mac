import Foundation

public enum APIError: Error, LocalizedError, Equatable {
    case missingUserId
    case invalidURL(String)
    case httpStatus(Int, String)
    case network(String)
    case decoding(String)

    public var errorDescription: String? {
        switch self {
        case .missingUserId:
            return "Keine Benutzer-ID (UUID) eingerichtet. Bitte unter Einstellungen › Verbindung eintragen."
        case .invalidURL(let url):
            return "Ungültige Server-Adresse: \(url)"
        case .httpStatus(let code, let body):
            return body.isEmpty ? "Server antwortete mit HTTP \(code)." : body
        case .network(let msg):
            return "Verbindungsfehler: \(msg)"
        case .decoding(let msg):
            return "Antwort konnte nicht gelesen werden: \(msg)"
        }
    }
}

public protocol HTTPTransport {
    func send(_ request: URLRequest, completion: @escaping (Result<(statusCode: Int, data: Data), Error>) -> Void)
}

public final class URLSessionHTTPTransport: HTTPTransport {
    private let session: URLSession

    public init(timeoutInterval: TimeInterval = 12) {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = timeoutInterval
        config.timeoutIntervalForResource = timeoutInterval
        config.urlCache = nil
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        self.session = URLSession(configuration: config)
    }

    public func send(_ request: URLRequest, completion: @escaping (Result<(statusCode: Int, data: Data), Error>) -> Void) {
        let task = session.dataTask(with: request) { data, response, error in
            if let error = error {
                completion(.failure(error))
                return
            }
            guard let http = response as? HTTPURLResponse else {
                completion(.failure(APIError.network("Keine HTTP-Antwort erhalten.")))
                return
            }
            completion(.success((http.statusCode, data ?? Data())))
        }
        task.resume()
    }
}

/// Callback-based HTTP client (Catalina-safe, zero Swift Concurrency) matching `API_REQUESTS.md`.
public final class PomodoroAPIClient {
    private let transport: HTTPTransport
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    public init(transport: HTTPTransport = URLSessionHTTPTransport()) {
        self.transport = transport
    }

    private func makeRequest(
        baseURL: String,
        endpoint: String,
        method: String,
        userId: String,
        body: Data? = nil
    ) throws -> URLRequest {
        let cleanUserId = userId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanUserId.isEmpty else { throw APIError.missingUserId }
        let trimmedBase = baseURL.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard let url = URL(string: "\(trimmedBase)\(endpoint)"),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https" else {
            throw APIError.invalidURL(baseURL)
        }
        var req = URLRequest(url: url)
        req.httpMethod = method
        req.setValue(cleanUserId, forHTTPHeaderField: "X-User-Id")
        if let body = body {
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = body
        }
        return req
    }

    public func fetchEntries(
        baseURL: String,
        userId: String,
        completion: @escaping (Result<EntriesResponse, APIError>) -> Void
    ) {
        let req: URLRequest
        do {
            req = try makeRequest(baseURL: baseURL, endpoint: "/entries", method: "GET", userId: userId)
        } catch let err as APIError {
            completion(.failure(err))
            return
        } catch {
            completion(.failure(.network(error.localizedDescription)))
            return
        }

        transport.send(req) { [decoder] result in
            switch result {
            case .failure(let error):
                completion(.failure(.network(error.localizedDescription)))
            case .success(let (status, data)):
                guard (200...299).contains(status) else {
                    let body = String(data: data, encoding: .utf8) ?? ""
                    completion(.failure(.httpStatus(status, body)))
                    return
                }
                do {
                    let decoded = try decoder.decode(EntriesResponse.self, from: data)
                    completion(.success(decoded))
                } catch {
                    completion(.failure(.decoding(error.localizedDescription)))
                }
            }
        }
    }

    public func postRawJSON(
        baseURL: String,
        userId: String,
        endpoint: String,
        jsonString: String,
        completion: @escaping (Result<Void, APIError>) -> Void
    ) {
        let req: URLRequest
        do {
            req = try makeRequest(
                baseURL: baseURL,
                endpoint: endpoint,
                method: "POST",
                userId: userId,
                body: Data(jsonString.utf8)
            )
        } catch let err as APIError {
            completion(.failure(err))
            return
        } catch {
            completion(.failure(.network(error.localizedDescription)))
            return
        }

        transport.send(req) { result in
            switch result {
            case .failure(let error):
                completion(.failure(.network(error.localizedDescription)))
            case .success(let (status, data)):
                guard (200...299).contains(status) else {
                    let body = String(data: data, encoding: .utf8) ?? ""
                    completion(.failure(.httpStatus(status, body)))
                    return
                }
                completion(.success(()))
            }
        }
    }

    public func triggerLaMetric(
        baseURL: String,
        userId: String,
        completion: @escaping (Result<Void, APIError>) -> Void
    ) {
        let req: URLRequest
        do {
            req = try makeRequest(baseURL: baseURL, endpoint: "/learned-time/lametric", method: "POST", userId: userId)
        } catch let err as APIError {
            completion(.failure(err))
            return
        } catch {
            completion(.failure(.network(error.localizedDescription)))
            return
        }

        transport.send(req) { result in
            switch result {
            case .failure(let error):
                completion(.failure(.network(error.localizedDescription)))
            case .success(let (status, data)):
                guard (200...299).contains(status) else {
                    let body = String(data: data, encoding: .utf8) ?? ""
                    completion(.failure(.httpStatus(status, body)))
                    return
                }
                completion(.success(()))
            }
        }
    }

    public func getLiveTimer(
        baseURL: String,
        userId: String,
        completion: @escaping (Result<LiveTimerSnapshot, APIError>) -> Void
    ) {
        let req: URLRequest
        do {
            req = try makeRequest(baseURL: baseURL, endpoint: "/timer/live", method: "GET", userId: userId)
        } catch let err as APIError {
            completion(.failure(err))
            return
        } catch {
            completion(.failure(.network(error.localizedDescription)))
            return
        }

        transport.send(req) { [decoder] result in
            switch result {
            case .failure(let error):
                completion(.failure(.network(error.localizedDescription)))
            case .success(let (status, data)):
                guard (200...299).contains(status) else {
                    let body = String(data: data, encoding: .utf8) ?? ""
                    completion(.failure(.httpStatus(status, body)))
                    return
                }
                do {
                    let snapshot = try decoder.decode(LiveTimerSnapshot.self, from: data)
                    completion(.success(snapshot))
                } catch {
                    completion(.failure(.decoding(error.localizedDescription)))
                }
            }
        }
    }

    public func putLiveTimer(
        baseURL: String,
        userId: String,
        payload: LiveTimerPutRequest,
        completion: @escaping (Result<(statusCode: Int, snapshot: LiveTimerSnapshot), APIError>) -> Void
    ) {
        let req: URLRequest
        do {
            let body = try encoder.encode(payload)
            req = try makeRequest(baseURL: baseURL, endpoint: "/timer/live", method: "PUT", userId: userId, body: body)
        } catch let err as APIError {
            completion(.failure(err))
            return
        } catch {
            completion(.failure(.network(error.localizedDescription)))
            return
        }

        transport.send(req) { [decoder] result in
            switch result {
            case .failure(let error):
                completion(.failure(.network(error.localizedDescription)))
            case .success(let (status, data)):
                guard (200...299).contains(status) || status == 409 else {
                    let body = String(data: data, encoding: .utf8) ?? ""
                    completion(.failure(.httpStatus(status, body)))
                    return
                }
                do {
                    let snapshot = try decoder.decode(LiveTimerSnapshot.self, from: data)
                    completion(.success((status, snapshot)))
                } catch {
                    completion(.failure(.decoding(error.localizedDescription)))
                }
            }
        }
    }
}

/// Coordinates `GET`/`PUT /timer/live` revision tracking, cross-domain conflict retries, and remote ownership.
public final class LiveTimerSyncCoordinator {
    private let api: PomodoroAPIClient
    private let deviceId: String
    private let queue = DispatchQueue(label: "de.cvl.pomodoro-mac.live-timer-sync")

    private var meta = LiveTimerSyncMeta()
    private var lastKnownRemoteTimer: SharedTimerState?
    private var lastKnownRemoteStopwatch: SharedStopwatchState?
    private var pendingTimer: SharedTimerState?
    private var pendingStopwatch: SharedStopwatchState?
    private var isBusy = false

    public var getConfig: (() -> (enabled: Bool, baseURL: String, userId: String?))?
    public var getLocalStates: (() -> (timer: TimerStateRecord, stopwatch: StopwatchStateRecord))?
    public var applyRemoteStates: ((_ timer: SharedTimerState?, _ stopwatch: SharedStopwatchState?) -> Void)?

    public init(api: PomodoroAPIClient, deviceId: String) {
        self.api = api
        self.deviceId = deviceId
    }

    public var isRemoteOwned: Bool {
        queue.sync {
            guard getConfig?().enabled == true else { return false }
            guard let writer = meta.writerDeviceId else { return false }
            return writer != deviceId
        }
    }

    public var currentRevision: Int {
        queue.sync { meta.revision }
    }

    public func publishTimer(_ state: TimerStateRecord) {
        queue.async { [weak self] in
            guard let self = self, self.getConfig?().enabled == true else { return }
            self.pendingTimer = SharedTimerState(from: state)
            self.meta.writerDeviceId = self.deviceId
            self.flushIfIdle(conflictRetries: 0)
        }
    }

    public func publishStopwatch(_ state: StopwatchStateRecord) {
        queue.async { [weak self] in
            guard let self = self, self.getConfig?().enabled == true else { return }
            self.pendingStopwatch = SharedStopwatchState(from: state)
            self.flushIfIdle(conflictRetries: 0)
        }
    }

    public func pull(completion: ((Bool) -> Void)? = nil) {
        queue.async { [weak self] in
            guard let self = self else { completion?(false); return }
            guard let cfg = self.getConfig?(), cfg.enabled, let userId = cfg.userId, !userId.isEmpty else {
                completion?(false)
                return
            }
            if self.isBusy {
                completion?(false)
                return
            }
            if self.pendingTimer != nil || self.pendingStopwatch != nil {
                self.flushIfIdle(conflictRetries: 0) { completion?($0) }
                return
            }
            self.isBusy = true
            self.api.getLiveTimer(baseURL: cfg.baseURL, userId: userId) { [weak self] result in
                guard let self = self else { return }
                self.queue.async {
                    self.isBusy = false
                    switch result {
                    case .failure:
                        completion?(false)
                    case .success(let snapshot):
                        self.handlePulledSnapshot(snapshot)
                        completion?(true)
                    }
                }
            }
        }
    }

    private func handlePulledSnapshot(_ snapshot: LiveTimerSnapshot) {
        if snapshot.revision < meta.revision {
            meta.revision = snapshot.revision
            lastKnownRemoteTimer = snapshot.state?.timerState
            lastKnownRemoteStopwatch = snapshot.state?.stopwatch
            if let local = getLocalStates?() {
                pendingTimer = SharedTimerState(from: local.timer)
                pendingStopwatch = SharedStopwatchState(from: local.stopwatch)
                flushIfIdle(conflictRetries: 0)
            }
            return
        }
        if snapshot.revision == meta.revision {
            if let st = snapshot.state {
                if lastKnownRemoteTimer == nil { lastKnownRemoteTimer = st.timerState }
                if lastKnownRemoteStopwatch == nil { lastKnownRemoteStopwatch = st.stopwatch }
            }
            return
        }
        if snapshot.deviceId == deviceId {
            meta = LiveTimerSyncMeta(revision: snapshot.revision, writerDeviceId: snapshot.resolvedTimerWriterDeviceId)
            lastKnownRemoteTimer = snapshot.state?.timerState
            lastKnownRemoteStopwatch = snapshot.state?.stopwatch
            return
        }
        applySnapshot(snapshot)
    }

    private func applySnapshot(_ snapshot: LiveTimerSnapshot) {
        meta = LiveTimerSyncMeta(revision: snapshot.revision, writerDeviceId: snapshot.resolvedTimerWriterDeviceId)
        let remoteTimer = snapshot.state?.timerState
        let remoteStopwatch = snapshot.state?.stopwatch
        lastKnownRemoteTimer = remoteTimer
        lastKnownRemoteStopwatch = remoteStopwatch
        if let local = getLocalStates?() {
            let applyTimer = (remoteTimer != nil && remoteTimer != SharedTimerState(from: local.timer)) ? remoteTimer : nil
            let applySw = (remoteStopwatch != nil && remoteStopwatch != SharedStopwatchState(from: local.stopwatch)) ? remoteStopwatch : nil
            if applyTimer != nil || applySw != nil {
                DispatchQueue.main.async { [weak self] in
                    self?.applyRemoteStates?(applyTimer, applySw)
                }
            }
        }
    }

    private func flushIfIdle(conflictRetries: Int, completion: ((Bool) -> Void)? = nil) {
        guard !isBusy else { completion?(false); return }
        guard pendingTimer != nil || pendingStopwatch != nil else { completion?(true); return }
        guard let cfg = getConfig?(), cfg.enabled, let userId = cfg.userId, !userId.isEmpty,
              let local = getLocalStates?() else {
            completion?(false)
            return
        }

        let sentTimer = pendingTimer
        let sentStopwatch = pendingStopwatch
        pendingTimer = nil
        pendingStopwatch = nil

        let timerToSend = sentTimer ?? SharedTimerState(from: local.timer)
        let stopwatchToSend = sentStopwatch ?? SharedStopwatchState(from: local.stopwatch)
        let writer = sentTimer != nil ? deviceId : meta.writerDeviceId

        let payload = LiveTimerPutRequest(
            baseRevision: meta.revision,
            deviceId: deviceId,
            state: SharedLiveState(timer: timerToSend, stopwatch: stopwatchToSend, timerWriterDeviceId: writer)
        )

        isBusy = true
        api.putLiveTimer(baseURL: cfg.baseURL, userId: userId, payload: payload) { [weak self] result in
            guard let self = self else { return }
            self.queue.async {
                self.isBusy = false
                switch result {
                case .failure:
                    self.pendingTimer = self.pendingTimer ?? sentTimer
                    self.pendingStopwatch = self.pendingStopwatch ?? sentStopwatch
                    completion?(false)
                case .success(let (status, snapshot)):
                    if status == 409 {
                        let serverTimer = snapshot.state?.timerState
                        let serverStopwatch = snapshot.state?.stopwatch
                        let onlyTimer = sentTimer != nil && sentStopwatch == nil
                        let onlySw = sentStopwatch != nil && sentTimer == nil

                        if onlyTimer && serverTimer != nil && serverTimer == self.lastKnownRemoteTimer && conflictRetries < 2 {
                            self.lastKnownRemoteTimer = serverTimer
                            self.lastKnownRemoteStopwatch = serverStopwatch
                            self.meta = LiveTimerSyncMeta(revision: snapshot.revision, writerDeviceId: self.deviceId)
                            if let sw = serverStopwatch {
                                DispatchQueue.main.async { self.applyRemoteStates?(nil, sw) }
                            }
                            self.pendingTimer = self.pendingTimer ?? sentTimer
                            self.flushIfIdle(conflictRetries: conflictRetries + 1, completion: completion)
                            return
                        }
                        if onlySw && serverStopwatch != nil && serverStopwatch == self.lastKnownRemoteStopwatch && conflictRetries < 2 {
                            self.lastKnownRemoteTimer = serverTimer
                            self.lastKnownRemoteStopwatch = serverStopwatch
                            self.meta = LiveTimerSyncMeta(revision: snapshot.revision, writerDeviceId: snapshot.resolvedTimerWriterDeviceId)
                            if let tm = serverTimer {
                                DispatchQueue.main.async { self.applyRemoteStates?(tm, nil) }
                            }
                            self.pendingStopwatch = self.pendingStopwatch ?? sentStopwatch
                            self.flushIfIdle(conflictRetries: conflictRetries + 1, completion: completion)
                            return
                        }
                        self.pendingTimer = nil
                        self.pendingStopwatch = nil
                        self.applySnapshot(snapshot)
                        completion?(true)
                        return
                    }

                    self.lastKnownRemoteTimer = timerToSend
                    self.lastKnownRemoteStopwatch = stopwatchToSend
                    self.meta = LiveTimerSyncMeta(revision: snapshot.revision, writerDeviceId: snapshot.resolvedTimerWriterDeviceId)
                    if self.pendingTimer != nil || self.pendingStopwatch != nil {
                        self.flushIfIdle(conflictRetries: 0, completion: completion)
                    } else {
                        completion?(true)
                    }
                }
            }
        }
    }
}
