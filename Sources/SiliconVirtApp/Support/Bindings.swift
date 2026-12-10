import SwiftUI
import SiliconVirtKit

extension VirtualMachineSession {
    /// A two-way binding into the configuration. Writes go through `edit`, so they are saved and refused while running.
    func binding<Value>(_ keyPath: WritableKeyPath<VMConfiguration, Value>) -> Binding<Value> {
        Binding(
            get: { self.configuration[keyPath: keyPath] },
            set: { newValue in self.edit { $0[keyPath: keyPath] = newValue } }
        )
    }
}
