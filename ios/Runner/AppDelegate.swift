import Flutter
import UIKit
import UniformTypeIdentifiers

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var backupBridge: BackupFileChannelHandler?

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
