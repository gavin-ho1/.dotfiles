// Live Wallpaper: a web page as the desktop wallpaper, covering the whole screen,
// the menu bar and the notch's strip included.
// `wallpapers` holds section folders, each holding one folder per wallpaper with an index.html
// in it; sections.json there lists the sections in order. Pick one from the menu-bar icon or
// the settings window; opening the app again while it runs shows the window.

import Accelerate
import AppKit
import Combine
import CoreMedia
import IOKit
import IOKit.ps
import ScreenCaptureKit
import ServiceManagement
import SwiftUI
import WebKit

let wallpapers = URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Projects/ascii-wallpapers")

struct Section: Identifiable, Hashable {
	let name: String
	let paths: [String] // "section/name"
	var id: String { name }
}

// What the menu and the window both show and change. Choices persist in UserDefaults.
final class Store: ObservableObject {
	@Published var sections: [Section] = []
	@Published var chosen: String? { didSet { UserDefaults.standard.set(chosen, forKey: "chosen") } }
	@Published var showIcon: Bool { didSet { UserDefaults.standard.set(showIcon, forKey: "showIcon") } }
	// How fast the wallpaper's animation runs: 1 is as written.
	@Published var speed: Double { didSet { UserDefaults.standard.set(speed, forKey: "speed") } }
	// How the chip wallpapers are drawn (chips/live.js and build-chips.mjs): style "hd" or
	// "dithered"; view "flat", "scope", "3d", "layers" or "xray"; whether the 3D views lean with the
	// mouse; how strongly power shows as heat; whether blocks are named, with live numbers.
	@Published var chipStyle: String { didSet { UserDefaults.standard.set(chipStyle, forKey: "chipStyle") } }
	@Published var chipView: String { didSet { UserDefaults.standard.set(chipView, forKey: "chipView") } }
	@Published var chipMouse: Bool { didSet { UserDefaults.standard.set(chipMouse, forKey: "chipMouse") } }
	// how far the 3D views lean with the mouse, and how quickly they follow it (per second)
	@Published var chipTilt: Double { didSet { UserDefaults.standard.set(chipTilt, forKey: "chipTilt") } }
	@Published var chipResponse: Double { didSet { UserDefaults.standard.set(chipResponse, forKey: "chipResponse") } }
	@Published var chipSpin: Double { didSet { UserDefaults.standard.set(chipSpin, forKey: "chipSpin") } }
	@Published var chipHeat: Double { didSet { UserDefaults.standard.set(chipHeat, forKey: "chipHeat") } }
	@Published var chipLabels: Bool { didSet { UserDefaults.standard.set(chipLabels, forKey: "chipLabels") } }
	// Live wallpapers: whether they hear what the Mac is playing (ScreenCaptureKit, needs Screen
	// Recording permission), and whether windows get a frosted, blurred backing over the wallpaper.
	@Published var audio: Bool { didSet { UserDefaults.standard.set(audio, forKey: "audio") } }
	@Published var frost: Bool { didSet { UserDefaults.standard.set(frost, forKey: "frost") } }
	@Published var launchAtLogin: Bool {
		didSet {
			guard launchAtLogin != (SMAppService.mainApp.status == .enabled) else { return }
			do {
				if launchAtLogin {
					try SMAppService.mainApp.register()
				} else {
					try SMAppService.mainApp.unregister()
				}
			} catch {
				launchAtLogin = SMAppService.mainApp.status == .enabled
			}
		}
	}

	init() {
		chosen = UserDefaults.standard.string(forKey: "chosen")
		showIcon = UserDefaults.standard.object(forKey: "showIcon") as? Bool ?? true
		speed = UserDefaults.standard.object(forKey: "speed") as? Double ?? 1
		chipStyle = UserDefaults.standard.string(forKey: "chipStyle") ?? "hd"
		chipView = UserDefaults.standard.string(forKey: "chipView") ?? "flat"
		chipMouse = UserDefaults.standard.object(forKey: "chipMouse") as? Bool ?? true
		chipTilt = UserDefaults.standard.object(forKey: "chipTilt") as? Double ?? 1
		chipResponse = UserDefaults.standard.object(forKey: "chipResponse") as? Double ?? 5
		chipSpin = UserDefaults.standard.object(forKey: "chipSpin") as? Double ?? 0
		chipHeat = UserDefaults.standard.object(forKey: "chipHeat") as? Double ?? 1
		chipLabels = UserDefaults.standard.bool(forKey: "chipLabels")
		audio = UserDefaults.standard.bool(forKey: "audio")
		frost = UserDefaults.standard.bool(forKey: "frost")
		if UserDefaults.standard.object(forKey: "didConfigureLaunchAtLogin") == nil {
			UserDefaults.standard.set(true, forKey: "didConfigureLaunchAtLogin")
			try? SMAppService.mainApp.register()
		}
		launchAtLogin = SMAppService.mainApp.status == .enabled
		scan()
		if chosen == nil || !available.contains(chosen!) { chosen = available.first }
	}

	var available: [String] { sections.flatMap(\.paths) }

	// Sections in the order sections.json gives (any it leaves out come after, alphabetically),
	// wallpapers alphabetically.
	func scan() {
		let fm = FileManager.default
		let folders = ((try? fm.contentsOfDirectory(atPath: wallpapers.path)) ?? [])
			.filter { var dir: ObjCBool = false; return fm.fileExists(atPath: wallpapers.appendingPathComponent($0).path, isDirectory: &dir) && dir.boolValue }
		let listed = (try? JSONDecoder().decode([String].self, from: Data(contentsOf: wallpapers.appendingPathComponent("sections.json")))) ?? []
		let order = listed.filter(folders.contains) + folders.filter { !listed.contains($0) }.sorted()
		sections = order.compactMap { section in
			let names = ((try? fm.contentsOfDirectory(atPath: wallpapers.appendingPathComponent(section).path)) ?? [])
				.filter { fm.fileExists(atPath: wallpapers.appendingPathComponent("\(section)/\($0)/index.html").path) }
				.sorted()
			return names.isEmpty ? nil : Section(name: section, paths: names.map { "\(section)/\($0)" })
		}
	}
}

func title(_ path: String) -> String { String(path.split(separator: "/").last ?? "") }

let speeds: [Double] = [0.25, 0.5, 0.75, 1, 1.5, 2, 3, 4]

func speedTitle(_ speed: Double) -> String { String(format: "%g×", speed) }

