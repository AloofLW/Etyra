import AVFoundation
import Flutter
import UIKit
import UniformTypeIdentifiers
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var backupBridge: BackupFileChannelHandler?
  private var reminderBridge: DailyReminderChannelHandler?
  private var pronunciationBridge: PronunciationChannelHandler?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    _ = etyra_fsrs_keep_symbols()
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "EtyraBackupFiles") {
      let channel = FlutterMethodChannel(
        name: "com.lovmus.etyra/backup_files",
        binaryMessenger: registrar.messenger()
      )
      let handler = BackupFileChannelHandler()
      channel.setMethodCallHandler(handler.handle)
      backupBridge = handler
    }
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "EtyraDailyReminder") {
      let channel = FlutterMethodChannel(
        name: "com.lovmus.etyra/daily_reminder",
        binaryMessenger: registrar.messenger()
      )
      let handler = DailyReminderChannelHandler()
      channel.setMethodCallHandler(handler.handle)
      reminderBridge = handler
    }
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "EtyraPronunciation") {
      let channel = FlutterMethodChannel(
        name: "com.lovmus.etyra/pronunciation",
        binaryMessenger: registrar.messenger()
      )
      let handler = PronunciationChannelHandler()
      channel.setMethodCallHandler(handler.handle)
      pronunciationBridge = handler
    }
  }
}

private final class BackupFileChannelHandler: NSObject, UIDocumentPickerDelegate {
  private enum Mode {
    case export(tempUrl: URL)
    case pickBackup
    case pickContentPackage
  }

  private static let maxImportBytes = 25 * 1024 * 1024
  private var pendingResult: FlutterResult?
  private var activeMode: Mode?

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    if pendingResult != nil {
      let busyCode = call.method == "pickContentPackageFile"
        ? "content_import.file_picker_busy"
        : "backup.file_picker_busy"
      result(["status": "failed", "errorCode": busyCode])
      return
    }
    switch call.method {
    case "exportJsonFile":
      guard
        let args = call.arguments as? [String: Any],
        let suggestedName = args["suggestedFileName"] as? String,
        let content = args["content"] as? String,
        let data = content.data(using: .utf8)
      else {
        result(["status": "failed", "errorCode": "backup.invalid_export_args"])
        return
      }
      startExport(suggestedName: suggestedName, data: data, result: result)
    case "pickJsonFile":
      startPick(
        mode: .pickBackup,
        contentTypes: [UTType.json, UTType.plainText],
        errorPrefix: "backup",
        result: result
      )
    case "pickContentPackageFile":
      startPick(
        mode: .pickContentPackage,
        contentTypes: [UTType.json, UTType.plainText, UTType.data],
        errorPrefix: "content_import",
        result: result
      )
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func startExport(suggestedName: String, data: Data, result: @escaping FlutterResult) {
    guard let presenter = Self.topViewController() else {
      result(["status": "failed", "errorCode": "backup.no_presenter"])
      return
    }
    let sanitized = suggestedName
      .replacingOccurrences(of: "/", with: "_")
      .replacingOccurrences(of: ":", with: "_")
    let fileName = sanitized.isEmpty ? "etyra-study-backup.json" : sanitized
    let tempDir = FileManager.default.temporaryDirectory
      .appendingPathComponent("etyra-backup-\(UUID().uuidString)", isDirectory: true)
    let tempUrl = tempDir.appendingPathComponent(fileName)
    do {
      try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
      try data.write(to: tempUrl, options: .atomic)
    } catch {
      result(["status": "failed", "errorCode": "backup.temp_write_failed"])
      return
    }
    pendingResult = result
    activeMode = .export(tempUrl: tempUrl)
    let picker = UIDocumentPickerViewController(forExporting: [tempUrl], asCopy: true)
    picker.delegate = self
    presenter.present(picker, animated: true)
  }

  private func startPick(
    mode: Mode,
    contentTypes: [UTType],
    errorPrefix: String,
    result: @escaping FlutterResult
  ) {
    guard let presenter = Self.topViewController() else {
      result(["status": "failed", "errorCode": "\(errorPrefix).no_presenter"])
      return
    }
    pendingResult = result
    activeMode = mode
    let picker = UIDocumentPickerViewController(
      forOpeningContentTypes: contentTypes,
      asCopy: true
    )
    picker.allowsMultipleSelection = false
    picker.delegate = self
    presenter.present(picker, animated: true)
  }

  func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
    guard let result = pendingResult, let mode = activeMode else { return }
    pendingResult = nil
    activeMode = nil

    switch mode {
    case .export(let tempUrl):
      try? FileManager.default.removeItem(at: tempUrl.deletingLastPathComponent())
      result(["status": "completed"])
    case .pickBackup:
      handlePickedFile(urls: urls, errorPrefix: "backup", result: result)
    case .pickContentPackage:
      handlePickedFile(urls: urls, errorPrefix: "content_import", result: result)
    }
  }

