//
//  ChatListState.swift
//  college-ios-app
//

import Foundation

nonisolated enum ChatListGate: Equatable, Sendable {
    case loading
    case invite
    case offline
    case content
}

nonisolated struct ChatListState: Equatable, Sendable {
    var user: User?
    var isBootstrapping: Bool = true
    var hasStoredSession: Bool = false
    var chats: [Chat] = []
    var isLoaded: Bool = false
    var error: String?
    var isDisabled: Bool = false

    var isAuthenticated: Bool { user != nil }

    var unreadTotal: Int {
        chats.reduce(0) { $0 + $1.unreadCount }
    }

    var gate: ChatListGate {
        if isBootstrapping { return .loading }
        if isAuthenticated { return .content }
        return hasStoredSession ? .offline : .invite
    }
}
