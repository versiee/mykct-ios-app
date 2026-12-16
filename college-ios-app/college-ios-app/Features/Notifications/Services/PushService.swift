//
//  PushService.swift
//  college-ios-app
//

import Foundation
import Observation
import UserNotifications

@Observable
final class PushService {

    private(set) var pendingRoute: PushRoute?
    private(set) var issueArrival: IssuePushArrival?
    private(set) var isSystemDenied = false
    var activeChatID: String?
    var activeIssueID: Int?

    var isEnabled: Bool { wantsNotifications && Self.isGranted(status) }

    private let api: PushAPIProtocol
    private let store: PushRegistrationStore
    private let permissions: PushPermissionsProtocol

    private var wantsNotifications: Bool
    private var status: UNAuthorizationStatus = .notDetermined
    private var token: String?
    private var userID: String?
    private var group: String?
    private var isSessionKnown = false
    private var queue: Task<Void, Never>?

    init(
        api: PushAPIProtocol = AppDependencies.pushAPI,
        store: PushRegistrationStore = PushRegistrationStore(),
        permissions: PushPermissionsProtocol = PushPermissions()
    ) {
        self.api = api
        self.store = store
        self.permissions = permissions
        self.wantsNotifications = store.isEnabled
    }

    // MARK: - Intents

    func sync(userID: String?, group: String?, isBootstrapping: Bool) {
        guard !isBootstrapping else { return }
        if Self.dropsDelivered(from: self.userID, to: userID) { clearDeliveredPrivate() }
        self.userID = userID
        self.group = group
        isSessionKnown = true

        enqueue { [weak self] in
            guard let self else { return }
            if userID != nil, self.status == .notDetermined, self.wantsNotifications {
                await self.ask()
            }
            await self.apply()
        }
    }

    func setEnabled(_ isEnabled: Bool) {
        wantsNotifications = isEnabled
        store.isEnabled = isEnabled

        enqueue { [weak self] in
            guard let self else { return }
            if isEnabled {
                await self.ask()
                self.isSystemDenied = !Self.isGranted(self.status)
            }
            await self.apply()
        }
    }

    func refreshAuthorization() {
        enqueue { [weak self] in
            guard let self else { return }
            self.status = await self.permissions.status
            self.registerForRemoteNotificationsIfNeeded()
            await self.apply()
        }
    }

    func dismissSystemDenied() {
        isSystemDenied = false
    }

    func handle(token: String?) {
        guard token != self.token else { return }
        self.token = token
        enqueue { [weak self] in await self?.apply() }
    }

    func handle(tap userInfo: [AnyHashable: Any]) {
        guard let route = PushPayload.route(from: userInfo) else { return }
        if case .chat = route, !AppEnvironment.chatsEnabled { return }
        pendingRoute = route
    }

    func consumeRoute() {
        pendingRoute = nil
    }

    func receive(_ userInfo: [AnyHashable: Any]) {
        guard let issueID = PushPayload.issueID(of: userInfo) else { return }
        issueArrival = IssuePushArrival(issueID: issueID, serial: (issueArrival?.serial ?? 0) + 1)
    }

    func shouldPresent(_ userInfo: [AnyHashable: Any]) -> Bool {
        switch PushPayload.route(from: userInfo) {
        case .chat(let chatID, _): AppEnvironment.chatsEnabled && chatID != activeChatID
        case .issue(let issueID): issueID != activeIssueID
        case .week, nil: true
        }
    }

    func clearDelivered(chatID: String) {
        removeDelivered { $0.request.content.threadIdentifier.lowercased() == chatID }
    }

    func clearDelivered(issueID: Int) {
        let thread = PushPayload.issueThread(issueID)
        removeDelivered { $0.request.content.threadIdentifier == thread }
    }

    static func dropsDelivered(from previous: String?, to next: String?) -> Bool {
        guard let next else { return true }
        return previous.map { $0 != next } ?? false
    }

    private func clearDeliveredPrivate() {
        removeDelivered { notification in
            let userInfo = notification.request.content.userInfo
            return PushPayload.chatID(of: userInfo) != nil || PushPayload.issueID(of: userInfo) != nil
        }
    }

    private func removeDelivered(where isStale: @escaping (UNNotification) -> Bool) {
        let center = UNUserNotificationCenter.current()
        Task {
            let stale = await center.deliveredNotifications().filter(isStale).map(\.request.identifier)
            guard !stale.isEmpty else { return }
            center.removeDeliveredNotifications(withIdentifiers: stale)
        }
    }

    func settle() async {
        await queue?.value
    }

    // MARK: - Authorization

    private func ask() async {
        status = await permissions.status
        if status == .notDetermined {
            _ = await permissions.request()
            status = await permissions.status
        }
        registerForRemoteNotificationsIfNeeded()
    }

    private func registerForRemoteNotificationsIfNeeded() {
        guard isEnabled else { return }
        permissions.registerForRemoteNotifications()
    }

    private static func isGranted(_ status: UNAuthorizationStatus) -> Bool {
        switch status {
        case .authorized, .provisional, .ephemeral:
            return true
        default:
            return false
        }
    }

    // MARK: - Registration

    private func enqueue(_ work: @escaping @MainActor () async -> Void) {
        let previous = queue
        queue = Task {
            await previous?.value
            await work()
        }
    }

    private func apply() async {
        guard isSessionKnown else { return }

        guard isEnabled, let userID, let group, let token else {
            await unregister()
            return
        }

        let wanted = PushRegistration(token: token, userID: userID, group: group)
        guard store.load() != wanted || store.isExpired() else { return }

        do {
            try await api.registerDevice(token: token, deviceID: store.deviceID)
            store.save(wanted)
        } catch {
            CrashlyticsLogger.recordBreadcrumb("Push registration will be retried")
        }
    }

    private func unregister() async {
        guard let sent = store.load() else { return }
        do {
            try await api.unregisterDevice(token: sent.token)
            store.save(nil)
        } catch {
            guard ErrorText.isRetryable(error) else {
                store.save(nil)
                return
            }
            CrashlyticsLogger.recordBreadcrumb("Push removal will be retried")
        }
    }
}
