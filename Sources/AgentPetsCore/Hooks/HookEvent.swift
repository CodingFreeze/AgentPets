import Foundation

/// Action the hook driver should take, derived from a Claude Code hook event.
public enum HookOutcome: Equatable, Sendable {
    case spawn(AgentPetState)
    case setState(AgentPetState)
    case remove
    case end
    case ignore
}

/// Minimal parse of a Claude Code hook stdin payload — only the fields we use.
public struct HookEvent: Equatable, Sendable {
    public var eventName: String
    public var sessionId: String?
    public var cwd: String?
    public var toolName: String?
    /// nil unless the event carries success/failure info (PostToolUse). false == tool errored.
    public var success: Bool?

    public init(eventName: String, sessionId: String?, cwd: String?, toolName: String?, success: Bool?) {
        self.eventName = eventName
        self.sessionId = sessionId
        self.cwd = cwd
        self.toolName = toolName
        self.success = success
    }

    /// Parse from raw hook JSON. Returns nil only if there is no usable event name.
    public init?(json: Data) {
        guard let object = try? JSONSerialization.jsonObject(with: json) as? [String: Any] else {
            return nil
        }
        guard let eventName = object["hook_event_name"] as? String, !eventName.isEmpty else {
            return nil
        }
        self.eventName = eventName
        self.sessionId = object["session_id"] as? String
        self.cwd = object["cwd"] as? String
        self.toolName = object["tool_name"] as? String

        // Detect a failed tool from tool_response.{is_error|error}.
        if eventName == "PostToolUse" {
            if let response = object["tool_response"] as? [String: Any] {
                if let isError = response["is_error"] as? Bool {
                    self.success = !isError
                } else if response["error"] != nil {
                    self.success = false
                } else {
                    self.success = true
                }
            } else {
                self.success = true
            }
        } else {
            self.success = nil
        }
    }
}