// Runs before the page's own scripts: performance.now, requestAnimationFrame's timestamps and
// timer delays run at `speed`, so pages that animate by them speed up or slow down. Date is left
// alone, so clocks still tell the time. __liveWallpaperSpeed changes the speed without a jump.
// The chip settings' choices, as menus and pickers show them.
let chipViews = [("flat", "Flat"), ("scope", "Microscope"), ("3d", "3D"), ("layers", "Layers"), ("xray", "X-ray")]
let chipStyles = [("hd", "Full Resolution"), ("dithered", "Dithered")]
let chipHeats = [(0.5, "Subtle"), (1.0, "Normal"), (1.6, "Strong")]
let chipTilts = [(0.5, "Subtle"), (1.0, "Normal"), (2.0, "Strong")]
let chipResponses = [(2.0, "Smooth"), (5.0, "Normal"), (30.0, "Instant")]
let chipSpins = [(0.0, "Off"), (0.12, "Slow"), (0.3, "Normal"), (0.65, "Fast"), (1.2, "Rapid")]

// Runs before a page's own scripts: the chip settings, for the chip wallpapers to read.
func chipScript(_ store: Store) -> String {
	String(format: "window.liveWallpaperChip = { style: \"%@\", view: \"%@\", mouse: %@, tilt: %g, response: %g, spin: %g, heat: %g };",
	       store.chipStyle, store.chipView, store.chipMouse ? "true" : "false", store.chipTilt, store.chipResponse, store.chipSpin, store.chipHeat)
}

func speedScript(_ speed: Double) -> String {
	"""
	(() => {
		const realNow = performance.now.bind(performance);
		let speed = \(speed), realAt = realNow(), warpedAt = realAt;
		const warp = (real) => warpedAt + (real - realAt) * speed;
		performance.now = () => warp(realNow());
		const raf = window.requestAnimationFrame.bind(window);
		window.requestAnimationFrame = (cb) => raf((t) => cb(warp(t)));
		const timeout = window.setTimeout.bind(window), interval = window.setInterval.bind(window);
		window.setTimeout = (f, d, ...rest) => timeout(f, (d || 0) / speed, ...rest);
		window.setInterval = (f, d, ...rest) => interval(f, (d || 0) / speed, ...rest);
		window.__liveWallpaperSpeed = (s) => { const real = realNow(); warpedAt = warp(real); realAt = real; speed = s; };
	})();
	"""
}

struct SettingsView: View {
	@ObservedObject var store: Store
	let reload: () -> Void
	@State private var section: String?

	var body: some View {
		NavigationSplitView {
			List(store.sections, selection: $section) { s in
				HStack {
					Text(s.name)
					Spacer()
					Text("\(s.paths.count)").foregroundStyle(.secondary)
				}
				.tag(s.name)
			}
			.navigationSplitViewColumnWidth(min: 150, ideal: 170)
		} detail: {
			let paths = store.sections.first { $0.name == section }?.paths ?? []
			List(paths, id: \.self, selection: Binding(get: { store.chosen }, set: { if let p = $0 { store.chosen = p } })) { path in
				Text(title(path)).tag(path)
			}
			.navigationTitle(section ?? "Live Wallpaper")
		}
		.toolbar {
			ToolbarItemGroup {
				Toggle("Start at login", isOn: $store.launchAtLogin).toggleStyle(.switch)
				Toggle("Show menu bar icon", isOn: $store.showIcon).toggleStyle(.switch)
				Picker("Speed", selection: $store.speed) {
					ForEach(speeds, id: \.self) { Text(speedTitle($0)).tag($0) }
				}
				.help("Animation speed")
				Menu("Chip", systemImage: "cpu") {
					Picker("View", selection: $store.chipView) { ForEach(chipViews, id: \.0) { Text($0.1).tag($0.0) } }
					Picker("Style", selection: $store.chipStyle) { ForEach(chipStyles, id: \.0) { Text($0.1).tag($0.0) } }
					Picker("Heat", selection: $store.chipHeat) { ForEach(chipHeats, id: \.0) { Text($0.1).tag($0.0) } }
					Toggle("Mouse Tilt", isOn: $store.chipMouse)
					Picker("Tilt", selection: $store.chipTilt) { ForEach(chipTilts, id: \.0) { Text($0.1).tag($0.0) } }
					Picker("Response", selection: $store.chipResponse) { ForEach(chipResponses, id: \.0) { Text($0.1).tag($0.0) } }
					Picker("Spin", selection: $store.chipSpin) { ForEach(chipSpins, id: \.0) { Text($0.1).tag($0.0) } }
					Toggle("Labels", isOn: $store.chipLabels)
				}
				.help("How the chip wallpapers are drawn")
				Button("Reload", systemImage: "arrow.clockwise", action: reload)
				Button("Open Folder", systemImage: "folder") { NSWorkspace.shared.open(wallpapers) }
			}
		}
		.onAppear { section = section ?? store.chosen?.split(separator: "/").first.map(String.init) ?? store.sections.first?.name }
		.frame(minWidth: 520, minHeight: 360)
	}
}

// IOReport: the counters powermetrics reads (power by part of the chip, time spent at each
// clock speed), readable without root. It is private to macOS, so it is looked up at run time;
// if it is missing or changes, change() returns nothing and the rest carries on.
final class Report {
	private typealias Copy = @convention(c) (CFString?, CFString?, UInt64, UInt64, UInt64) -> Unmanaged<CFDictionary>?
	private typealias Subscribe = @convention(c) (UnsafeMutableRawPointer?, CFMutableDictionary, UnsafeMutablePointer<Unmanaged<CFMutableDictionary>?>, UInt64, CFTypeRef?) -> OpaquePointer?
	private typealias Samples = @convention(c) (OpaquePointer, CFMutableDictionary, CFTypeRef?) -> Unmanaged<CFDictionary>?
	private typealias Delta = @convention(c) (CFDictionary, CFDictionary, CFTypeRef?) -> Unmanaged<CFDictionary>?
	private typealias Text = @convention(c) (CFDictionary) -> Unmanaged<CFString>?
	private typealias Value = @convention(c) (CFDictionary, Int32) -> Int64
	private typealias Count = @convention(c) (CFDictionary) -> Int32
	private typealias StateName = @convention(c) (CFDictionary, Int32) -> Unmanaged<CFString>?
	private static let lib = dlopen("/usr/lib/libIOReport.dylib", RTLD_NOW)
	private static func fn<T>(_ symbol: String, _: T.Type) -> T? { lib.flatMap { dlsym($0, symbol) }.map { unsafeBitCast($0, to: T.self) } }
	private static let samples = fn("IOReportCreateSamples", Samples.self), delta = fn("IOReportCreateSamplesDelta", Delta.self)
	private static let channelName = fn("IOReportChannelGetChannelName", Text.self), unitLabel = fn("IOReportChannelGetUnitLabel", Text.self)
	private static let integer = fn("IOReportSimpleGetIntegerValue", Value.self), stateCount = fn("IOReportStateGetCount", Count.self)
	private static let stateName = fn("IOReportStateGetNameForIndex", StateName.self), residency = fn("IOReportStateGetResidency", Value.self)
	private var subscription: OpaquePointer?, channels: CFMutableDictionary?, last: CFDictionary?

