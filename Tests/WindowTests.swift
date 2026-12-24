import AppKit

// Real menu, modal window, export and return to the existing job. Synthetic input only.
@main struct WindowTests {
  static func main() {
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    let owner = Controller()
    app.delegate = owner
    // The main queue can drain before the delegate has installed the desk.
    let observer = NotificationCenter.default.addObserver(
      forName: NSApplication.didFinishLaunchingNotification, object: app, queue: .main
    ) { _ in
      DispatchQueue.main.async { exercise(owner) }
    }
    defer { NotificationCenter.default.removeObserver(observer) }
    withExtendedLifetime(owner) { app.run() }
  }

  static func exercise(_ owner: Controller) {
    guard let root = owner.desk else { fatalError("no desk") }
    root.taskExample(support: true)
    let before = root.jobs.field.stringValue
    let count = root.jobs.inputs.count
    guard let button = root.subviews.compactMap({ $0 as? Action }).first(where: {
      $0.identifier?.rawValue == "partif.fragments"
    }) else { fatalError("missing fragments action") }
    precondition(button.accessibilityLabel() == T("仅公开所选"))
    var completed = false
    let timer = Timer(timeInterval:0.35,repeats:false) { _ in
      guard let modal = NSApp.modalWindow, let screen = modal.contentView as? EvidenceView else {
        fatalError("missing fragment window")
      }
      precondition(!screen.session.approved && screen.session.boxes.isEmpty)
      screen.chat()
      screen.quick()
      screen.review()
      precondition(!screen.saveButton.isEnabled && screen.session.boxes.count == 2)
      screen.confirm()
      let destination = URL(fileURLWithPath:CommandLine.arguments[1])
      screen.saveAt(destination)
      precondition(screen.session.canList)
      screen.back()
      precondition(!screen.saveButton.isEnabled && !screen.session.canList)
      completed = true
      modal.performClose(nil)
    }
    RunLoop.main.add(timer, forMode:.modalPanel)
    button.clicked()
    precondition(completed && NSApp.modalWindow == nil && !owner.closing)
    precondition(count == 1 && root.jobs.inputs.count == count && root.jobs.field.stringValue == before)
    print("PASS app window → two fragments → save → revoke → original task intact")
    exit(0)
  }
}
