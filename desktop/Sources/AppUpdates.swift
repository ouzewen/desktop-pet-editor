import AppKit
import Sparkle

struct AvailableAppUpdate: Equatable {
    let build: String
    let displayVersion: String

    init(_ item: SUAppcastItem) {
        build = item.versionString
        displayVersion = item.displayVersionString
    }
}

private final class ConfirmedUpdateDriver: SPUStandardUserDriver {
    enum WorkbenchRequest {
        case check
        case install(build: String)
    }

    var workbenchRequest: WorkbenchRequest?
    var onAvailableUpdate: (AvailableAppUpdate?, Bool) -> Void = { _, _ in }

    override func showUserInitiatedUpdateCheck(cancellation: @escaping () -> Void) {
        if workbenchRequest == nil {
            super.showUserInitiatedUpdateCheck(cancellation: cancellation)
        }
    }

    override func showUpdateFound(
        with appcastItem: SUAppcastItem, state: SPUUserUpdateState,
        reply: @escaping (SPUUserUpdateChoice) -> Void
    ) {
        guard !appcastItem.isInformationOnlyUpdate, !appcastItem.isMajorUpgrade,
              !appcastItem.isCriticalUpdate, state.stage == .notDownloaded else {
            onAvailableUpdate(nil, false)
            super.showUpdateFound(with: appcastItem, state: state, reply: reply)
            return
        }

        let update = AvailableAppUpdate(appcastItem)
        if case let .install(build) = workbenchRequest, build == update.build {
            onAvailableUpdate(nil, false)
            reply(.install)
            return
        }

        onAvailableUpdate(update, !state.userInitiated)
        if state.userInitiated && workbenchRequest == nil {
            super.showUpdateFound(with: appcastItem, state: state) { [weak self] choice in
                if choice != .dismiss { self?.onAvailableUpdate(nil, false) }
                reply(choice)
            }
        } else {
            // Release this Sparkle session so later daily checks can replace or
            // revoke the notice. The Workbench button checks the feed again.
            reply(.dismiss)
        }
    }

    override func showReady(toInstallAndRelaunch reply: @escaping (SPUUserUpdateChoice) -> Void) {
        // Automatic installation is disabled. The user already chose Install Update
        // before Sparkle downloaded and verified this app bundle.
        reply(.install)
    }
}

final class AppUpdates: NSObject, NSMenuItemValidation, SPUUpdaterDelegate {
    private struct ReminderHistory: Codable, Equatable {
        var lastAvailableBuild: String?
        var pendingBuild: String?
        var shownBuilds: Set<String> = []
    }

    private static let lastDailyCheckKey = "petLastDailyUpdateCheck"
    private static let reminderHistoryKey = "petUpdateReminderHistory"
    private let driver = ConfirmedUpdateDriver(hostBundle: .main, delegate: nil)
    private lazy var updater = SPUUpdater(hostBundle: .main, applicationBundle: .main, userDriver: driver, delegate: self)
    private let privateAccess = PrivateUpdateAccess()
    private let defaults: UserDefaults
    private var reminderHistory: ReminderHistory
    private var revalidateOnLaunch: Bool
    private var availableUpdate: AvailableAppUpdate?
    private var dailyCheckTimer: Timer?
    private var updateSessionObservation: NSKeyValueObservation?
    private let onAvailableVersionChanged: (String?) -> Void
    var onSessionProgressChanged: (Bool) -> Void = { _ in }

    var pendingReminder: AvailableAppUpdate? {
        guard let availableUpdate, reminderHistory.pendingBuild == availableUpdate.build else { return nil }
        return availableUpdate
    }

    init(defaults: UserDefaults = .standard, onAvailableVersionChanged: @escaping (String?) -> Void) {
        self.defaults = defaults
        self.onAvailableVersionChanged = onAvailableVersionChanged
        let history = defaults.data(forKey: Self.reminderHistoryKey)
            .flatMap { try? JSONDecoder().decode(ReminderHistory.self, from: $0) } ?? ReminderHistory()
        reminderHistory = history
        revalidateOnLaunch = history.lastAvailableBuild != nil
        super.init()
        driver.onAvailableUpdate = { [weak self] update, automatic in
            self?.receiveAvailableUpdate(update, automatic: automatic)
        }
    }

    func markReminderShown(_ build: String) {
        guard pendingReminder?.build == build else { return }
        reminderHistory.shownBuilds.insert(build)
        reminderHistory.pendingBuild = nil
        saveReminderHistory()
    }

    private func receiveAvailableUpdate(_ update: AvailableAppUpdate?, automatic: Bool) {
        let previous = availableUpdate
        let history = reminderHistory
        availableUpdate = update
        reminderHistory.lastAvailableBuild = update?.build
        if reminderHistory.pendingBuild != update?.build {
            reminderHistory.pendingBuild = nil
        }
        if let update, automatic && !reminderHistory.shownBuilds.contains(update.build) {
            reminderHistory.pendingBuild = update.build
        }
        if reminderHistory != history { saveReminderHistory() }
        if previous != update || reminderHistory.pendingBuild != history.pendingBuild {
            onAvailableVersionChanged(update?.displayVersion)
        }
    }

