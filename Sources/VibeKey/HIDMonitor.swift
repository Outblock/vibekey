import Foundation
import IOKit.hid

/// A button press or release coming from a HID device.
struct ButtonEvent {
    var source: ButtonSource
    var pressed: Bool
}

/// Watches consumer-control / telephony HID devices (media-key style buttons such as
/// the DJI Mic receiver). Devices with active mappings can be *seized*, so macOS no
/// longer sees their original action (volume, play/pause…).
final class HIDMonitor {
    final class Device {
        let ref: IOHIDDevice
        let vendorID: Int
        let productID: Int
        let name: String
        let registryID: UInt64
        var seized = false
        var opened = false
        var seizeRefused = false     // macOS refused exclusive access (keyboards)
        var pressed: Set<Int> = []   // (page << 16 | usage) currently down

        init(ref: IOHIDDevice) {
            self.ref = ref
            vendorID = Self.int(ref, kIOHIDVendorIDKey)
            productID = Self.int(ref, kIOHIDProductIDKey)
            name = (IOHIDDeviceGetProperty(ref, kIOHIDProductKey as CFString) as? String) ?? "HID Device"
            var id: UInt64 = 0
            IORegistryEntryGetRegistryEntryID(IOHIDDeviceGetService(ref), &id)
            registryID = id
        }

        static func int(_ d: IOHIDDevice, _ key: String) -> Int {
            (IOHIDDeviceGetProperty(d, key as CFString) as? NSNumber)?.intValue ?? 0
        }
    }

