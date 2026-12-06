import Combine
import Foundation
import SwiftUI
import SeenKit

public struct MenuBarIcon: View {
    let state: IconState
    
    public init(state: IconState) {
        self.state = state
    }
    
    public var body: some View {
        switch state {
        case .idle:
            Image(systemName: "eye")
        case .recentCapture:
            Image(systemName: "eye.fill")
        case .sessionActive:
            Image(systemName: "eye.circle.fill")
        }
    }
}

public struct MenuBarIconContainer: View {
    var lastCapture: Date?
    var activeSessions: Int
    @State private var now = Date()
    
    // @State preserves the publisher across re-inits; a plain `let` would be
    // rebuilt on every state change, restarting the 0.5s tick each time.
    @State private var timer = Timer.publish(every: 0.5, on: .main, in: .common).autoconnect()
    
    public init(lastCapture: Date?, activeSessions: Int) {
        self.lastCapture = lastCapture
        self.activeSessions = activeSessions
    }
    
    public var body: some View {
        MenuBarIcon(state: iconState(lastCapture: lastCapture, activeSessions: activeSessions, now: now))
            .onReceive(timer) { time in
                now = time
            }
    }
}