    private func saveReminderHistory() {
        if let data = try? JSONEncoder().encode(reminderHistory) {
            defaults.set(data, forKey: Self.reminderHistoryKey)
        }
    }

    func feedURLString(for updater: SPUUpdater) -> String? {
        privateAccess?.feedURLString(for: updater)
    }

    func updater(_ updater: SPUUpdater, shouldDownloadReleaseNotesForUpdate item: SUAppcastItem) -> Bool {
        privateAccess?.updater(updater, shouldDownloadReleaseNotesForUpdate: item) ?? true
    }

    func updater(_ updater: SPUUpdater, willDownloadUpdate item: SUAppcastItem, with request: NSMutableURLRequest) {
        privateAccess?.updater(updater, willDownloadUpdate: item, with: request)
    }

    func updaterDidNotFindUpdate(_ updater: SPUUpdater) {
        receiveAvailableUpdate(nil, automatic: false)
    }

    func start() throws {
        if let privateAccess {
            updater.httpHeaders = privateAccess.requestHeaders
        }
        // Older builds can have Sparkle's interval scheduler enabled in preferences.
        if updater.automaticallyChecksForUpdates {
            updater.automaticallyChecksForUpdates = false
        }
        try updater.start()
        updateSessionObservation = updater.observe(\.sessionInProgress, options: [.new]) { [weak self] _, change in
            guard let self, let inProgress = change.newValue else { return }
            if !inProgress { self.driver.workbenchRequest = nil }
            self.onSessionProgressChanged(inProgress)
            if !inProgress {
                DispatchQueue.main.async { [weak self] in self?.scheduleDailyCheck() }
            }
        }
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(systemTimeChanged(_:)),
            name: NSWorkspace.didWakeNotification, object: nil
        )
        for name in [Notification.Name.NSSystemClockDidChange, .NSSystemTimeZoneDidChange] {
            NotificationCenter.default.addObserver(
                self, selector: #selector(systemTimeChanged(_:)), name: name, object: nil
            )
        }
        scheduleDailyCheck()
    }

    deinit {
        dailyCheckTimer?.invalidate()
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        NotificationCenter.default.removeObserver(self)
    }

    @objc private func systemTimeChanged(_ notification: Notification) {
        DispatchQueue.main.async { [weak self] in self?.scheduleDailyCheck() }
    }

    static func nextDailyCheck(now: Date, lastCheck: Date?, calendar: Calendar) -> Date? {
        let nineAM = DateComponents(hour: 9, minute: 0, second: 0)
        let startOfToday = calendar.startOfDay(for: now)
        guard let today = calendar.nextDate(after: startOfToday, matching: nineAM, matchingPolicy: .nextTime)
        else { return nil }
        if let lastCheck, calendar.isDate(lastCheck, inSameDayAs: now) {
            return calendar.nextDate(after: max(today, now), matching: nineAM, matchingPolicy: .nextTime)
        }
        return max(today, now)
    }

    private func scheduleDailyCheck() {
        dailyCheckTimer?.invalidate()
        let now = Date()
        let calendar = Calendar.autoupdatingCurrent
        let lastCheck = defaults.object(forKey: Self.lastDailyCheckKey) as? Date
        guard var next = Self.nextDailyCheck(now: now, lastCheck: lastCheck, calendar: calendar) else { return }
        let dailyCheckDue = next <= now
        if !updater.sessionInProgress && (dailyCheckDue || revalidateOnLaunch) {
            revalidateOnLaunch = false
            if dailyCheckDue { defaults.set(now, forKey: Self.lastDailyCheckKey) }
            updater.checkForUpdatesInBackground()
        }
        if dailyCheckDue {
            // A busy session retries when it ends. Keep a timer for the next day as well.
            guard let tomorrow = Self.nextDailyCheck(now: now, lastCheck: now, calendar: calendar)
            else { return }
            next = tomorrow
        }
        let timer = Timer(fire: next, interval: 0, repeats: false) { [weak self] _ in
            self?.scheduleDailyCheck()
        }
        timer.tolerance = 5
        dailyCheckTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    @objc func checkForUpdates(_ sender: Any?) {
        updater.checkForUpdates()
    }

    func checkForUpdatesFromWorkbench() {
        guard updater.canCheckForUpdates, !updater.sessionInProgress else { return }
        driver.workbenchRequest = .check
        updater.checkForUpdates()
    }

    func installOfferedUpdate() {
        guard let availableUpdate, updater.canCheckForUpdates, !updater.sessionInProgress else { return }
        driver.workbenchRequest = .install(build: availableUpdate.build)
        updater.checkForUpdates()
    }

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        updater.canCheckForUpdates
    }
}
