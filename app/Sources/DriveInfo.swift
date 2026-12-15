import Foundation
import IOKit

/// Hardware details of an external disk that diskutil does not report:
/// the USB serial number and the negotiated USB link speed.
enum DriveInfo {
    struct Hardware {
        let serialNumber: String?
        let usbSpeedCode: Int?
    }

    static func hardware(bsdName: String) -> Hardware {
        let empty = Hardware(serialNumber: nil, usbSpeedCode: nil)
        guard let matching = IOBSDNameMatching(kIOMainPortDefault, 0, bsdName) else {
            return empty
        }
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iterator) == KERN_SUCCESS else {
            return empty
        }
        defer { IOObjectRelease(iterator) }

        var serial: String?
        var speed: Int?
        while case let service = IOIteratorNext(iterator), service != 0 {
            defer { IOObjectRelease(service) }
            if serial == nil {
                serial = (property(service, "USB Serial Number") as? String)
                    ?? (property(service, "Serial Number") as? String)
            }
            if speed == nil {
                speed = (property(service, "Device Speed") as? NSNumber)?.intValue
            }
            if serial != nil && speed != nil { break }
        }

        let trimmed = serial?.trimmingCharacters(in: .whitespacesAndNewlines)
        return Hardware(serialNumber: (trimmed?.isEmpty == false) ? trimmed : nil,
                        usbSpeedCode: speed)
    }

    /// Localized description of the IOKit `Device Speed` value.
    static func usbSpeedDescription(_ code: Int) -> String? {
        switch code {
        case 0: return L("USB 1.x Low Speed (1.5 Mb/s)")
        case 1: return L("USB 1.x Full Speed (12 Mb/s)")
        case 2: return L("USB 2.0 High Speed (480 Mb/s)")
        case 3: return L("USB 3.x Gen 1 (5 Gb/s)")
        case 4: return L("USB 3.2 Gen 2 (10 Gb/s)")
        case 5: return L("USB 3.2 Gen 2x2 (20 Gb/s)")
        default: return nil
        }
    }

    private static func property(_ service: io_service_t, _ key: String) -> Any? {
        IORegistryEntrySearchCFProperty(
            service,
            kIOServicePlane,
            key as CFString,
            kCFAllocatorDefault,
            IOOptionBits(kIORegistryIterateRecursively | kIORegistryIterateParents)
        )
    }
}