	init(group: String, subgroup: String? = nil) {
		guard let copy = Self.fn("IOReportCopyChannelsInGroup", Copy.self), let subscribe = Self.fn("IOReportCreateSubscription", Subscribe.self),
		      let found = copy(group as CFString, subgroup as CFString?, 0, 0, 0)?.takeRetainedValue(),
		      let all = CFDictionaryCreateMutableCopy(nil, 0, found) else { return }
		var chosen: Unmanaged<CFMutableDictionary>?
		subscription = subscribe(nil, all, &chosen, 0, nil)
		channels = chosen?.takeRetainedValue()
	}

	// The channels' changes since the last call.
	func change() -> [CFDictionary] {
		guard let subscription, let channels, let samples = Self.samples, let delta = Self.delta,
		      let now = samples(subscription, channels, nil)?.takeRetainedValue() else { return [] }
		defer { last = now }
		guard let last, let change = delta(last, now, nil)?.takeRetainedValue(),
		      let list = (change as NSDictionary)["IOReportChannels"] as? [NSDictionary] else { return [] }
		return list.map { $0 as CFDictionary }
	}

	static func name(_ c: CFDictionary) -> String { channelName?(c)?.takeUnretainedValue() as String? ?? "" }
	// A power channel's energy in joules.
	static func joules(_ c: CFDictionary) -> Double {
		let scale: Double = switch unitLabel?(c)?.takeUnretainedValue() as String? { case "mJ": 1e-3; case "uJ": 1e-6; case "nJ": 1e-9; default: 0 }
		return Double(integer?(c, 0) ?? 0) * scale
	}
	// A state channel's time in each state, by state name, in order.
	static func states(_ c: CFDictionary) -> [(String, Int64)] {
		guard let stateCount, let stateName, let residency else { return [] }
		return (0..<stateCount(c)).map { (stateName(c, $0)?.takeUnretainedValue() as String? ?? "", residency(c, $0)) }
	}
}

// The clock speeds, in MHz, of the performance states of a part of the chip, as the power manager
// lists them: voltage-states1 the efficiency cores', 5 the performance cores', 9 the GPU's.
func clockTable(_ key: String) -> [Double] {
	let pmgr = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceNameMatching("pmgr"))
	defer { IOObjectRelease(pmgr) }
	guard pmgr != 0, let data = IORegistryEntryCreateCFProperty(pmgr, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? Data else { return [] }
	return stride(from: 0, to: data.count - 7, by: 8).map { i in
		Double(data[i ..< i + 4].enumerated().reduce(UInt32(0)) { $0 | UInt32($1.element) << (8 * UInt32($1.offset)) }) / 1e6
	}
}

// A core's or the GPU's average clock while it was running, from its time in each state:
// states past the first (idle or off) go with the table's speeds in order, from `skip` on.
func averageClock(_ states: [(String, Int64)], _ table: [Double], skip: Int) -> Double {
	var time = 0.0, sum = 0.0
	for (i, (_, t)) in states.enumerated().dropFirst() where i - 1 + skip < table.count {
		time += Double(t); sum += Double(t) * table[i - 1 + skip]
	}
	return time > 0 ? sum / time : 0
}

// The die's temperature, from the SoC's own sensors (PMU tdie*), through the HID event system as
// monitoring apps read it, without root. Private to macOS, so looked up at run time; nil if missing.
final class Thermometer {
	private typealias Create = @convention(c) (CFAllocator?) -> OpaquePointer?
	private typealias Match = @convention(c) (OpaquePointer, CFDictionary) -> Int32
	private typealias Services = @convention(c) (OpaquePointer) -> Unmanaged<CFArray>?
	private typealias Property = @convention(c) (OpaquePointer, CFString) -> Unmanaged<CFTypeRef>?
	private typealias Event = @convention(c) (OpaquePointer, Int64, Int32, Int64) -> OpaquePointer?
	private typealias Float = @convention(c) (OpaquePointer, Int32) -> Double
	private var sensors: [OpaquePointer] = []
	private var event: Event?, value: Float?

	init() {
		guard let lib = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_NOW) else { return }
		func fn<T>(_ symbol: String, _: T.Type) -> T? { dlsym(lib, symbol).map { unsafeBitCast($0, to: T.self) } }
		guard let create = fn("IOHIDEventSystemClientCreate", Create.self), let match = fn("IOHIDEventSystemClientSetMatching", Match.self),
		      let services = fn("IOHIDEventSystemClientCopyServices", Services.self), let property = fn("IOHIDServiceClientCopyProperty", Property.self),
		      let client = create(kCFAllocatorDefault) else { return }
		// temperature sensors: vendor usage page 0xff00, usage 5
		_ = match(client, ["PrimaryUsagePage": 0xff00, "PrimaryUsage": 5] as CFDictionary)
		let all = (services(client)?.takeRetainedValue() as? [AnyObject]) ?? []
		sensors = all.map { OpaquePointer(Unmanaged.passUnretained($0).toOpaque()) }.filter { s in
			(property(s, "Product" as CFString)?.takeRetainedValue() as? String)?.contains("tdie") == true
		}
		withExtendedLifetime(all) {}
		self.all = all
		event = fn("IOHIDServiceClientCopyEvent", Event.self); value = fn("IOHIDEventGetFloatValue", Float.self)
	}
	private var all: [AnyObject] = []

	// The hottest die sensor, in degrees C.
	func read() -> Double? {
		guard let event, let value else { return nil }
		let temps = sensors.compactMap { s -> Double? in
			guard let e = event(s, 15, 0, 0) else { return nil } // kIOHIDEventTypeTemperature
			defer { Unmanaged<AnyObject>.fromOpaque(UnsafeRawPointer(e)).release() }
			let t = value(e, 15 << 16)
			return t > 0 && t < 150 ? t : nil
		}
		return temps.max()
	}
}

// What the Mac is doing, for wallpapers that show it (the chips, through chips/live.js): each
// core's load (efficiency cores first, as macOS numbers them), the GPU's, and disk and network
// traffic. Each reading is the change since the one before.
final class Activity {
	private var cpu: [(busy: UInt64, total: UInt64)] = []
	private var disk: UInt64 = 0, net: [String: (UInt32, UInt32)] = [:], at = Date()
	private let energy = Report(group: "Energy Model")
	private let coreStates = Report(group: "CPU Stats", subgroup: "CPU Core Performance States")
	private let gpuStates = Report(group: "GPU Stats", subgroup: "GPU Performance States")
	private let eTable = clockTable("voltage-states1-sram"), pTable = clockTable("voltage-states5-sram"), gTable = clockTable("voltage-states9-sram")
	private let thermometer = Thermometer()

