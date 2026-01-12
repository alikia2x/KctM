//
//  AppDelegate.swift
//  KctM
//
//  Created by alikia on 2026/1/19.
//

import AppKit

class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationWillTerminate(_ notification: Notification) {
        KCPManager.shared.stopAll()
    }
}
