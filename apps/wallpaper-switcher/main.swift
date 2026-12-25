// Wallpaper switcher in the style of swww on Hyprland. Hotkeys move to the next or previous image
// in a folder, which grows out in a circle from the cursor (or wipes or fades in) over the old one
// before becoming the real desktop picture; another opens a coverflow picker.
// Everything comes from ~/.config/wallpaper-switcher/config.yaml: a missing or unknown key stops it
// with an alert, and the resolved config is printed (and logged) at every launch.

import AppKit
import Carbon.HIToolbox
import ServiceManagement

let configPath = URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent(".config/wallpaper-switcher/config.yaml")
let logPath = URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Logs/Wallpaper Switcher.log")
let imageTypes: Set<String> = ["jpg", "jpeg", "png", "heic", "avif", "tiff", "webp", "gif", "bmp"]

func log(_ line: String) {
	print(line)
	let data = Data((line + "\n").utf8)
	if let handle = try? FileHandle(forWritingTo: logPath) {
		handle.seekToEndOfFile()
		handle.write(data)
		try? handle.close()
	} else {
		try? data.write(to: logPath)
	}
}

// MARK: Config

enum Transition: String, CaseIterable { case grow, wipe, fade }

struct Hotkey {
	let text: String
	let keyCode: UInt32
	let modifiers: UInt32
}

struct Config {
	let folder: URL
	let transition: Transition
	let duration: Double
	let nextHotkey: Hotkey
	let previousHotkey: Hotkey
	let pickerHotkey: Hotkey
	let pickerAccent: CGColor
	let pickerBlur: CGFloat
	let launchAtLogin: Bool

	static let keys: Set<String> = ["folder", "transition", "duration_seconds", "next_hotkey", "previous_hotkey", "picker_hotkey", "picker_accent", "picker_blur", "launch_at_login"]

	// Flat `key: value` lines; # starts a comment.
	static func load() throws -> (Config, [(String, String)]) {
		guard let text = try? String(contentsOf: configPath, encoding: .utf8) else {
			throw ConfigError("config file not found: \(configPath.path)")
		}
		var values: [String: String] = [:]
		var order: [(String, String)] = []
		for (index, raw) in text.components(separatedBy: .newlines).enumerated() {
			let line = raw.split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false).first.map(String.init)?.trimmingCharacters(in: .whitespaces) ?? ""
			if line.isEmpty { continue }
			guard let colon = line.firstIndex(of: ":") else {
				throw ConfigError("line \(index + 1): expected `key: value`, got \(raw.debugDescription)")
			}
			let key = line[..<colon].trimmingCharacters(in: .whitespaces)
			let value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces).trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
			guard values[key] == nil else { throw ConfigError("line \(index + 1): duplicate key \(key.debugDescription)") }
			values[key] = value
			order.append((key, value))
		}
		let unknown = Set(values.keys).subtracting(keys)
		guard unknown.isEmpty else { throw ConfigError("unknown key(s): \(unknown.sorted().joined(separator: ", ")). Allowed: \(keys.sorted().joined(separator: ", "))") }
		let missing = keys.subtracting(values.keys)
		guard missing.isEmpty else { throw ConfigError("missing key(s): \(missing.sorted().joined(separator: ", "))") }

		let folder = URL(fileURLWithPath: (values["folder"]! as NSString).expandingTildeInPath)
		var isDirectory: ObjCBool = false
		guard FileManager.default.fileExists(atPath: folder.path, isDirectory: &isDirectory), isDirectory.boolValue else {
			throw ConfigError("folder does not exist: \(folder.path)")
		}
		guard let transition = Transition(rawValue: values["transition"]!) else {
			throw ConfigError("transition must be one of \(Transition.allCases.map(\.rawValue).joined(separator: ", ")), got \(values["transition"]!.debugDescription)")
		}
		guard let duration = Double(values["duration_seconds"]!), duration > 0 else {
			throw ConfigError("duration_seconds must be a positive number, got \(values["duration_seconds"]!.debugDescription)")
		}
		guard let launchAtLogin = ["true": true, "false": false][values["launch_at_login"]!] else {
			throw ConfigError("launch_at_login must be true or false, got \(values["launch_at_login"]!.debugDescription)")
		}
		let accent = values["picker_accent"]!
		guard accent.count == 6, let rgb = UInt32(accent, radix: 16) else {
			throw ConfigError("picker_accent must be 6 hex digits without #, got \(accent.debugDescription)")
		}
		guard let blur = Double(values["picker_blur"]!), (0...1).contains(blur) else {
			throw ConfigError("picker_blur must be a number from 0 to 1, got \(values["picker_blur"]!.debugDescription)")
		}
		let config = Config(
			folder: folder,
			transition: transition,
			duration: duration,
			nextHotkey: try parseHotkey(values["next_hotkey"]!, key: "next_hotkey"),
			previousHotkey: try parseHotkey(values["previous_hotkey"]!, key: "previous_hotkey"),
			pickerHotkey: try parseHotkey(values["picker_hotkey"]!, key: "picker_hotkey"),
			pickerAccent: CGColor(red: CGFloat(rgb >> 16 & 0xff) / 255, green: CGFloat(rgb >> 8 & 0xff) / 255, blue: CGFloat(rgb & 0xff) / 255, alpha: 1),
			pickerBlur: CGFloat(blur),
			launchAtLogin: launchAtLogin
		)
		return (config, order)
	}
}