	func sample() -> String {
		let now = Date(), seconds = max(0.05, now.timeIntervalSince(at))
		at = now
		// cores: time busy over all time, since last time
		var count: natural_t = 0, size: mach_msg_type_number_t = 0
		var info: processor_info_array_t?
		var loads: [Double] = []
		if host_processor_info(mach_host_self(), PROCESSOR_CPU_LOAD_INFO, &count, &info, &size) == KERN_SUCCESS, let info {
			let now = (0..<Int(count)).map { i -> (busy: UInt64, total: UInt64) in
				let tick = { (state: Int32) in UInt64(UInt32(bitPattern: info[Int(CPU_STATE_MAX) * i + Int(state)])) }
				let busy = tick(CPU_STATE_USER) + tick(CPU_STATE_SYSTEM) + tick(CPU_STATE_NICE)
				return (busy, busy + tick(CPU_STATE_IDLE))
			}
			vm_deallocate(mach_task_self_, vm_address_t(bitPattern: info), vm_size_t(Int(size) * MemoryLayout<integer_t>.stride))
			if cpu.count == now.count {
				loads = zip(now, cpu).map { n, o in n.total > o.total ? Double(n.busy &- o.busy) / Double(n.total - o.total) : 0 }
			}
			cpu = now
		}
		// the GPU, as the driver reports it
		var gpu = 0.0
		each("IOAccelerator") { service in
			if let stats = IORegistryEntryCreateCFProperty(service, "PerformanceStatistics" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? [String: Any],
			   let use = stats["Device Utilization %"] as? Int {
				gpu = max(gpu, Double(use) / 100)
			}
		}
		// disk: bytes read and written by every drive
		var bytes: UInt64 = 0
		each("IOBlockStorageDriver") { service in
			if let stats = IORegistryEntryCreateCFProperty(service, "Statistics" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? [String: Any] {
				bytes += (stats["Bytes (Read)"] as? UInt64 ?? 0) + (stats["Bytes (Write)"] as? UInt64 ?? 0)
			}
		}
		let diskRate = disk == 0 ? 0 : Double(bytes &- disk) / seconds
		disk = bytes
		// network: bytes in and out of every interface but loopback (32-bit counters: changes wrap)
		var netBytes: UInt64 = 0, seen: [String: (UInt32, UInt32)] = [:]
		var list: UnsafeMutablePointer<ifaddrs>?
		if getifaddrs(&list) == 0 {
			var p = list
			while let a = p {
				defer { p = a.pointee.ifa_next }
				guard a.pointee.ifa_addr?.pointee.sa_family == UInt8(AF_LINK), let data = a.pointee.ifa_data else { continue }
				let name = String(cString: a.pointee.ifa_name)
				if name.hasPrefix("lo") { continue }
				let d = data.assumingMemoryBound(to: if_data.self).pointee
				if let (i, o) = net[name] { netBytes += UInt64(d.ifi_ibytes &- i) + UInt64(d.ifi_obytes &- o) }
				seen[name] = (d.ifi_ibytes, d.ifi_obytes)
			}
			freeifaddrs(list)
		}
		net = seen
		// power, in watts: each core (ECPU0-3 are cpu0-3, PCPU0-3 cpu4-7), the GPU, the neural
		// engine, memory, the media engines (camera, video encode and decode), the display engines
		var w: [String: Double] = [:]
		for c in energy.change() { w[Report.name(c), default: 0] += Report.joules(c) / seconds }
		let coreNames = (0..<4).map { "ECPU\($0)" } + (0..<4).map { "PCPU\($0)" }
		// each core's average clock while running, and the GPU's
		var mhz = [Double](repeating: 0, count: 8), gmhz = 0.0
		for c in coreStates.change() {
			let n = Report.name(c)
			guard let i = coreNames.firstIndex(of: n) else { continue }
			mhz[i] = averageClock(Report.states(c), i < 4 ? eTable : pTable, skip: 0)
		}
		for c in gpuStates.change() where Report.name(c) == "GPUPH" { gmhz = averageClock(Report.states(c), gTable, skip: 1) }
		let join = { (v: [Double], f: String) in v.map { String(format: f, $0) }.joined(separator: ",") }
		let parts = [
			"\"cpu\":[\(join(loads, "%.3f"))]", String(format: "\"gpu\":%.3f,\"disk\":%.0f,\"net\":%.0f", gpu, diskRate, Double(netBytes) / seconds),
			"\"coreW\":[\(join(coreNames.map { w[$0] ?? 0 }, "%.3f"))]",
			String(format: "\"gpuW\":%.3f,\"ane\":%.3f,\"dram\":%.3f,\"media\":%.3f,\"display\":%.3f", w["GPU"] ?? 0, w["ANE"] ?? 0, w["DRAM"] ?? 0,
				(w["ISP"] ?? 0) + (w["AVE"] ?? 0) + (w["VDEC"] ?? 0), (w["DISP"] ?? 0) + (w["DISPEXT"] ?? 0)),
			"\"mhz\":[\(join(mhz, "%.0f"))]", String(format: "\"gmhz\":%.0f", gmhz),
			"\"maxMhz\":[\(join([eTable.last ?? 1, pTable.last ?? 1, gTable.last ?? 1], "%.0f"))]",
			String(format: "\"dieC\":%.1f", thermometer.read() ?? 0),
		]
		return "{" + parts.joined(separator: ",") + "}"
	}

	private func each(_ cls: String, _ body: (io_object_t) -> Void) {
		var it: io_iterator_t = 0
		guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching(cls), &it) == KERN_SUCCESS else { return }
		while case let service = IOIteratorNext(it), service != 0 {
			body(service)
			IOObjectRelease(service)
		}
		IOObjectRelease(it)
	}
}

// Live wallpapers that react to the window layout, the mouse, the Mac's activity and its audio.
// The apps using the most memory, for the process-map wallpaper: each process counts toward the app
// it is inside (Chrome's helpers toward Chrome), with the CPU it used since the last reading (1 = one
// core's worth). Only this user's processes: others' (root's, WindowServer's) can't be read.
final class Processes {
	private var last: [Int32: UInt64] = [:], at = Date()
	private let nsPerTick: Double = { var t = mach_timebase_info_data_t(); mach_timebase_info(&t); return Double(t.numer) / Double(t.denom) }()