    var onEvent: ((ButtonEvent) -> Void)?
    var onDevicesChanged: (() -> Void)?
    private(set) var devices: [Device] = []
    private let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))

    func start() {
        let matching: [[String: Any]] = [
            [kIOHIDDeviceUsagePageKey: 0x0C],   // Consumer Control (media keys)
            [kIOHIDDeviceUsagePageKey: 0x0B],   // Telephony (headset hook buttons)
            // Keypads, page turners and macro pads that present as keyboards (e.g. Free3).
            // The Mac's own keyboard is skipped (Built-In); others are only seized once mapped.
            [kIOHIDDeviceUsagePageKey: 0x01, kIOHIDDeviceUsageKey: 0x06],
        ]
        IOHIDManagerSetDeviceMatchingMultiple(manager, matching as CFArray)
        let ctx = Unmanaged.passUnretained(self).toOpaque()
        IOHIDManagerRegisterDeviceMatchingCallback(manager, { ctx, _, _, device in
            Unmanaged<HIDMonitor>.fromOpaque(ctx!).takeUnretainedValue().added(device)
        }, ctx)
        IOHIDManagerRegisterDeviceRemovalCallback(manager, { ctx, _, _, device in
            Unmanaged<HIDMonitor>.fromOpaque(ctx!).takeUnretainedValue().removed(device)
        }, ctx)
        IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
        IOHIDManagerOpen(manager, IOOptionBits(kIOHIDOptionsTypeNone))
    }

    /// Seize exactly the devices whose (vid, pid) is in `wanted`; release the rest.
    func setSeized(_ wanted: Set<[Int]>) {
        for d in devices {
            let want = wanted.contains([d.vendorID, d.productID])
            if want != d.seized && !(want && d.seizeRefused) { reopen(d, seize: want) }
        }
    }

    /// Reconnect every device, e.g. after Input Monitoring was granted.
    func reopenAll() {
        for d in devices { reopen(d, seize: d.seized) }
    }

    // MARK: - Private

    private func added(_ ref: IOHIDDevice) {
        if (IOHIDDeviceGetProperty(ref, kIOHIDBuiltInKey as CFString) as? Bool) == true { return }
        let d = Device(ref: ref)
        // Vendor 0 = the Mac's own headphone-jack controls, not an external device.
        guard d.vendorID != 0 else { return }
        // Matching on several usage pages can hand us the same service twice.
        guard !devices.contains(where: { $0.ref === ref || $0.registryID == d.registryID }) else { return }
        devices.append(d)
        reopen(d, seize: false)
        onDevicesChanged?()
    }

    private func removed(_ ref: IOHIDDevice) {
        var id: UInt64 = 0
        IORegistryEntryGetRegistryEntryID(IOHIDDeviceGetService(ref), &id)
        guard let i = devices.firstIndex(where: { $0.ref === ref || $0.registryID == id }) else { return }
        let d = devices.remove(at: i)
        // Release anything still held so a hold-mode shortcut can't get stuck.
        for key in d.pressed { emit(d, page: key >> 16, usage: key & 0xFFFF, pressed: false) }
        onDevicesChanged?()
    }

    private func reopen(_ d: Device, seize: Bool) {
        if d.opened { IOHIDDeviceClose(d.ref, IOOptionBits(kIOHIDOptionsTypeNone)) }
        let opts = IOOptionBits(seize ? kIOHIDOptionsTypeSeizeDevice : kIOHIDOptionsTypeNone)
        var r = IOHIDDeviceOpen(d.ref, opts)
        if seize && r != kIOReturnSuccess {
            // macOS won't let apps seize keyboards (kIOReturnNotPrivileged): listen without seizing
            // rather than leave the device closed and deaf.
            Log.write("open \(d.name) seize refused 0x\(String(UInt32(bitPattern: r), radix: 16)), listening only")
            r = IOHIDDeviceOpen(d.ref, IOOptionBits(kIOHIDOptionsTypeNone))
            d.opened = r == kIOReturnSuccess
            d.seized = false
            d.seizeRefused = true
        } else {
            d.opened = r == kIOReturnSuccess
        }
        d.seized = seize && d.opened
        Log.write("open \(d.name) seize=\(seize) result=0x\(String(UInt32(bitPattern: r), radix: 16))")
        let ctx = Unmanaged.passUnretained(self).toOpaque()
        IOHIDDeviceRegisterInputValueCallback(d.ref, { ctx, _, sender, value in
            Unmanaged<HIDMonitor>.fromOpaque(ctx!).takeUnretainedValue().input(sender, value)
        }, ctx)
        IOHIDDeviceScheduleWithRunLoop(d.ref, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
    }

    private func input(_ sender: UnsafeMutableRawPointer?, _ value: IOHIDValue) {
        let element = IOHIDValueGetElement(value)
        let page = Int(IOHIDElementGetUsagePage(element))
        let usage = Int(IOHIDElementGetUsage(element))
        if UserDefaults.standard.bool(forKey: "rawLog") {
            Log.write(String(format: "raw page=0x%X usage=0x%X len=%d value=%ld", page, usage,
                             IOHIDValueGetLength(value), IOHIDValueGetIntegerValue(value)))
        }
        guard page != 0, usage != 0, usage < 0xFFFF, IOHIDValueGetLength(value) <= 4 else { return }
        // Skip pointer axes and fake touch/digitizer data some keypads (e.g. Free3) report,
        // and keyboard error codes (ErrorRollOver etc).
        if page == 0x01 && usage < 0x80 { return }
        if page == 0x0D { return }
        if page == 0x07 && usage < 0x04 { return }
        let device = IOHIDElementGetDevice(element)
        var id: UInt64 = 0
        IORegistryEntryGetRegistryEntryID(IOHIDDeviceGetService(device), &id)
        guard let d = devices.first(where: { $0.ref === device || $0.registryID == id }) else { return }
        let pressed = IOHIDValueGetIntegerValue(value) != 0
        let key = page << 16 | usage
        // Report only real transitions (devices repeat values in every report).
        if pressed { guard d.pressed.insert(key).inserted else { return } }
        else { guard d.pressed.remove(key) != nil else { return } }
        emit(d, page: page, usage: usage, pressed: pressed)
    }

    private func emit(_ d: Device, page: Int, usage: Int, pressed: Bool) {
        let src = ButtonSource(vendorID: d.vendorID, productID: d.productID,
                               usagePage: page, usage: usage, deviceName: d.name)
        onEvent?(ButtonEvent(source: src, pressed: pressed))
    }
}
