import SwiftUI

/// What a field for a number makes of what is typed into it.
struct NumberField {
    let range: ClosedRange<Double>
    /// A number with a fraction is not taken at all. This is decided before the range is
    /// applied, which could turn it into a whole number.
    var isWhole = false

    /// The number to keep, for the field to read and write in place of `value`.
    func entry(_ value: Binding<Double>) -> Binding<Double> {
        Binding(
            get: { value.wrappedValue },
            set: { typed in
                guard !isWhole || typed.rounded() == typed else { return }
                value.wrappedValue = min(max(typed, range.lowerBound), range.upperBound)
            })
    }
}
