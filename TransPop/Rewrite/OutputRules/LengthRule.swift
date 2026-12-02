import Foundation

/// The answer's length must be within `bounds` × the input's (in characters): catches long
/// answers and poems that happen to reuse the input's words, and answers far shorter than the
/// text. Skipped for inputs under `minimumInputLength` characters, where adding a period or an
/// apostrophe can already move the ratio out of the bounds.
struct LengthRule: OutputRule {
    var bounds: ClosedRange<Double>
    var minimumInputLength = 20

    func failure(input: String, output: String) -> OutputFailure? {
        guard input.count >= minimumInputLength else { return nil }
        let ratio = Double(output.count) / Double(input.count)
        return bounds.contains(ratio) ? nil : .length
    }
}