struct ConfigError: Error { let message: String; init(_ message: String) { self.message = message } }

let modifierFlags: [String: Int] = ["cmd": cmdKey, "alt": optionKey, "ctrl": controlKey, "shift": shiftKey]
let keyCodes: [String: Int] = [
	"a": kVK_ANSI_A, "b": kVK_ANSI_B, "c": kVK_ANSI_C, "d": kVK_ANSI_D, "e": kVK_ANSI_E, "f": kVK_ANSI_F,
	"g": kVK_ANSI_G, "h": kVK_ANSI_H, "i": kVK_ANSI_I, "j": kVK_ANSI_J, "k": kVK_ANSI_K, "l": kVK_ANSI_L,
	"m": kVK_ANSI_M, "n": kVK_ANSI_N, "o": kVK_ANSI_O, "p": kVK_ANSI_P, "q": kVK_ANSI_Q, "r": kVK_ANSI_R,
	"s": kVK_ANSI_S, "t": kVK_ANSI_T, "u": kVK_ANSI_U, "v": kVK_ANSI_V, "w": kVK_ANSI_W, "x": kVK_ANSI_X,
	"y": kVK_ANSI_Y, "z": kVK_ANSI_Z,
	"0": kVK_ANSI_0, "1": kVK_ANSI_1, "2": kVK_ANSI_2, "3": kVK_ANSI_3, "4": kVK_ANSI_4,
	"5": kVK_ANSI_5, "6": kVK_ANSI_6, "7": kVK_ANSI_7, "8": kVK_ANSI_8, "9": kVK_ANSI_9,
	"space": kVK_Space, "left": kVK_LeftArrow, "right": kVK_RightArrow, "up": kVK_UpArrow, "down": kVK_DownArrow,
]

// "alt+shift+w": any of cmd/alt/ctrl/shift, then one key.
func parseHotkey(_ text: String, key: String) throws -> Hotkey {
	let parts = text.lowercased().split(separator: "+").map { $0.trimmingCharacters(in: .whitespaces) }
	guard let last = parts.last, let code = keyCodes[last] else {
		throw ConfigError("\(key): unknown key in \(text.debugDescription). Keys: a-z, 0-9, space, left, right, up, down")
	}
	var modifiers = 0
	for part in parts.dropLast() {
		guard let flag = modifierFlags[part] else {
			throw ConfigError("\(key): unknown modifier \(part.debugDescription) in \(text.debugDescription). Modifiers: cmd, alt, ctrl, shift")
		}
		modifiers |= flag
	}
	return Hotkey(text: text, keyCode: UInt32(code), modifiers: UInt32(modifiers))
}

