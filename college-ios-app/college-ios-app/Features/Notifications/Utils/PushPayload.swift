//
//  PushPayload.swift
//  college-ios-app
//

import Foundation

nonisolated enum PushPayload {

    static func route(from userInfo: [AnyHashable: Any]) -> PushRoute? {
        guard let rawKind = userInfo["type"] as? String,
              let kind = PushKind(rawValue: rawKind)
        else { return nil }

        switch kind {
        case .published, .changed:
            guard let rawWeek = userInfo["week_start"] as? String,
                  let week = ScheduleParsing.date(from: rawWeek)
            else { return nil }
            return .week(ScheduleCalendar.monday(of: week))

        case .chatMessage:
            guard let chatID = userInfo["chat_id"] as? String, !chatID.isEmpty else { return nil }
            let alert = (userInfo["aps"] as? [String: Any])?["alert"] as? [String: Any]
            return .chat(chatID.lowercased(), title: alert?["title"] as? String)

        case .redmineIssue:
            guard let issueID = (userInfo["issue_id"] as? String).flatMap({ Int($0) }), issueID > 0 else {
                return nil
            }
            return .issue(issueID)
        }
    }

    static func chatID(of userInfo: [AnyHashable: Any]) -> String? {
        guard case .chat(let chatID, _) = route(from: userInfo) else { return nil }
        return chatID
    }

    static func issueID(of userInfo: [AnyHashable: Any]) -> Int? {
        guard case .issue(let issueID) = route(from: userInfo) else { return nil }
        return issueID
    }

    static func issueThread(_ issueID: Int) -> String {
        "redmine:\(issueID)"
    }
}
