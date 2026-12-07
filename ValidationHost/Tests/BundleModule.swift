import Foundation

/// SwiftPM gives the package's test target `Bundle.module` for its fixtures.
/// Here the same test sources are compiled into this test bundle, and the
/// fixtures are copied into it, so `Bundle.module` is this bundle.
private final class ValidationTestsBundleToken {}

extension Bundle {
    nonisolated static let module = Bundle(for: ValidationTestsBundleToken.self)
}