  private func handlePickedFile(
    urls: [URL],
    errorPrefix: String,
    result: @escaping FlutterResult
  ) {
    guard let url = urls.first else {
      result(["status": "cancelled"])
      return
    }
    let scoped = url.startAccessingSecurityScopedResource()
    defer {
      if scoped {
        url.stopAccessingSecurityScopedResource()
      }
    }
    do {
      let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
      if let size = attributes[.size] as? Int, size > Self.maxImportBytes {
        result(["status": "failed", "errorCode": "\(errorPrefix).file_too_large"])
        return
      }
      let data = try Data(contentsOf: url)
      guard let content = String(data: data, encoding: .utf8) else {
        result(["status": "failed", "errorCode": "\(errorPrefix).invalid_utf8"])
        return
      }
      result([
        "status": "completed",
        "content": content,
        "fileName": url.lastPathComponent,
      ])
    } catch {
      result(["status": "failed", "errorCode": "\(errorPrefix).file_read_failed"])
    }
  }

  func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
    guard let result = pendingResult, let mode = activeMode else { return }
    pendingResult = nil
    activeMode = nil
    if case .export(let tempUrl) = mode {
      try? FileManager.default.removeItem(at: tempUrl.deletingLastPathComponent())
    }
    result(["status": "cancelled"])
  }

  private static func topViewController() -> UIViewController? {
    let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
    let keyWindow = scenes
      .flatMap { $0.windows }
      .first { $0.isKeyWindow }
    var controller = keyWindow?.rootViewController
    while let presented = controller?.presentedViewController {
      controller = presented
    }
    return controller
  }
}