// MARK: Images

func images(in folder: URL) -> [URL] {
	let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
	return names
		.filter { imageTypes.contains(($0 as NSString).pathExtension.lowercased()) }
		.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
		.map { folder.appendingPathComponent($0) }
}

// Decoded at the screen's pixel size, so a 50 MB HEIC doesn't stall the transition.
func loadImage(_ url: URL, maxPixels: CGFloat) -> CGImage? {
	guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
	let options: [CFString: Any] = [
		kCGImageSourceCreateThumbnailFromImageAlways: true,
		kCGImageSourceCreateThumbnailWithTransform: true,
		kCGImageSourceThumbnailMaxPixelSize: maxPixels,
		kCGImageSourceShouldCacheImmediately: true, // decode here, not on first draw
	]
	return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
}

// MARK: Transition

// A borderless window at the desktop's level on one screen: the old picture, with the new one
// revealed over it. Once the animation ends the real wallpaper is set beneath and the window goes.
final class TransitionWindow {
	let window: NSWindow
	let newLayer = CALayer()
	let new: CGImage

	init(screen: NSScreen, old: CGImage?, new: CGImage) {
		self.new = new
		window = NSWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
		window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopWindow)))
		window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]
		window.ignoresMouseEvents = true
		window.isOpaque = true
		window.hasShadow = false
		window.isReleasedWhenClosed = false

		let root = CALayer()
		root.frame = CGRect(origin: .zero, size: screen.frame.size)
		root.backgroundColor = NSColor.black.cgColor
		root.contentsScale = screen.backingScaleFactor
		let oldLayer = CALayer()
		oldLayer.frame = root.bounds
		oldLayer.contents = old
		oldLayer.contentsGravity = .resizeAspectFill
		newLayer.frame = root.bounds
		newLayer.contents = new
		newLayer.contentsGravity = .resizeAspectFill
		root.addSublayer(oldLayer)
		root.addSublayer(newLayer)
		let view = NSView(frame: root.bounds)
		view.wantsLayer = true
		view.layer = root
		window.contentView = view
	}

	func run(_ transition: Transition, from origin: CGPoint, duration: Double, done: @escaping () -> Void) {
		newLayer.isHidden = true
		window.orderFront(nil)
		let bounds = newLayer.bounds
		CATransaction.begin()
		CATransaction.setCompletionBlock(done)
		newLayer.isHidden = false
		switch transition {
		case .grow:
			let corners = [CGPoint(x: bounds.minX, y: bounds.minY), CGPoint(x: bounds.maxX, y: bounds.minY), CGPoint(x: bounds.minX, y: bounds.maxY), CGPoint(x: bounds.maxX, y: bounds.maxY)]
			let radius = corners.map { hypot($0.x - origin.x, $0.y - origin.y) }.max()!
			let mask = CAShapeLayer()
			mask.frame = bounds
			let start = CGPath(ellipseIn: CGRect(x: origin.x, y: origin.y, width: 0, height: 0), transform: nil)
			let end = CGPath(ellipseIn: CGRect(x: origin.x - radius, y: origin.y - radius, width: radius * 2, height: radius * 2), transform: nil)
			mask.path = end
			newLayer.mask = mask
			animate(mask, "path", from: start, to: end, duration: duration)
		case .wipe:
			let mask = CAShapeLayer()
			mask.frame = bounds
			let start = CGPath(rect: CGRect(x: 0, y: 0, width: 0, height: bounds.height), transform: nil)
			let end = CGPath(rect: bounds, transform: nil)
			mask.path = end
			newLayer.mask = mask
			animate(mask, "path", from: start, to: end, duration: duration)
		case .fade:
			animate(newLayer, "opacity", from: 0, to: 1, duration: duration)
		}
		CATransaction.commit()
	}

	private func animate(_ layer: CALayer, _ keyPath: String, from: Any, to: Any, duration: Double) {
		let animation = CABasicAnimation(keyPath: keyPath)
		animation.fromValue = from
		animation.toValue = to
		animation.duration = duration
		animation.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
		layer.add(animation, forKey: keyPath)
	}
}

