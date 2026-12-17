import Foundation

/// An in-flight turn binds its context to its original model and endpoint.
public struct ChatTurn: Sendable {
    fileprivate let id = UUID()
    fileprivate let model: Model
    fileprivate let prompt: String
    fileprivate let context: [Exchange]

    func request(key: String?) throws -> URLRequest {
        try model.build(prompt: prompt, key: key, previous: context.flatMap(\.messages))
    }

    var isLocal: Bool { model.backend.localBase != nil }
}

private struct Exchange: Sendable {
    let question: String
    let answer: String
    var size: Int { question.utf8.count + answer.utf8.count }
    var messages: [[String: String]] {
        [["role": "user", "content": question], ["role": "assistant", "content": answer]]
    }
}

/// One ephemeral conversation per panel. The owner resets it on edits to credentials.
public struct Conversation: Sendable {
    public static let lifetime: Duration = .seconds(600)
    public static let maxTurns = 4
    static let historyBudget = 32 * 1024

    public private(set) var enabled = false
    public private(set) var deadline: ContinuousClock.Instant?
    public var count: Int { exchanges.count }
    private var destination: Model?
    private var exchanges = [Exchange]()
    private var pending: UUID?

    public init() {}

    public mutating func reset(enabled: Bool = false) {
        self = Conversation()
        self.enabled = enabled
    }

    @discardableResult
    public mutating func expire(at now: ContinuousClock.Instant = .now) -> Bool {
        guard let deadline, now >= deadline else { return false }
        reset()
        return true
    }

    public mutating func begin(_ question: String, for model: Model,
                               at now: ContinuousClock.Instant = .now) throws -> ChatTurn {
        expire(at: now)
        if let destination, destination != model { reset() }
        let text = try Model.validate(question)
        destination = model
        var context = exchanges
        // Drop whole oldest pairs before a large prompt. Never truncate the new question.
        while context.reduce(text.utf8.count, { $0 + $1.size }) > Model.inputLimit {
            context.removeFirst()
        }
        let turn = ChatTurn(model: model, prompt: text, context: context)
        pending = turn.id
        if enabled { deadline = now.advanced(by: Self.lifetime) }
        return turn
    }

    public mutating func cancel() { pending = nil }

    /// Only the currently pending, successfully completed request can enter history.
    @discardableResult
    public mutating func finish(_ turn: ChatTurn, answer: String,
                                at now: ContinuousClock.Instant = .now) -> Bool {
        guard !expire(at: now), turn.id == pending, destination == turn.model else { return false }
        pending = nil
        guard enabled else { return true }
        exchanges = turn.context + [Exchange(question: turn.prompt, answer: answer)]
        while exchanges.count > Self.maxTurns || exchanges.reduce(0, { $0 + $1.size }) > Self.historyBudget {
            exchanges.removeFirst()
        }
        deadline = now.advanced(by: Self.lifetime)
        return true
    }
}
