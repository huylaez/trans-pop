import ApplicationServices
import Foundation

/// Errors from the Accessibility C API, wrapped for Swift.
nonisolated struct AXCallError: Error, CustomStringConvertible {
    let code: AXError
    let attribute: String

    var description: String { "AX \(attribute) failed (\(code.rawValue))" }
}

/// Thin typed wrappers over the `AXUIElement` C API.
nonisolated extension AXUIElement {
    static func application(pid: pid_t) -> AXUIElement {
        AXUIElementCreateApplication(pid)
    }

    /// Limits how long calls to this element (and its app) may block, in seconds.
    func setMessagingTimeout(_ seconds: Float) {
        AXUIElementSetMessagingTimeout(self, seconds)
    }

    func rawValue(of attribute: String) throws -> CFTypeRef? {
        var value: CFTypeRef?
        let code = AXUIElementCopyAttributeValue(self, attribute as CFString, &value)
        switch code {
        case .success:
            return value
        case .noValue:
            return nil
        default:
            throw AXCallError(code: code, attribute: attribute)
        }
    }

    func rawValue(of attribute: String, parameter: CFTypeRef) throws -> CFTypeRef? {
        var value: CFTypeRef?
        let code = AXUIElementCopyParameterizedAttributeValue(self, attribute as CFString, parameter, &value)
        switch code {
        case .success:
            return value
        case .noValue:
            return nil
        default:
            throw AXCallError(code: code, attribute: attribute)
        }
    }

    func string(_ attribute: String) throws -> String? {
        try rawValue(of: attribute) as? String
    }

    func bool(_ attribute: String) throws -> Bool? {
        try rawValue(of: attribute) as? Bool
    }

    func int(_ attribute: String) throws -> Int? {
        (try rawValue(of: attribute) as? NSNumber)?.intValue
    }

    func element(_ attribute: String) throws -> AXUIElement? {
        guard let value = try rawValue(of: attribute),
              CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return (value as! AXUIElement)
    }

    func elements(_ attribute: String) throws -> [AXUIElement] {
        guard let array = try rawValue(of: attribute) as? [AnyObject] else { return [] }
        return array.compactMap { item in
            CFGetTypeID(item) == AXUIElementGetTypeID() ? (item as! AXUIElement) : nil
        }
    }

    @discardableResult
    func set(_ attribute: String, to value: CFTypeRef) -> AXError {
        AXUIElementSetAttributeValue(self, attribute as CFString, value)
    }

    func perform(_ action: String) throws {
        let code = AXUIElementPerformAction(self, action as CFString)
        guard code == .success else { throw AXCallError(code: code, attribute: action) }
    }
}