// MARK: Picker

// The picker's card images, decoded in the background at launch so it opens with them drawn. An
// image that changes on disk (new modification date) is decoded again.
final class Thumbnails {
	// Big enough for the chosen card on a Retina screen.
	static let pixels = Picker.cardSize.height * Picker.scales[0] * 2
	private var cache: [URL: (Date, CGImage)] = [:]
	private var waiting: [URL: [(CGImage?) -> Void]] = [:]
	private let queue = DispatchQueue(label: "wallpaper-switcher.thumbnails", qos: .userInitiated, attributes: .concurrent)

	func preload(_ urls: [URL]) { urls.forEach { get($0) { _ in } } }

	// Calls back on the main thread, right away when cached.
	func get(_ url: URL, _ done: @escaping (CGImage?) -> Void) {
		let modified = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast
		if let (date, image) = cache[url], date == modified { return done(image) }
		if waiting[url] != nil { return waiting[url]!.append(done) }
		waiting[url] = [done]
		queue.async {
			let image = loadImage(url, maxPixels: Thumbnails.pixels)
			DispatchQueue.main.async {
				if let image { self.cache[url] = (modified, image) }
				self.waiting.removeValue(forKey: url)?.forEach { $0(image) }
			}
		}
	}
}

// A borderless window can't take key focus unless it says so.
final class KeyWindow: NSWindow {
	override var canBecomeKey: Bool { true }
}

final class PickerView: NSView {
	weak var picker: Picker?
	override var acceptsFirstResponder: Bool { true }
	override func keyDown(with event: NSEvent) { picker?.key(event) }
	override func scrollWheel(with event: NSEvent) { picker?.scroll(event) }
	override func mouseDown(with event: NSEvent) { picker?.click(convert(event.locationInWindow, from: nil)) }
}

// Coverflow, after hyprquickpaper's "Coverflow Clear": a row of slanted cards across the middle of
// the screen over every window, which show blurred behind them; the chosen one is biggest. h/l or the
// arrows move, a sideways scroll moves, Return or Space (or clicking the chosen card) applies,
// Escape or q closes.
final class Picker {
	static let cardSize = CGSize(width: 190, height: 340)
	static let gap: CGFloat = 20
	static let skew: CGFloat = 0.18
	// By distance from the chosen card; 5 and beyond are hidden.
	static let scales: [CGFloat] = [1.15, 0.9, 0.75, 0.7, 0.62, 0.55]
	static let opacities: [Float] = [1, 1, 0.85, 0.65, 0.4, 0]

	let window: KeyWindow
	let images: [URL]
	let accent: CGColor
	let done: (URL?) -> Void
	var cards: [CALayer] = []
	var selected: Int
	var scrolled: CGFloat = 0

