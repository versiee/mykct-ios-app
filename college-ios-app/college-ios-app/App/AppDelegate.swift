//
//  AppDelegate.swift
//  college-ios-app
//
//  Created by pc on 17.11.2025.
//

import UIKit
import MetricKit
import UserNotifications
import Firebase
import FirebaseMessaging

class AppDelegate: NSObject, UIApplicationDelegate, MXMetricManagerSubscriber {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey : Any]? = nil
    ) -> Bool {
#if !DEBUG
        FirebaseApp.configure()
#endif
        URLCache.shared.removeAllCachedResponses()
        if AppEnvironment.chatsEnabled {
            Task { await AppDependencies.chatMediaCache.trim() }
        }

        UNUserNotificationCenter.current().delegate = self
#if !DEBUG
        Messaging.messaging().delegate = self
#endif

        if let appVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String,
           let buildNumber = Bundle.main.infoDictionary?["CFBundleVersion"] as? String {
#if DEBUG
            let environment = "debug"
#else
            let environment = "production"
#endif

            CrashlyticsLogger.setAppState(
                appVersion: appVersion,
                buildNumber: buildNumber,
                environment: environment
            )
        }

        MXMetricManager.shared.add(self)
        AppDependencies.watchSender.activate()
        return true
    }

    func application(
        _ application: UIApplication,
        didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data
    ) {
#if !DEBUG
        Messaging.messaging().apnsToken = deviceToken
#endif
    }

    func application(
        _ application: UIApplication,
        didFailToRegisterForRemoteNotificationsWithError error: Error
    ) {
        CrashlyticsLogger.logError(error, context: "apns_registration")
    }
}

// MARK: - MessagingDelegate

extension AppDelegate: @preconcurrency MessagingDelegate {
    func messaging(_ messaging: Messaging, didReceiveRegistrationToken fcmToken: String?) {
        AppDependencies.pushService.handle(token: fcmToken)
    }
}

// MARK: - UNUserNotificationCenterDelegate

extension AppDelegate: @preconcurrency UNUserNotificationCenterDelegate {
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        let userInfo = notification.request.content.userInfo
        AppDependencies.pushService.receive(userInfo)
        return AppDependencies.pushService.shouldPresent(userInfo) ? [.banner, .list, .sound] : []
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        AppDependencies.pushService.handle(tap: response.notification.request.content.userInfo)
    }
}