	func sample() -> String {
		let now = Date(), seconds = max(0.05, now.timeIntervalSince(at))
		at = now
		var pids = [Int32](repeating: 0, count: 8192)
		let n = Int(proc_listallpids(&pids, Int32(pids.count * MemoryLayout<Int32>.size)))
		var apps: [String: (mem: Double, cpu: Double, count: Int)] = [:], seen: [Int32: UInt64] = [:]
		var path = [CChar](repeating: 0, count: 4096)
		let size = Int32(MemoryLayout<proc_taskinfo>.size)
		for pid in pids.prefix(max(0, n)) where pid > 0 {
			var info = proc_taskinfo()
			guard proc_pidinfo(pid, PROC_PIDTASKINFO, 0, &info, size) == size, proc_pidpath(pid, &path, UInt32(path.count)) > 0 else { continue }
			let time = info.pti_total_user + info.pti_total_system
			seen[pid] = time
			let busy = last[pid].map { Double(time &- $0) * nsPerTick / 1e9 / seconds } ?? 0
			// the outermost app bundle the executable is in, or else the executable's name
			let full = String(cString: path)
			let name = full.range(of: ".app/").map { String(full[..<$0.lowerBound].split(separator: "/").last ?? "") } ?? (full as NSString).lastPathComponent
			var app = apps[name] ?? (0, 0, 0)
			app.mem += Double(info.pti_resident_size); app.cpu += busy; app.count += 1
			apps[name] = app
		}
		last = seen
		let items = apps.sorted { $0.value.mem > $1.value.mem }.prefix(40).map { name, app in
			let quoted = (try? JSONEncoder().encode(name)).flatMap { String(data: $0, encoding: .utf8) } ?? "\"?\""
			return "{\"name\":\(quoted)," + String(format: "\"mem\":%.0f,\"cpu\":%.3f,\"count\":%d}", app.mem, app.cpu, app.count)
		}
		return "[" + items.joined(separator: ",") + "]"
	}
}

func isReactive(_ path: String?) -> Bool { path?.hasPrefix("live/") == true || path?.hasPrefix("shadertoy/") == true }

// What the Mac is playing, for the live wallpapers: ScreenCaptureKit hands over system audio (mono,
// 48 kHz); every ~33 ms the last 2048 samples become 32 log-spaced bands (40 Hz-16 kHz), 64 linear bins
// (0-11 kHz, Shadertoy's layout) and 64 waveform samples, scaled against a slowly decaying peak so quiet
// and loud music both fill the range. Silence sends zeros.
final class AudioTap: NSObject, SCStreamOutput, SCStreamDelegate {
	var onFrame: ((String) -> Void)?
	private var stream: SCStream?
	private var starting = false
	private let queue = DispatchQueue(label: "live-wallpaper.audio", qos: .userInteractive)
	private let n = 2048
	private var ring = [Float](repeating: 0, count: 2048)
	private var lastPush = Date.distantPast
	private var peakDb: Float = -40
	private let fft = vDSP.FFT(log2n: 11, radix: .radix2, ofType: DSPSplitComplex.self)!
	private let window = vDSP.window(ofType: Float.self, usingSequence: .hanningDenormalized, count: 2048, isHalfWindow: false)
	private let sampleRate: Float = 48000

	var running: Bool { stream != nil || starting }

	func start() {
		guard !running else { return }
		starting = true
		SCShareableContent.getExcludingDesktopWindows(false, onScreenWindowsOnly: true) { [weak self] content, error in
			guard let self else { return }
			guard let display = content?.displays.first else {
				NSLog("Live Wallpaper audio: \(error?.localizedDescription ?? "no display to capture")")
				self.starting = false
				return
			}
			let config = SCStreamConfiguration()
			config.capturesAudio = true
			config.excludesCurrentProcessAudio = true
			config.sampleRate = Int(self.sampleRate)
			config.channelCount = 1
			// Only the audio is wanted: the smallest, slowest video ScreenCaptureKit allows
			config.width = 2
			config.height = 2
			config.minimumFrameInterval = CMTime(value: 1, timescale: 1)
			let stream = SCStream(filter: SCContentFilter(display: display, excludingWindows: []), configuration: config, delegate: self)
			do {
				try stream.addStreamOutput(self, type: .audio, sampleHandlerQueue: self.queue)
				try stream.addStreamOutput(self, type: .screen, sampleHandlerQueue: self.queue)
			} catch {
				NSLog("Live Wallpaper audio: \(error.localizedDescription)")
				self.starting = false
				return
			}
			stream.startCapture { error in
				DispatchQueue.main.async {
					self.starting = false
					if let error { NSLog("Live Wallpaper audio: \(error.localizedDescription)") } else { self.stream = stream }
				}
			}
		}
	}

	func stop() {
		stream?.stopCapture()
		stream = nil
	}

	func stream(_ stream: SCStream, didStopWithError error: Error) {
		NSLog("Live Wallpaper audio stopped: \(error.localizedDescription)")
		DispatchQueue.main.async { self.stream = nil }
	}

	func stream(_ stream: SCStream, didOutputSampleBuffer buffer: CMSampleBuffer, of type: SCStreamOutputType) {
		guard type == .audio, buffer.isValid else { return }
		var list = AudioBufferList()
		var block: CMBlockBuffer?
		let status = CMSampleBufferGetAudioBufferListWithRetainedBlockBuffer(
			buffer, bufferListSizeNeededOut: nil, bufferListOut: &list, bufferListSize: MemoryLayout<AudioBufferList>.size,
			blockBufferAllocator: nil, blockBufferMemoryAllocator: nil, flags: 0, blockBufferOut: &block)
		guard status == noErr, let data = list.mBuffers.mData else { return }
		let count = Int(list.mBuffers.mDataByteSize) / MemoryLayout<Float>.size
		let samples = UnsafeBufferPointer(start: data.assumingMemoryBound(to: Float.self), count: count)
		if count >= n {
			ring = Array(samples.suffix(n))
		} else {
			ring.removeFirst(count)
			ring.append(contentsOf: samples)
		}
		guard Date().timeIntervalSince(lastPush) >= 1.0 / 30 else { return }
		lastPush = Date()
		let frame = analyze()
		DispatchQueue.main.async { self.onFrame?(frame) }
	}

