//
//  PlayStation3Pad+MacOS.swift
//  NucleantHID
//
//  macOS: a PlayStation 3 pad plugged in over USB. GameController lists it
//  and reads most of it, but never starts it, never tells it its player,
//  and leaves out its Select and PS buttons. Its HID device is opened here
//  for those, beside GameController, which goes on reading the rest.
//

#if os(macOS)
import Foundation
import GameController
import IOKit.hid

/// A PlayStation 3 pad's HID device: started until its input comes, its
/// lights set to its player, its Select and PS read.
final class PlayStation3Pad: NSObject {

    let device: IOHIDDevice
    /// What the device calls itself, which GameController takes as the
    /// `vendorName` of its controller.
    let name: String
    /// Its controller in GameController, once paired with it.
    weak var controller: GCController?
    /// Select and PS, as its last input report had them.
    private(set) var buttons: Set<GamepadButton> = []

    /// Told when Select or PS changes.
    private let buttonsChanged: (PlayStation3Pad) -> Void
    /// Whether its input has come.
    private var isSending = false
    /// The player its lights show.
    private var player: Int?
    private var startTimer: Timer?
    private static let reportSize = 64
    private let report = UnsafeMutablePointer<UInt8>.allocate(capacity: PlayStation3Pad.reportSize)

    init(device: IOHIDDevice, buttonsChanged: @escaping (PlayStation3Pad) -> Void) {
        self.device = device
        name = IOHIDDeviceGetProperty(device, kIOHIDProductKey as CFString) as? String ?? ""
        self.buttonsChanged = buttonsChanged
        super.init()
    }

    deinit {
        report.deallocate()
    }

    /// Hear its input and start it: now, then every second until its input
    /// comes — or its PS button is pressed, which one plugged in a while
    /// waits for.
    func open() {
        IOHIDDeviceRegisterInputReportCallback(device, report, Self.reportSize, { context, _, _, _, _, bytes, length in
            guard let context else { return }
            Unmanaged<PlayStation3Pad>.fromOpaque(context).takeUnretainedValue()
                .received(UnsafeBufferPointer(start: bytes, count: length))
        }, Unmanaged.passUnretained(self).toOpaque())
        start()
        let timer = Timer(timeInterval: 1, target: self, selector: #selector(start), userInfo: nil, repeats: true)
        RunLoop.main.add(timer, forMode: .common)
        startTimer = timer
    }

    /// Stop hearing it: it went away, or the system did.
    func close() {
        startTimer?.invalidate()
        startTimer = nil
        IOHIDDeviceRegisterInputReportCallback(device, report, Self.reportSize, nil, nil)
    }

    /// Its lights to `player`'s, 0…3; the first for none.
    func show(player: Int?) {
        self.player = player
        if isSending { send(PlayStation3Report.lights(player: player)) }
    }

    @objc private func start() {
        for feature in PlayStation3Report.startFeatures {
            var bytes = [UInt8](repeating: 0, count: feature.length)
            var length = CFIndex(feature.length)
            _ = IOHIDDeviceGetReport(device, kIOHIDReportTypeFeature, CFIndex(feature.id), &bytes, &length)
        }
        send(PlayStation3Report.startOutput)
    }

    private func received(_ bytes: UnsafeBufferPointer<UInt8>) {
        if !isSending {
            isSending = true
            startTimer?.invalidate()
            startTimer = nil
            send(PlayStation3Report.lights(player: player))
        }
        guard let input = PlayStation3Report(bytes), input.buttons != buttons else { return }
        buttons = input.buttons
        buttonsChanged(self)
    }

    /// An output report; its first byte is its number.
    private func send(_ output: [UInt8]) {
        output.withUnsafeBufferPointer { bytes in
            _ = IOHIDDeviceSetReport(device, kIOHIDReportTypeOutput, CFIndex(bytes[0]), bytes.baseAddress!, bytes.count)
        }
    }
}
#endif
