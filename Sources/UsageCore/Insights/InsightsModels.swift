import Foundation

/// The three agents Insights can read. Raw values are stable identifiers, not display strings.
public enum InsightsSource: String, CaseIterable, Sendable, Hashable {
    case claude, codex, gemini

    public var displayName: String {
        switch self {
        case .claude: "Claude Code"
        case .codex: ProviderID.codex.displayName
        case .gemini: ProviderID.antigravity.displayName
        }
    }

    public var limitsProvider: ProviderID? {
        switch self {
        case .claude: .claude
        case .codex: .codex
        case .gemini: .antigravity
        }
    }

    public init(_ provider: ProviderID) {
        switch provider {
        case .claude: self = .claude
        case .codex: self = .codex
        case .antigravity: self = .gemini
        }
    }
}

/// Token counts with cached input split out, so `input + cacheRead + cacheWrite` is all input processed.
public struct TokenUsage: Equatable, Sendable {
    public var input: Int
    public var cacheRead: Int
    public var cacheWrite: Int
    public var output: Int
    /// Part of `output` spent on reasoning / thinking. Never added to `total` a second time.
    public var reasoning: Int

    public static let zero = TokenUsage()

    public init(input: Int = 0, cacheRead: Int = 0, cacheWrite: Int = 0, output: Int = 0, reasoning: Int = 0) {
        self.input = input
        self.cacheRead = cacheRead
        self.cacheWrite = cacheWrite
        self.output = output
        self.reasoning = reasoning
    }

    public var total: Int { input + cacheRead + cacheWrite + output }
    public var allInput: Int { input + cacheRead + cacheWrite }
    public var isZero: Bool { self == .zero }

    public static func + (a: TokenUsage, b: TokenUsage) -> TokenUsage {
        TokenUsage(input: a.input + b.input, cacheRead: a.cacheRead + b.cacheRead,
                   cacheWrite: a.cacheWrite + b.cacheWrite, output: a.output + b.output,
                   reasoning: a.reasoning + b.reasoning)
    }

    func fieldwiseMax(_ b: TokenUsage) -> TokenUsage {
        TokenUsage(input: max(input, b.input), cacheRead: max(cacheRead, b.cacheRead),
                   cacheWrite: max(cacheWrite, b.cacheWrite), output: max(output, b.output),
                   reasoning: max(reasoning, b.reasoning))
    }
}

/// One thing that happened, reduced to the fields Insights needs. Never carries message text.
public struct InsightEvent: Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        /// An assistant reply. `usage` holds that reply's tokens when the log has them.
        case reply(isSidechain: Bool)
        /// Codex token growth between two `token_count` events (`usage` is the delta).
        case tokens
        case userMessage
        /// A tool was called (counted even when no result was logged).
        case toolCall
        case toolResult(success: Bool)
        case approval(auto: Bool)
        case compaction
        /// Gemini history entry: only the time and workspace are known.
        case activity
    }

    public var kind: Kind
    public var timestamp: Date
    public var usage: TokenUsage
    public var model: String?
    public var project: String?
    public var version: String?
    /// Same key seen twice (a resumed session copies old lines into a new file) means the same event.
    public var dedupeKey: String?
    /// Output tokens of one request, when the log records them separately from the running total (Codex).
    public var requestOutput: Int?
    /// True when the log said how many output tokens were reasoning/thinking (0 is a real answer, absent is not).
    public var reasoningReported: Bool

    public init(kind: Kind, timestamp: Date, usage: TokenUsage = .zero, model: String? = nil,
                project: String? = nil, version: String? = nil, dedupeKey: String? = nil,
                requestOutput: Int? = nil, reasoningReported: Bool = false) {
        self.kind = kind
        self.timestamp = timestamp
        self.usage = usage
        self.model = model
        self.project = project
        self.version = version
        self.dedupeKey = dedupeKey
        self.requestOutput = requestOutput
        self.reasoningReported = reasoningReported
    }
}

/// A metric the source may not provide. `notProvided` is not the same as 0.
public enum Metric<Value: Equatable & Sendable>: Equatable, Sendable {
    case value(Value)
    /// The source has this data but there is nothing to compute from (for example a zero denominator).
    case noData
    /// The tool does not record this at all.
    case notProvided

    public var value: Value? {
        if case .value(let v) = self { return v }
        return nil
    }

    public var isNotProvided: Bool { self == .notProvided }
}