	private func analyze() -> String {
		let half = n / 2
		let windowed = vDSP.multiply(ring, window)
		var real = [Float](repeating: 0, count: half), imag = [Float](repeating: 0, count: half)
		var power = [Float](repeating: 0, count: half)
		real.withUnsafeMutableBufferPointer { rp in
			imag.withUnsafeMutableBufferPointer { ip in
				var split = DSPSplitComplex(realp: rp.baseAddress!, imagp: ip.baseAddress!)
				windowed.withUnsafeBufferPointer { wp in
					wp.withMemoryRebound(to: DSPComplex.self) { vDSP_ctoz($0.baseAddress!, 2, &split, 1, vDSP_Length(half)) }
				}
				fft.forward(input: split, output: &split)
				vDSP.squareMagnitudes(split, result: &power)
			}
		}
		let recent = ring.suffix(1024)
		let rms = sqrt(vDSP.meanSquare(Array(recent)))
		guard rms > 1e-4 else {
			let zeros = { (k: Int) in "[" + Array(repeating: "0", count: k).joined(separator: ",") + "]" }
			return "window.liveWallpaperAudio && window.liveWallpaperAudio(\(zeros(32)),\(zeros(64)),\(zeros(64)),0)"
		}
		let binHz = sampleRate / Float(n)
		let db = { (lo: Int, hi: Int) -> Float in
			let a = max(1, min(half - 1, lo)), b = max(a + 1, min(half, hi))
			return 10 * log10(power[a..<b].reduce(0, +) / Float(b - a) + 1e-12)
		}
		let bandsDb = (0..<32).map { i -> Float in
			let f0 = 40 * pow(400, Float(i) / 32), f1 = 40 * pow(400, Float(i + 1) / 32)
			return db(Int(f0 / binHz), Int(f1 / binHz))
		}
		let linDb = (0..<64).map { j -> Float in db(Int(Float(j) * 11025 / 64 / binHz), Int(Float(j + 1) * 11025 / 64 / binHz)) }
		// The scale follows the loudest band: up at once, down over a few seconds
		peakDb = max(bandsDb.max() ?? peakDb, peakDb - 0.25)
		let floor = peakDb - 55
		let norm = { (v: Float) in max(0, min(1, (v - floor) / 55)) }
		let wave = stride(from: n - 1024, to: n, by: 16).map { max(-1, min(1, ring[$0] / max(rms * 3, 1e-3))) }
		let level = max(0, min(1, (20 * log10(rms) + 50) / 44))
		let list = { (v: [Float]) in "[" + v.map { String(format: "%.3f", $0) }.joined(separator: ",") + "]" }
		return "window.liveWallpaperAudio && window.liveWallpaperAudio(\(list(bandsDb.map(norm))),\(list(linDb.map(norm))),\(list(wave)),\(String(format: "%.3f", level)))"
	}
}

final class App: NSObject, NSApplicationDelegate {
	let store = Store()
	var windows: [NSWindow] = []
	var item: NSStatusItem?
	var settings: NSWindow?
	var watching: Set<AnyCancellable> = []
	let activity = Activity()
	let processes = Processes()
	private var processTick = 0
	let audio = AudioTap()

	func applicationDidFinishLaunching(_ note: Notification) {
		buildWindows()
		updateIcon()
		store.$chosen.dropFirst().removeDuplicates().sink { [weak self] _ in DispatchQueue.main.async { self?.load(); self?.buildMenu() } }.store(in: &watching)
		store.$speed.dropFirst().removeDuplicates().sink { [weak self] speed in DispatchQueue.main.async { self?.setSpeed(speed); self?.buildMenu() } }.store(in: &watching)
		store.$showIcon.dropFirst().sink { [weak self] _ in DispatchQueue.main.async { self?.updateIcon() } }.store(in: &watching)
		store.$chipLabels.dropFirst().sink { [weak self] _ in DispatchQueue.main.async { self?.buildMenu() } }.store(in: &watching)
		store.$audio.dropFirst().sink { [weak self] _ in DispatchQueue.main.async { self?.updateAudio(); self?.buildMenu() } }.store(in: &watching)
		store.$frost.dropFirst().sink { [weak self] _ in DispatchQueue.main.async { self?.frostChanged() } }.store(in: &watching)
		audio.onFrame = { [weak self] js in
			guard let self, isReactive(self.store.chosen) else { return }
			for case let web as WKWebView in self.windows.map(\.contentView) { web.evaluateJavaScript(js) }
		}
		// other chip settings are read as a page loads: a change reloads a chip wallpaper
		Publishers.MergeMany(store.$chipStyle.dropFirst().map { _ in () }.eraseToAnyPublisher(), store.$chipView.dropFirst().map { _ in () }.eraseToAnyPublisher(),
		                     store.$chipMouse.dropFirst().map { _ in () }.eraseToAnyPublisher(), store.$chipHeat.dropFirst().map { _ in () }.eraseToAnyPublisher(),
		                     store.$chipTilt.dropFirst().map { _ in () }.eraseToAnyPublisher(), store.$chipResponse.dropFirst().map { _ in () }.eraseToAnyPublisher(),
		                     store.$chipSpin.dropFirst().map { _ in () }.eraseToAnyPublisher())
			.sink { [weak self] in DispatchQueue.main.async { self?.chipSettingsChanged() } }.store(in: &watching)
		// a covered wallpaper stops drawing
		NotificationCenter.default.addObserver(self, selector: #selector(occlusionChanged(_:)), name: NSWindow.didChangeOcclusionStateNotification, object: nil)
		store.$launchAtLogin.dropFirst().sink { [weak self] _ in DispatchQueue.main.async { self?.buildMenu() } }.store(in: &watching)
		NotificationCenter.default.addObserver(self, selector: #selector(screensChanged), name: NSApplication.didChangeScreenParametersNotification, object: nil)
		// The chips show what the Mac is doing: twice a second, while one of them is the wallpaper.
		Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in self?.sendActivity() }
		// The 3D chips and live wallpapers lean with the mouse: its place, 60 times a second while one shows.
		Timer.scheduledTimer(withTimeInterval: 1.0 / 60, repeats: true) { [weak self] _ in self?.sendMouse() }
		// Live window-reactive wallpapers get active Rift workspace window rects (~10 Hz, only when changed).
		Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in self?.sendWindows() }
		// With no icon, the window is the only way in.
		if !store.showIcon { showSettings() }
	}

	// Opening the app again while it runs shows the window.
	func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
		showSettings()
		return false
	}

	func updateIcon() {
		if store.showIcon, item == nil {
			item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
			item?.button?.image = NSImage(systemSymbolName: "photo.on.rectangle", accessibilityDescription: "Live Wallpaper")
			buildMenu()
		} else if !store.showIcon, let it = item {
			NSStatusBar.system.removeStatusItem(it)
			item = nil
		}
	}