	init(screen: NSScreen, images: [URL], selected: Int, accent: CGColor, blur strength: CGFloat, thumbnails: Thumbnails, done: @escaping (URL?) -> Void) {
		self.images = images
		self.selected = selected
		self.accent = accent
		self.done = done

		window = KeyWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
		window.level = .screenSaver
		window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
		window.isOpaque = false
		window.backgroundColor = .clear
		window.hasShadow = false
		window.isReleasedWhenClosed = false

		let root = CALayer()
		root.frame = CGRect(origin: .zero, size: screen.frame.size)

		for (index, url) in images.enumerated() {
			let card = CALayer()
			card.bounds = CGRect(origin: .zero, size: Picker.cardSize)
			card.position = CGPoint(x: root.bounds.midX, y: root.bounds.midY)
			card.backgroundColor = CGColor(red: 0.12, green: 0.12, blue: 0.18, alpha: 1)
			card.contentsGravity = .resizeAspectFill
			card.cornerRadius = 6
			card.masksToBounds = true
			root.addSublayer(card)
			cards.append(card)
			thumbnails.get(url) { self.cards[index].contents = $0 }
		}

		let view = PickerView(frame: root.bounds)
		view.wantsLayer = true
		view.layer = root
		view.picker = self
		let blur = NSVisualEffectView(frame: root.bounds)
		blur.material = .fullScreenUI
		blur.blendingMode = .behindWindow
		blur.state = .active
		blur.alphaValue = 0
		let container = NSView(frame: root.bounds)
		container.addSubview(blur)
		container.addSubview(view)
		window.contentView = container
		layout(animated: false)
		NSApp.activate(ignoringOtherApps: true)
		window.makeKeyAndOrderFront(nil)
		window.makeFirstResponder(view)
		NSAnimationContext.runAnimationGroup { context in
			context.duration = 0.2
			blur.animator().alphaValue = strength
		}
		log("picker open on \(screen.localizedName) at \(images[selected].lastPathComponent)")
	}

	// Each card sits as far from its neighbour as their two half-widths, the extra their slant
	// adds when they differ in size, and the gap.
	func layout(animated: Bool) {
		let size = Picker.cardSize
		func scale(_ distance: Int) -> CGFloat { Picker.scales[min(distance, Picker.scales.count - 1)] }
		func step(_ distance: Int) -> CGFloat {
			let (a, b) = (scale(distance - 1), scale(distance))
			return (a + b) * size.width / 2 + Picker.skew * size.height * abs(a - b) / 2 + Picker.gap
		}
		let center = window.contentView!.bounds.midX
		let middle = window.contentView!.bounds.midY
		CATransaction.begin()
		CATransaction.setDisableActions(!animated)
		CATransaction.setAnimationDuration(0.25)
		CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .easeOut))
		for (index, card) in cards.enumerated() {
			let offset = index - selected
			let distance = abs(offset)
			let x = (0..<min(distance, Picker.scales.count)).reduce(CGFloat(0)) { $0 + step($1 + 1) }
			card.position = CGPoint(x: center + (offset < 0 ? -x : x), y: middle)
			var transform = CATransform3DMakeScale(scale(distance), scale(distance), 1)
			transform.m21 = Picker.skew * scale(distance)
			card.transform = transform
			card.opacity = Picker.opacities[min(distance, Picker.opacities.count - 1)]
			card.zPosition = CGFloat(100 - distance)
			card.borderWidth = offset == 0 ? 3 : 1
			card.borderColor = offset == 0 ? accent : NSColor.white.withAlphaComponent(0.13).cgColor
		}
		CATransaction.commit()
	}

	func move(_ by: Int) {
		let next = max(0, min(images.count - 1, selected + by))
		guard next != selected else { return }
		selected = next
		layout(animated: true)
	}

	func key(_ event: NSEvent) {
		switch Int(event.keyCode) {
		case kVK_ANSI_H, kVK_LeftArrow: move(-1)
		case kVK_ANSI_L, kVK_RightArrow: move(1)
		case kVK_Return, kVK_ANSI_KeypadEnter, kVK_Space: finish(images[selected])
		case kVK_Escape, kVK_ANSI_Q: finish(nil)
		default: break
		}
	}

	// A sideways trackpad swipe moves a card every 40 points; a mouse wheel (vertical only) moves too.
	func scroll(_ event: NSEvent) {
		let delta = abs(event.scrollingDeltaX) >= abs(event.scrollingDeltaY) ? event.scrollingDeltaX : event.scrollingDeltaY
		if !event.hasPreciseScrollingDeltas {
			if delta != 0 { move(delta > 0 ? 1 : -1) }
			return
		}
		if event.phase == .began { scrolled = 0 }
		scrolled += delta
		while abs(scrolled) >= 40 {
			move(scrolled > 0 ? 1 : -1)
			scrolled -= scrolled > 0 ? 40 : -40
		}
	}

	func click(_ point: CGPoint) {
		guard let hit = cards.filter({ $0.opacity > 0 }).sorted(by: { $0.zPosition > $1.zPosition }).first(where: { $0.hitTest(point) != nil }),
			let index = cards.firstIndex(of: hit) else { return finish(nil) }
		index == selected ? finish(images[index]) : move(index - selected)
	}

	func finish(_ url: URL?) {
		log("picker closed\(url.map { ": \($0.lastPathComponent)" } ?? "")")
		window.orderOut(nil)
		done(url)
	}

	func close() { finish(nil) }
}

