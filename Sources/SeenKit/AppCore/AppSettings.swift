import Foundation
import Observation

/// Lock-protected snapshot of the capture configuration.
///
/// `AppSettings` is main-actor-isolated, but the configuration providers it
/// hands to the coordinator, store, and API router run on background actors.
/// The box lets those providers read the *current* configuration without a
/// main-actor hop, so a save-directory change made in Settings applies to
/// in-flight captures instead of being frozen at launch.
public final class CaptureConfigBox: @unchecked Sendable {
    private let lock = NSLock()
    private var config: CaptureConfiguration

    public init(_ config: CaptureConfiguration) {
        self.config = config
    }

    public func update(_ newConfig: CaptureConfiguration) {
        lock.lock()
        config = newConfig
        lock.unlock()
    }

    public func current() -> CaptureConfiguration {
        lock.lock()
        defer { lock.unlock() }
        return config
    }
}

@MainActor
@Observable
public final class AppSettings {
    /// Live snapshot backing `makeConfigurationProvider()`. Updated whenever a
    /// user-editable setting changes.
    public let configBox: CaptureConfigBox

    public var saveDirectoryPath: String {
        didSet {
            defaults.set(saveDirectoryPath, forKey: "saveDirectoryPath")
            publishConfig()
        }
    }
    // Image encoding is built into the app, not user-configurable: PNG at 1568 px
    // is the right default for every capture — lossless, so on-screen text stays
    // artifact-free for the vision model, at no extra token cost (Claude bills
    // images by dimensions, not bytes). OCR also runs on the full-resolution frame
    // first, so the downscale never costs text fidelity. Agents that want a smaller
    // payload override format/quality/size per request via the API. Kept as the
    // per-request fallback in `configurationProvider`; never persisted, so no stale
    // value can resurrect.
    public let defaultFormat: ImageFormat
    public let defaultQuality: Double
    public let defaultMaxDimension: Int
    
    public var hotkeyCode: Int {
        didSet { defaults.set(hotkeyCode, forKey: "hotkeyCode") }
    }
    public var hotkeyModifiers: Int {
        didSet { defaults.set(hotkeyModifiers, forKey: "hotkeyModifiers") }
    }
    
    public var captureOutput: CaptureRequest.Output {
        didSet {
            let str: String
            switch captureOutput {
            case .image: str = "image"
            case .text: str = "text"
            case .both: str = "both"
            }
            defaults.set(str, forKey: "captureOutput")
        }
    }
    
    private let defaults: UserDefaults
    
    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        
        let initialConfig = CaptureConfiguration()
        // Local copies: reading the observed stored properties through `self`
        // before every stored property is initialized is a compile error.
        let savePath = defaults.string(forKey: "saveDirectoryPath") ?? initialConfig.saveDirectoryPath
        self.saveDirectoryPath = savePath

        // Always the built-in encoding defaults — deliberately not read from
        // UserDefaults, so a value an older build's UI persisted can't stick.
        self.defaultFormat = initialConfig.defaultFormat
        self.defaultQuality = initialConfig.defaultQuality
        self.defaultMaxDimension = initialConfig.defaultMaxDimension

        self.configBox = CaptureConfigBox(CaptureConfiguration(
            saveDirectoryPath: savePath,
            defaultFormat: initialConfig.defaultFormat,
            defaultQuality: initialConfig.defaultQuality,
            defaultMaxDimension: initialConfig.defaultMaxDimension
        ))

        if defaults.object(forKey: "hotkeyCode") != nil {
            self.hotkeyCode = defaults.integer(forKey: "hotkeyCode")
        } else {
            self.hotkeyCode = 1 // S
        }
        
        if defaults.object(forKey: "hotkeyModifiers") != nil {
            self.hotkeyModifiers = defaults.integer(forKey: "hotkeyModifiers")
        } else {
            // Carbon modifier flags (what RegisterEventHotKey consumes):
            // controlKey(0x1000) | optionKey(0x800) | cmdKey(0x100) = ⌃⌥⌘.
            self.hotkeyModifiers = 0x1000 | 0x800 | 0x100 // 6400
        }
        
        if let outStr = defaults.string(forKey: "captureOutput") {
            switch outStr {
            case "image": self.captureOutput = .image
            case "text": self.captureOutput = .text
            default: self.captureOutput = .both
            }
        } else {
            self.captureOutput = .both
        }
    }
    
    public var captureConfiguration: CaptureConfiguration {
        CaptureConfiguration(
            saveDirectoryPath: saveDirectoryPath,
            defaultFormat: defaultFormat,
            defaultQuality: defaultQuality,
            defaultMaxDimension: defaultMaxDimension
        )
    }
    
    /// Builds the provider handed to the coordinator, store, and API router.
    ///
    /// The returned closure reads the lock-protected `configBox`, so it always
    /// reflects the latest settings — unlike a closure that captures the
    /// property values once at composition time.
    public func makeConfigurationProvider() -> @Sendable () -> CaptureConfiguration {
        let box = configBox
        return { box.current() }
    }

    /// Pushes the current user-editable settings into `configBox`.
    private func publishConfig() {
        configBox.update(captureConfiguration)
    }
}