	func buildMenu() {
		guard let item else { return }
		let menu = NSMenu()
		if store.sections.isEmpty {
			menu.addItem(withTitle: "No wallpapers in \(wallpapers.path)", action: nil, keyEquivalent: "")
		}
		for s in store.sections {
			let sub = NSMenu()
			for path in s.paths {
				let entry = sub.addItem(withTitle: title(path), action: #selector(choose(_:)), keyEquivalent: "")
				entry.target = self
				entry.representedObject = path
				entry.state = path == store.chosen ? .on : .off
			}
			let header = menu.addItem(withTitle: s.name, action: nil, keyEquivalent: "")
			header.submenu = sub
			header.state = s.paths.contains(store.chosen ?? "") ? .on : .off
		}
		menu.addItem(.separator())
		let speedMenu = NSMenu()
		for speed in speeds {
			let entry = speedMenu.addItem(withTitle: speedTitle(speed), action: #selector(chooseSpeed(_:)), keyEquivalent: "")
			entry.target = self
			entry.representedObject = speed
			entry.state = speed == store.speed ? .on : .off
		}
		menu.addItem(withTitle: "Speed", action: nil, keyEquivalent: "").submenu = speedMenu
		let audioItem = menu.addItem(withTitle: "Audio Reactive", action: #selector(toggleAudio), keyEquivalent: "")
		audioItem.target = self
		audioItem.state = store.audio ? .on : .off
		let frostItem = menu.addItem(withTitle: "Frosted Windows", action: #selector(toggleFrost), keyEquivalent: "")
		frostItem.target = self
		frostItem.state = store.frost ? .on : .off
		let chipMenu = NSMenu()
		let choices = { (title: String, options: [(Any, String)], current: (Any) -> Bool, action: Selector) in
			chipMenu.addItem(withTitle: title, action: nil, keyEquivalent: "").isEnabled = false
			for (value, name) in options {
				let entry = chipMenu.addItem(withTitle: name, action: action, keyEquivalent: "")
				entry.target = self
				entry.representedObject = value
				entry.state = current(value) ? .on : .off
				entry.indentationLevel = 1
			}
			chipMenu.addItem(.separator())
		}
		choices("View", chipViews.map { ($0.0, $0.1) }, { $0 as? String == self.store.chipView }, #selector(chooseChipView(_:)))
		choices("Style", chipStyles.map { ($0.0, $0.1) }, { $0 as? String == self.store.chipStyle }, #selector(chooseChipStyle(_:)))
		choices("Heat", chipHeats.map { ($0.0, $0.1) }, { $0 as? Double == self.store.chipHeat }, #selector(chooseChipHeat(_:)))
		choices("Tilt", chipTilts.map { ($0.0, $0.1) }, { $0 as? Double == self.store.chipTilt }, #selector(chooseChipTilt(_:)))
		choices("Response", chipResponses.map { ($0.0, $0.1) }, { $0 as? Double == self.store.chipResponse }, #selector(chooseChipResponse(_:)))
		choices("Spin", chipSpins.map { ($0.0, $0.1) }, { $0 as? Double == self.store.chipSpin }, #selector(chooseChipSpin(_:)))
		let tilt = chipMenu.addItem(withTitle: "Mouse Tilt", action: #selector(toggleChipMouse), keyEquivalent: "")
		tilt.target = self
		tilt.state = store.chipMouse ? .on : .off
		let labelsItem = chipMenu.addItem(withTitle: "Labels", action: #selector(toggleChipLabels), keyEquivalent: "")
		labelsItem.target = self
		labelsItem.state = store.chipLabels ? .on : .off
		menu.addItem(withTitle: "Chips", action: nil, keyEquivalent: "").submenu = chipMenu
		let loginItem = menu.addItem(withTitle: "Start at Login", action: #selector(toggleLaunchAtLogin), keyEquivalent: "")
		loginItem.target = self
		loginItem.state = store.launchAtLogin ? .on : .off
		menu.addItem(withTitle: "Settings…", action: #selector(showSettings), keyEquivalent: ",").target = self
		menu.addItem(withTitle: "Reload", action: #selector(reload), keyEquivalent: "r").target = self
		menu.addItem(.separator())
		menu.addItem(withTitle: "Quit Live Wallpaper", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
		item.menu = menu
	}

	@objc func toggleChipLabels() { store.chipLabels.toggle() }
	@objc func toggleAudio() { store.audio.toggle() }
	@objc func toggleFrost() { store.frost.toggle() }

	// Audio is captured only while it's switched on and a live wallpaper shows.
	func updateAudio() {
		if store.audio && isReactive(store.chosen) { audio.start() } else if audio.running { audio.stop() }
	}

	func frostChanged() {
		buildMenu()
		for case let web as WKWebView in windows.map(\.contentView) {
			installScripts(web)
			web.evaluateJavaScript("window.liveWallpaperFrost && window.liveWallpaperFrost(\(store.frost))")
		}
	}
	@objc func toggleChipMouse() { store.chipMouse.toggle() }
	@objc func chooseChipView(_ sender: NSMenuItem) { if let v = sender.representedObject as? String { store.chipView = v } }
	@objc func chooseChipStyle(_ sender: NSMenuItem) { if let v = sender.representedObject as? String { store.chipStyle = v } }
	@objc func chooseChipHeat(_ sender: NSMenuItem) { if let v = sender.representedObject as? Double { store.chipHeat = v } }
	@objc func chooseChipTilt(_ sender: NSMenuItem) { if let v = sender.representedObject as? Double { store.chipTilt = v } }
	@objc func chooseChipResponse(_ sender: NSMenuItem) { if let v = sender.representedObject as? Double { store.chipResponse = v } }
	@objc func chooseChipSpin(_ sender: NSMenuItem) { if let v = sender.representedObject as? Double { store.chipSpin = v } }

	// The pages' scripts that run before their own: the speed and the chip settings.
	func installScripts(_ web: WKWebView) {
		let scripts = web.configuration.userContentController
		scripts.removeAllUserScripts()
		for source in [speedScript(store.speed), chipScript(store), "window.__liveWallpaperFrost = \(store.frost);"] {
			scripts.addUserScript(WKUserScript(source: source, injectionTime: .atDocumentStart, forMainFrameOnly: true))
		}
	}

	func chipSettingsChanged() {
		buildMenu()
		for case let web as WKWebView in windows.map(\.contentView) { installScripts(web) }
		if store.chosen?.hasPrefix("chips/") == true { load() }
	}

	@objc func occlusionChanged(_ note: Notification) {
		guard let window = note.object as? NSWindow, windows.contains(window), let web = window.contentView as? WKWebView else { return }
		web.evaluateJavaScript("window.liveWallpaperVisible && window.liveWallpaperVisible(\(window.occlusionState.contains(.visible)))")
	}

	@objc func toggleLaunchAtLogin() {
		store.launchAtLogin.toggle()
		buildMenu()
	}

	@objc func showSettings() {
		if settings == nil {
			let window = NSWindow(contentViewController: NSHostingController(rootView: SettingsView(store: store, reload: { [weak self] in self?.reload() })))
			window.title = "Live Wallpaper"
			window.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
			window.isReleasedWhenClosed = false
			window.setContentSize(NSSize(width: 640, height: 460))
			window.setFrameAutosaveName("LiveWallpaperSettings")
			settings = window
		}
		NSApp.activate(ignoringOtherApps: true)
		settings?.makeKeyAndOrderFront(nil)
	}

	// One window per screen, the screen's full frame, under the desktop icons.
	func buildWindows() {
		windows.forEach { $0.close() }
		windows = NSScreen.screens.map { screen in
			let window = NSWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
			window.isReleasedWhenClosed = false
			window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopWindow)))
			window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]
			window.ignoresMouseEvents = true
			window.backgroundColor = .black
			window.hasShadow = false
			let web = WKWebView(frame: NSRect(origin: .zero, size: screen.frame.size))
			installScripts(web)
			web.autoresizingMask = [.width, .height]
			window.contentView = web
			window.setFrame(screen.frame, display: true)
			window.orderFront(nil)
			return window
		}
		load()
	}

	private var lastWindows = ""
	private var lastWinPush = Date.distantPast
	private var queryingWindows = false
	private let winQueue = DispatchQueue(label: "live-wallpaper.windows", qos: .userInteractive)

	private struct RiftOrigin: Decodable { let x: Double; let y: Double }
	private struct RiftSize: Decodable { let width: Double; let height: Double }
	private struct RiftFrame: Decodable { let origin: RiftOrigin; let size: RiftSize }
	private struct RiftWin: Decodable { let frame: RiftFrame; let is_focused: Bool? }

	func sendWindows() {
		guard isReactive(store.chosen), !queryingWindows else { return }
		queryingWindows = true
		let frames = windows.map(\.frame)
		let primaryH = NSScreen.screens.first?.frame.height ?? 1080
		winQueue.async { [weak self] in
			defer { DispatchQueue.main.async { self?.queryingWindows = false } }
			// Prefer Rift's active workspace windows so windows on other Rift virtual workspaces are ignored.
			var raw: [CGRect] = []
			var gotRift = false
			let cli = "/opt/homebrew/bin/rift-cli"
			if FileManager.default.isExecutableFile(atPath: cli) {
				let p = Process()
				p.executableURL = URL(fileURLWithPath: cli)
				p.arguments = ["query", "windows"]
				let out = Pipe()
				p.standardOutput = out
				p.standardError = FileHandle.nullDevice
				if (try? p.run()) != nil {
					let data = out.fileHandleForReading.readDataToEndOfFile()
					p.waitUntilExit()
					if p.terminationStatus == 0, let decoded = try? JSONDecoder().decode([RiftWin].self, from: data) {
						gotRift = true
						// Put focused window first (index 0)
						let ordered = decoded.sorted { ($0.is_focused == true ? 0 : 1) < ($1.is_focused == true ? 0 : 1) }
						raw = ordered.prefix(16).map {
							CGRect(x: $0.frame.origin.x, y: $0.frame.origin.y, width: $0.frame.size.width, height: $0.frame.size.height)
						}
					}
				}
			}
			if !gotRift, let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] {
				for info in list {
					guard (info[kCGWindowLayer as String] as? Int ?? 1) == 0 else { continue }
					guard (info[kCGWindowAlpha as String] as? Double ?? 1) > 0.01 else { continue }
					guard let dict = info[kCGWindowBounds as String] as? [String: Any], let rect = CGRect(dictionaryRepresentation: dict as CFDictionary) else { continue }
					guard rect.width > 60 && rect.height > 60 else { continue }
					raw.append(rect)
					if raw.count >= 16 { break }
				}
			}
			DispatchQueue.main.async { [weak self] in
				guard let self else { return }
				let now = Date()
				let forceRefresh = now.timeIntervalSince(self.lastWinPush) > 1.0
				for (idx, window) in self.windows.enumerated() where idx < frames.count {
					guard let web = window.contentView as? WKWebView else { continue }
					let f = frames[idx]
					let screenTop = primaryH - f.maxY
					let rects = raw.compactMap { r -> String? in
						let x = (r.minX - f.minX) / f.width
						let y = (r.minY - screenTop) / f.height
						let w = r.width / f.width
						let h = r.height / f.height
						guard x + w > 0 && x < 1 && y + h > 0 && y < 1 else { return nil }
						return String(format: "[%.4f,%.4f,%.4f,%.4f]", x, y, w, h)
					}
					let js = "[\(rects.joined(separator: ","))]"
					if idx == 0 {
						if js == self.lastWindows && !forceRefresh { return }
						self.lastWindows = js
						self.lastWinPush = now
					}
					web.evaluateJavaScript("window.liveWallpaperWindows && window.liveWallpaperWindows(\(js))")
				}
			}
		}
	}

	private var mouse = NSPoint(x: -1, y: -1)
	func sendMouse() {
		let isLive = isReactive(store.chosen)
		let is3dChip = store.chosen?.hasPrefix("chips/") == true && store.chipMouse && store.chipStyle == "hd" && ["3d", "layers", "xray"].contains(store.chipView)
		guard isLive || is3dChip else { return }
		let at = NSEvent.mouseLocation
		guard at != mouse else { return }
		mouse = at
		for window in windows {
			guard let web = window.contentView as? WKWebView else { continue }
			// 0..1 across this window's screen, from the top left
			let f = window.frame
			let x = (at.x - f.minX) / f.width, y = 1 - (at.y - f.minY) / f.height
			web.evaluateJavaScript(String(format: "window.liveWallpaperMouse && window.liveWallpaperMouse(%.4f, %.4f)", x, y))
		}
	}

	func sendActivity() {
		updateAudio()
		guard store.chosen?.hasPrefix("chips/") == true || isReactive(store.chosen) else { return }
		// on battery, the wallpapers draw less often
		let power = IOPSCopyPowerSourcesInfo()?.takeRetainedValue()
		let battery = power.flatMap { IOPSGetProvidingPowerSourceType($0)?.takeUnretainedValue() as String? } == kIOPMBatteryPowerKey
		let reading = activity.sample().dropLast() + ",\"labels\":\(store.chipLabels),\"battery\":\(battery)"
		// the process map's apps, every 2 s (every fourth reading)
		if store.chosen == "live/process-map" {
			processTick += 1
			if processTick % 4 == 1 {
				let apps = processes.sample()
				for window in windows { (window.contentView as? WKWebView)?.evaluateJavaScript("window.liveWallpaperProcesses && window.liveWallpaperProcesses(\(apps))") }
			}
		}
		for window in windows {
			let visible = window.occlusionState.contains(.visible)
			(window.contentView as? WKWebView)?.evaluateJavaScript("window.liveWallpaperStats && window.liveWallpaperStats(\(reading),\"visible\":\(visible)})")
		}
	}

	func load() {
		guard let path = store.chosen else { return }
		lastWindows = ""
		lastWinPush = .distantPast
		let page = wallpapers.appendingPathComponent("\(path)/index.html")
		for window in windows {
			(window.contentView as? WKWebView)?.loadFileURL(page, allowingReadAccessTo: page.deletingLastPathComponent())
		}
	}

	// The page running now changes speed in place; the script it gets on its next load starts at it.
	func setSpeed(_ speed: Double) {
		for case let web as WKWebView in windows.map(\.contentView) {
			installScripts(web)
			web.evaluateJavaScript("window.__liveWallpaperSpeed?.(\(speed))")
		}
	}

	@objc func chooseSpeed(_ sender: NSMenuItem) {
		if let speed = sender.representedObject as? Double { store.speed = speed }
	}

	@objc func choose(_ sender: NSMenuItem) {
		store.chosen = sender.representedObject as? String
	}

	// Reload also picks up wallpapers added since, and re-measures the screens.
	@objc func reload() {
		store.scan()
		if store.chosen == nil || !store.available.contains(store.chosen!) { store.chosen = store.available.first }
		buildMenu()
		buildWindows()
	}

	@objc func screensChanged() {
		buildWindows()
	}
}

let app = NSApplication.shared
let delegate = App()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
