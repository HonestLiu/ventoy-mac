import Foundation

struct PartSlice: Hashable, Identifiable {
    let id: String
    let name: String?
    let size: UInt64
    let content: String?
}

struct VolumeSpace: Hashable {
    let total: UInt64
    let available: UInt64
    var used: UInt64 { total > available ? total - available : 0 }
}

struct DiskInfo: Identifiable, Hashable {
    let id: String
    let mediaName: String
    let size: UInt64
    let scheme: String?
    let parts: [PartSlice]
    let ventoyInstalled: Bool
    let ventoyVersion: String?
    let serialNumber: String?
    let busProtocol: String?
    let usbSpeedCode: Int?
    let dataSpace: VolumeSpace?

    var devPath: String { "/dev/" + id }
    var connectionString: String? {
        let proto = busProtocol?.trimmingCharacters(in: .whitespaces)
        let speed = usbSpeedCode.flatMap(DriveInfo.usbSpeedDescription)
        switch (proto?.isEmpty == false ? proto : nil, speed) {
        case let (p?, s?): return L("%@ · %@", p, s)
        case let (p?, nil): return p
        case let (nil, s?): return s
        default: return nil
        }
    }
    var sectorCount: UInt64 { size / 512 }
    var sizeString: String {
        ByteCountFormatter.string(fromByteCount: Int64(size), countStyle: .file)
    }
}

struct DataVolume: Equatable {
    let root: URL
    let uuid: String
}

enum DiskLister {
    static func dataVolume(for disk: DiskInfo) throws -> DataVolume {
        guard disk.ventoyInstalled, disk.parts.count == 2,
              let partition = disk.parts.first, partition.id == disk.id + "s1",
              partition.name != "VTOYEFI" else {
            throw ConfigurationError.unsupportedLayout
        }
        guard let info = diskutilPlist(["info", "-plist", partition.id]),
              info["ParentWholeDisk"] as? String == disk.id,
              info["VolumeName"] as? String != "VTOYEFI",
              let uuid = info["VolumeUUID"] as? String, !uuid.isEmpty else {
            throw ConfigurationError.disconnected
        }
        guard let point = info["MountPoint"] as? String, !point.isEmpty else {
            throw ConfigurationError.notMounted
        }
        return DataVolume(root: URL(fileURLWithPath: point, isDirectory: true), uuid: uuid)
    }

    static func externalDisks() -> [DiskInfo] {
        guard let dict = diskutilPlist(["list", "-plist", "external"]),
              let disks = dict["AllDisksAndPartitions"] as? [[String: Any]] else {
            return []
        }
        return disks.compactMap { d in
            guard let dev = d["DeviceIdentifier"] as? String,
                  let size = (d["Size"] as? NSNumber)?.uint64Value else {
                return nil
            }
            guard let info = diskutilPlist(["info", "-plist", dev]),
                  (info["Internal"] as? Bool) != true else {
                return nil
            }
            if (info["VirtualOrPhysical"] as? String) == "Virtual",
               !UserDefaults.standard.bool(forKey: AppSettings.showVirtualDisksKey) {
                return nil
            }
            let content = d["Content"] as? String
            let scheme: String?
            switch content {
            case "GUID_partition_scheme": scheme = "GPT"
            case "FDisk_partition_scheme": scheme = "MBR"
            default: scheme = nil
            }
            let rawParts = d["Partitions"] as? [[String: Any]] ?? []
            let slices: [PartSlice] = rawParts.enumerated().compactMap { i, p in
                guard let psize = (p["Size"] as? NSNumber)?.uint64Value else { return nil }
                return PartSlice(id: (p["DeviceIdentifier"] as? String) ?? "\(dev)p\(i)",
                                 name: p["VolumeName"] as? String,
                                 size: psize,
                                 content: p["Content"] as? String)
            }
            var vtoyPart = slices.first { $0.name == "VTOYEFI" }
            if vtoyPart == nil, slices.count == 2, scheme != nil,
               slices[1].size == 33_554_432 {
                vtoyPart = slices[1]
            }
            var version: String?
            if let vp = vtoyPart {
                version = ventoyVersion(partition: vp.id)
            }
            let name = ((info["MediaName"] as? String)
                        ?? (info["IORegistryEntryName"] as? String))?
                .trimmingCharacters(in: .whitespaces)
            let hardware = DriveInfo.hardware(bsdName: dev)
            let busProtocol = (info["BusProtocol"] as? String)?
                .trimmingCharacters(in: .whitespaces)
            var dataSpace: VolumeSpace?
            if vtoyPart != nil, slices.count == 2,
               slices[0].id == dev + "s1", slices[0].name != "VTOYEFI",
               let pInfo = diskutilPlist(["info", "-plist", slices[0].id]),
               let mountPoint = pInfo["MountPoint"] as? String, !mountPoint.isEmpty {
                dataSpace = volumeSpace(atPath: mountPoint)
            }
            return DiskInfo(id: dev,
                            mediaName: (name?.isEmpty == false ? name! : L("External disk")),
                            size: size,
                            scheme: scheme,
                            parts: slices,
                            ventoyInstalled: vtoyPart != nil,
                            ventoyVersion: version,
                            serialNumber: hardware.serialNumber,
                            busProtocol: (busProtocol?.isEmpty == false) ? busProtocol : nil,
                            usbSpeedCode: hardware.usbSpeedCode,
                            dataSpace: dataSpace)
        }
    }

    static func latestReleaseTag() async -> String? {
        let raw = ReleaseSource.current.apiURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: raw) else {
            return nil
        }
        var req = URLRequest(url: url)
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        guard let (data, _) = try? await URLSession.shared.data(for: req),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tag = obj["tag_name"] as? String else {
            return nil
        }
        return tag.hasPrefix("v") ? String(tag.dropFirst()) : tag
    }

    private static func ventoyVersion(partition: String) -> String? {
        guard let info = diskutilPlist(["info", "-plist", partition]),
              let mp = info["MountPoint"] as? String, !mp.isEmpty,
              let cfg = try? String(contentsOfFile: mp + "/grub/grub.cfg", encoding: .utf8),
              let start = cfg.range(of: "VENTOY_VERSION=\"") else {
            return nil
        }
        let rest = cfg[start.upperBound...]
        guard let end = rest.firstIndex(of: "\"") else { return nil }
        return String(rest[..<end])
    }

    private static func volumeSpace(atPath path: String) -> VolumeSpace? {
        let url = URL(fileURLWithPath: path, isDirectory: true)
        guard let values = try? url.resourceValues(forKeys: [
            .volumeTotalCapacityKey,
            .volumeAvailableCapacityKey,
            .volumeAvailableCapacityForImportantUsageKey,
        ]), let total = values.volumeTotalCapacity, total > 0 else {
            return nil
        }
        // Important-usage capacity can be reported as 0 on non-APFS volumes
        // such as the exFAT data partition, so fall back to the plain value.
        let important = values.volumeAvailableCapacityForImportantUsage ?? 0
        let plain = Int64(values.volumeAvailableCapacity ?? 0)
        let available = important > 0 ? important : plain
        return VolumeSpace(total: UInt64(total),
                           available: min(UInt64(max(available, 0)), UInt64(total)))
    }

    private static func diskutilPlist(_ args: [String]) -> [String: Any]? {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/sbin/diskutil")
        p.arguments = args
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = FileHandle.nullDevice
        do { try p.run() } catch { return nil }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        guard p.terminationStatus == 0 else { return nil }
        return (try? PropertyListSerialization.propertyList(from: data, format: nil)) as? [String: Any]
    }
}