private final class DailyReminderChannelHandler: NSObject {
  private static let reminderIdentifier = "com.lovmus.etyra.daily_review_reminder"

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "getPermissionStatus":
      UNUserNotificationCenter.current().getNotificationSettings { settings in
        let status = Self.mapStatus(settings.authorizationStatus)
        DispatchQueue.main.async {
          result(["status": status])
        }
      }
    case "requestPermission":
      // Request only alert + sound; intentionally omit badge counts (ADR-037).
      UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in
        UNUserNotificationCenter.current().getNotificationSettings { settings in
          let status = Self.mapStatus(settings.authorizationStatus)
          DispatchQueue.main.async {
            result(["status": status])
          }
        }
      }
    case "scheduleDailyReminder":
      guard
        let args = call.arguments as? [String: Any],
        let hour = args["hour"] as? Int,
        let minute = args["minute"] as? Int,
        (0...23).contains(hour),
        (0...59).contains(minute)
      else {
        result(["status": "failed", "errorCode": "reminder.invalid_time"])
        return
      }
      let title = (args["title"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
      let body = (args["body"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
      let effectiveTitle = (title?.isEmpty == false) ? title! : "Etyra"
      let effectiveBody = (body?.isEmpty == false) ? body! : "温和巩固一下今天的词根与单词吧。"

      let center = UNUserNotificationCenter.current()
      center.getNotificationSettings { settings in
        let mapped = Self.mapStatus(settings.authorizationStatus)
        guard mapped == "authorized" else {
          DispatchQueue.main.async {
            result(["status": "permissionDenied", "errorCode": "reminder.permission_denied"])
          }
          return
        }
        center.removePendingNotificationRequests(withIdentifiers: [Self.reminderIdentifier])
        let content = UNMutableNotificationContent()
        content.title = effectiveTitle
        content.body = effectiveBody
        content.sound = .default

        var dateComponents = DateComponents()
        dateComponents.hour = hour
        dateComponents.minute = minute
        let trigger = UNCalendarNotificationTrigger(dateMatching: dateComponents, repeats: true)
        let request = UNNotificationRequest(
          identifier: Self.reminderIdentifier,
          content: content,
          trigger: trigger
        )
        center.add(request) { error in
          DispatchQueue.main.async {
            if error != nil {
              result(["status": "failed", "errorCode": "reminder.schedule_failed"])
            } else {
              result(["status": "completed"])
            }
          }
        }
      }
    case "cancelDailyReminder":
      let center = UNUserNotificationCenter.current()
      center.removePendingNotificationRequests(withIdentifiers: [Self.reminderIdentifier])
      center.removeDeliveredNotifications(withIdentifiers: [Self.reminderIdentifier])
      result(["status": "completed"])
    case "openSystemSettings":
      DispatchQueue.main.async {
        let targetString = UIApplication.openNotificationSettingsURLString
        guard let url = URL(string: targetString) ?? URL(string: UIApplication.openSettingsURLString) else {
          result(false)
          return
        }
        UIApplication.shared.open(url, options: [:]) { success in
          result(success)
        }
      }
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private static func mapStatus(_ status: UNAuthorizationStatus) -> String {
    switch status {
    case .authorized, .provisional, .ephemeral:
      return "authorized"
    case .denied:
      return "denied"
    case .notDetermined:
      return "notDetermined"
    @unknown default:
      return "unavailable"
    }
  }
}

private final class PronunciationChannelHandler: NSObject, AVSpeechSynthesizerDelegate {
  private static let allowedLanguages: Set<String> = ["en-US", "en-GB"]
  private let synthesizer = AVSpeechSynthesizer()

  override init() {
    super.init()
    synthesizer.delegate = self
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "speak":
      guard let args = call.arguments as? [String: Any] else {
        result(["status": "failed", "errorCode": "pronunciation.speak_failed"])
        return
      }
      let text = (args["text"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
      guard !text.isEmpty else {
        result(["status": "failed", "errorCode": "pronunciation.empty_text"])
        return
      }
      let language = args["language"] as? String ?? "en-US"
      guard Self.allowedLanguages.contains(language) else {
        result(["status": "failed", "errorCode": "pronunciation.unsupported_language"])
        return
      }
      let voice = AVSpeechSynthesisVoice(language: language)
        ?? AVSpeechSynthesisVoice(language: "en-US")
      guard let resolvedVoice = voice else {
        result(["status": "unavailable", "errorCode": "pronunciation.unavailable"])
        return
      }
      DispatchQueue.main.async {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
        try? session.setActive(true, options: [])
        if self.synthesizer.isSpeaking {
          self.synthesizer.stopSpeaking(at: .immediate)
        }
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = resolvedVoice
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate * 0.92
        self.synthesizer.speak(utterance)
        result(["status": "completed"])
      }
    case "stop":
      DispatchQueue.main.async {
        if self.synthesizer.isSpeaking {
          self.synthesizer.stopSpeaking(at: .immediate)
        }
        try? AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])
        result(nil)
      }
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
    if !synthesizer.isSpeaking {
      try? AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])
    }
  }

  func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
    if !synthesizer.isSpeaking {
      try? AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])
    }
  }
}