// MARK: App

final class App: NSObject, NSApplicationDelegate {
	var config: Config!
	var item: NSStatusItem?
	var hotkeys: [EventHotKeyRef] = []
	var running: [TransitionWindow] = []
	// The image the running transition is bringing in (the real wallpaper only changes when it
	// ends), and a count that lets an interrupted transition know it's been replaced.
	var target: URL?
	var generation = 0
	var picker: Picker?
	let thumbnails = Thumbnails()

	func applicationDidFinishLaunching(_ notification: Notification) {
		loadConfig()
		item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
		item?.button?.image = NSImage(systemSymbolName: "photo.on.rectangle", accessibilityDescription: "Wallpaper Switcher")
		let menu = NSMenu()
		menu.addItem(withTitle: "Next Wallpaper", action: #selector(next), keyEquivalent: "")
		menu.addItem(withTitle: "Previous Wallpaper", action: #selector(previous), keyEquivalent: "")
		menu.addItem(withTitle: "Choose Wallpaper…", action: #selector(togglePicker), keyEquivalent: "")
		menu.addItem(.separator())
		menu.addItem(withTitle: "Reload Config", action: #selector(reload), keyEquivalent: "")
		menu.addItem(withTitle: "Open Config", action: #selector(openConfig), keyEquivalent: "")
		menu.addItem(.separator())
		menu.addItem(withTitle: "Quit Wallpaper Switcher", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
		item?.menu = menu

		var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
		InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
			var id = EventHotKeyID()
			GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
			let app = NSApp.delegate as! App
			switch id.id {
			case 1: app.next()
			case 2: app.previous()
			default: app.togglePicker()
			}
			return noErr
		}, 1, &spec, nil, nil)
		registerHotkeys()
	}

	// A bad config is fatal at launch; on reload the old config stays.
	func loadConfig(reloading: Bool = false) {
		do {
			let (config, order) = try Config.load()
			self.config = config
			log("Wallpaper switcher \(Date()) config from \(configPath.path):")
			for (key, value) in order { log("  \(key): \(value)") }
			log("  (\(images(in: config.folder).count) images in folder)")
			thumbnails.preload(images(in: config.folder))
			let status = SMAppService.mainApp.status == .enabled
			if config.launchAtLogin != status {
				try? config.launchAtLogin ? SMAppService.mainApp.register() : SMAppService.mainApp.unregister()
			}
		} catch {
			let message = (error as? ConfigError)?.message ?? "\(error)"
			log("ERROR in \(configPath.path): \(message)")
			NSApp.activate(ignoringOtherApps: true)
			let alert = NSAlert()
			alert.messageText = "Wallpaper switcher config error"
			alert.informativeText = "\(configPath.path)\n\n\(message)" + (reloading ? "\n\nKeeping the previous config." : "")
			alert.runModal()
			if !reloading { exit(1) }
		}
	}

	func registerHotkeys() {
		hotkeys.forEach { UnregisterEventHotKey($0) }
		hotkeys = []
		for (id, hotkey) in [(UInt32(1), config.nextHotkey), (UInt32(2), config.previousHotkey), (UInt32(3), config.pickerHotkey)] {
			var ref: EventHotKeyRef?
			let status = RegisterEventHotKey(hotkey.keyCode, hotkey.modifiers, EventHotKeyID(signature: OSType(0x5753_5743), id: id), GetApplicationEventTarget(), 0, &ref)
			if status == noErr, let ref { hotkeys.append(ref) } else { log("ERROR: couldn't register hotkey \(hotkey.text) (status \(status)); another app may own it") }
		}
	}

	@objc func reload() {
		loadConfig(reloading: true)
		registerHotkeys()
	}

	@objc func openConfig() { NSWorkspace.shared.open(configPath) }

	@objc func togglePicker() {
		if let picker {
			picker.close()
			return
		}
		let list = images(in: config.folder)
		guard !list.isEmpty else { return log("no images in \(config.folder.path)") }
		let current = (target ?? currentWallpaper())?.standardizedFileURL.path
		let start = list.firstIndex { $0.standardizedFileURL.path == current } ?? 0
		let screen = NSScreen.screens.first { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) } ?? NSScreen.main!
		picker = Picker(screen: screen, images: list, selected: start, accent: config.pickerAccent, blur: config.pickerBlur, thumbnails: thumbnails) { [weak self] chosen in
			self?.picker = nil
			if let chosen { self?.switchTo(chosen, action: "picked") }
		}
	}

	@objc func next() { step(1, action: "next") }
	@objc func previous() { step(-1, action: "previous") }

	// Moves through the folder in filename order, wrapping at either end. If the current wallpaper
	// isn't in the folder, next starts at the first image and previous at the last.
	func step(_ offset: Int, action: String) {
		let list = images(in: config.folder)
		guard !list.isEmpty else { return log("no images in \(config.folder.path)") }
		let current = (target ?? currentWallpaper())?.standardizedFileURL.path
		let start = list.firstIndex { $0.standardizedFileURL.path == current } ?? (offset > 0 ? list.count - 1 : 0)
		switchTo(list[(start + offset + list.count) % list.count], action: action)
	}

	func currentWallpaper() -> URL? { NSScreen.main.flatMap { NSWorkspace.shared.desktopImageURL(for: $0) } }

	// A press mid-transition interrupts it: the new transition starts from the image that was
	// coming in, and only the last one sets the real wallpaper.
	func switchTo(_ url: URL, action: String) {
		generation += 1
		let current = generation
		let previous = running
		let screens = NSScreen.screens
		let cursor = NSEvent.mouseLocation
		var transitions: [TransitionWindow] = []
		for (index, screen) in screens.enumerated() {
			let pixels = max(screen.frame.width, screen.frame.height) * screen.backingScaleFactor
			guard let new = loadImage(url, maxPixels: pixels) else { return log("couldn't read \(url.path)") }
			let old = previous.count == screens.count ? previous[index].new : NSWorkspace.shared.desktopImageURL(for: screen).flatMap { loadImage($0, maxPixels: pixels) }
			transitions.append(TransitionWindow(screen: screen, old: old, new: new))
		}
		running = transitions
		target = url
		var pending = screens.count
		for (screen, transition) in zip(screens, transitions) {
			let origin = CGPoint(x: cursor.x - screen.frame.minX, y: cursor.y - screen.frame.minY)
			transition.run(config.transition, from: origin, duration: config.duration) { [weak self] in
				guard let self, current == self.generation else { return }
				do { try NSWorkspace.shared.setDesktopImageURL(url, for: screen, options: [:]) } catch { log("ERROR setting wallpaper: \(error)") }
				pending -= 1
				guard pending == 0 else { return }
				// Give the Dock a moment to draw the real wallpaper before uncovering it.
				DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
					guard current == self.generation else { return }
					self.running.forEach { $0.window.close() }
					self.running = []
					self.target = nil
				}
			}
		}
		previous.forEach { $0.window.close() }
		log("\(action): \(url.lastPathComponent)")
	}
}

let app = NSApplication.shared
let delegate = App()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
