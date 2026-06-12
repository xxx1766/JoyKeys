import Foundation
import GameController
import Combine

/// Glues GameController (standard pads) + HIDController (Joy-Con) into one
/// unified stream of (ControllerButton, pressed) events, and routes presses
/// to the KeyEmitter via the MappingStore.
final class ControllerManager: ObservableObject {
    @Published var connected: String = "No controller connected"
    @Published var lastPressed: ControllerButton?
    @Published var hasStandard: Bool = false
    @Published var hasJoyConLeft: Bool = false
    @Published var hasJoyConRight: Bool = false

    private let store: MappingStore
    private let emitter = KeyEmitter()

    private var gcConnectedName: String?
    private var hidConnectedNames: [String] = []

    private weak var controller: GCController?
    private var states: [String: Bool] = [:]
    private var hid: HIDController!
    private var lastUIPressedUpdate: TimeInterval = 0
    private static let uiPressedMinInterval: TimeInterval = 0.1   // 10 Hz max UI updates

    init(store: MappingStore) {
        self.store = store
    }

    func start() {
        let nc = NotificationCenter.default
        nc.addObserver(self, selector: #selector(connect(_:)),
                       name: .GCControllerDidConnect, object: nil)
        nc.addObserver(self, selector: #selector(disconnect(_:)),
                       name: .GCControllerDidDisconnect, object: nil)
        if let existing = GCController.controllers().first {
            attach(existing)
        }
        GCController.startWirelessControllerDiscovery {}

        hid = HIDController(
            onEvent: { [weak self] btn, pressed in
                self?.handle(btn, pressed: pressed)
            },
            onConnectionChange: { [weak self] names in
                self?.hidConnectedNames = names
                self?.refreshConnectionLabel()
            }
        )
        hid.start()
    }

    @objc private func connect(_ note: Notification) {
        guard let c = note.object as? GCController else { return }
        attach(c)
    }

    @objc private func disconnect(_ note: Notification) {
        controller = nil
        gcConnectedName = nil
        refreshConnectionLabel()
    }

    private func attach(_ c: GCController) {
        controller = c
        gcConnectedName = c.vendorName ?? c.productCategory
        refreshConnectionLabel()
        guard let pad = c.extendedGamepad else { return }

        let bind: (GCControllerButtonInput, String) -> Void = { [weak self] btn, id in
            btn.pressedChangedHandler = { _, _, pressed in
                guard let b = StandardButtons.byId[id] else { return }
                self?.handle(b, pressed: pressed)
            }
        }

        bind(pad.buttonA, "std.a")
        bind(pad.buttonB, "std.b")
        bind(pad.buttonX, "std.x")
        bind(pad.buttonY, "std.y")
        bind(pad.dpad.up,    "std.dpadUp")
        bind(pad.dpad.down,  "std.dpadDown")
        bind(pad.dpad.left,  "std.dpadLeft")
        bind(pad.dpad.right, "std.dpadRight")
        bind(pad.leftShoulder,  "std.l1")
        bind(pad.rightShoulder, "std.r1")
        bind(pad.leftTrigger,   "std.l2")
        bind(pad.rightTrigger,  "std.r2")
        if let l3 = pad.leftThumbstickButton  { bind(l3, "std.l3") }
        if let r3 = pad.rightThumbstickButton { bind(r3, "std.r3") }
        bind(pad.buttonMenu, "std.menu")
        if let opt  = pad.buttonOptions { bind(opt,  "std.options") }
        if let home = pad.buttonHome    { bind(home, "std.home") }
    }

    private func refreshConnectionLabel() {
        var parts = [String]()
        if let g = gcConnectedName { parts.append(g) }
        parts.append(contentsOf: hidConnectedNames)
        let text = parts.isEmpty ? "No controller connected" : parts.joined(separator: ", ")
        let std = gcConnectedName != nil
        let left  = hidConnectedNames.contains { $0.contains("(L)") }
        let right = hidConnectedNames.contains { $0.contains("(R)") }
        DispatchQueue.main.async {
            self.connected = text
            self.hasStandard = std
            self.hasJoyConLeft = left
            self.hasJoyConRight = right
        }
    }

    private func handle(_ btn: ControllerButton, pressed: Bool) {
        let was = states[btn.id] ?? false
        states[btn.id] = pressed
        guard pressed && !was else { return }

        // CGEvent.post is thread-safe; emit synchronously to keep latency low.
        if store.enabled, store.recordingFor == nil,
           let action = store.mappings[btn.id] {
            emitter.emit(action)
        }

        // Throttle UI updates — saves redraw cost when buttons fire quickly.
        let now = CFAbsoluteTimeGetCurrent()
        if now - lastUIPressedUpdate >= Self.uiPressedMinInterval {
            lastUIPressedUpdate = now
            DispatchQueue.main.async { [weak self] in
                self?.lastPressed = btn
            }
        }
    }
}
